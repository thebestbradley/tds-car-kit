// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Network

/// A small two-way side channel between the iPhone and the iPad (TCP 7010).
/// iOS streams CarPlay straight to the receiver, so the apps use this to agree on
/// what is happening: hang up, reconnect, pause/resume/stop, and report state.
enum SessionControl {
    static let port: UInt16 = 7010
    static let endSession = "TDS-END-SESSION"
    static let hello = "TDS-HELLO"
    static let reconnect = "TDS-RECONNECT"
    static let pause = "TDS-PAUSE"
    static let resume = "TDS-RESUME"
    static let stop = "TDS-STOP"
    /// "TDS-STATE <streaming|waiting|paused|stopped>"
    static let statePrefix = "TDS-STATE "

    /// Phones that announced themselves recently; only they may pair (thread-safe).
    final class PairingWindow {
        private var hosts: [String: Date] = [:]
        private let lock = NSLock()
        func open(for host: String) { lock.lock(); hosts[SessionControl.norm(host)] = Date(); lock.unlock() }
        func allows(_ host: String) -> Bool {
            lock.lock(); defer { lock.unlock() }
            guard let date = hosts[SessionControl.norm(host)] else { return false }
            return Date().timeIntervalSince(date) < 60
        }
    }

    /// Listens for commands on both devices. The owner decides who may send what.
    final class Listener {
        private var listener: NWListener?
        /// (command, sender address)
        var onCommand: ((String, String) -> Void)?
        var onLog: ((String) -> Void)?

        func start() {
            guard listener == nil, let port = NWEndpoint.Port(rawValue: SessionControl.port) else { return }
            do {
                let listener = try NWListener(using: .tcp, on: port)
                listener.newConnectionHandler = { [weak self] connection in self?.handle(connection) }
                listener.stateUpdateHandler = { [weak self] state in
                    if case .failed(let error) = state {
                        self?.onLog?("Control channel failed: \(error); restarting")
                        self?.listener?.cancel(); self?.listener = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.start() }
                    }
                }
                listener.start(queue: .main)
                self.listener = listener
            } catch { onLog?("Control channel failed: \(error)") }
        }
        func stop() { listener?.cancel(); listener = nil }

        private func handle(_ connection: NWConnection) {
            guard case .hostPort(let host, _) = connection.endpoint else { connection.cancel(); return }
            let sender = "\(host)"
            connection.start(queue: .main)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 256) { [weak self] data, _, _, _ in
                defer { connection.cancel() }
                guard let self, let data, let text = String(data: data, encoding: .utf8) else { return }
                let command = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard command.hasPrefix("TDS-") else { return }
                self.onCommand?(command, sender)
            }
        }
    }

    /// Compares addresses, ignoring interface scopes and IPv4-mapped IPv6 prefixes.
    static func norm(_ s: String) -> String {
        var v = s.split(separator: "%").first.map(String.init) ?? s
        if v.hasPrefix("::ffff:") { v.removeFirst(7) }
        return v.lowercased()
    }
    static func sameHost(_ a: String, _ b: String) -> Bool { norm(a) == norm(b) }

    static func sendEndSession(to address: String, completion: @escaping (Bool) -> Void) { send(endSession, to: address, completion: completion) }
    static func sendHello(to address: String, completion: @escaping (Bool) -> Void) { send(hello, to: address, completion: completion) }
    static func send(_ command: String, to address: String, completion: @escaping (Bool) -> Void = { _ in }) {
        guard let port = NWEndpoint.Port(rawValue: port) else { completion(false); return }
        let connection = NWConnection(host: NWEndpoint.Host(norm(address)), port: port, using: .tcp)
        var finished = false
        func finish(_ ok: Bool) { guard !finished else { return }; finished = true; connection.cancel(); completion(ok) }
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                connection.send(content: Data((command + "\n").utf8), completion: .contentProcessed { error in finish(error == nil) })
            case .failed, .cancelled: finish(false)
            default: break
            }
        }
        connection.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { finish(false) }
    }
}
