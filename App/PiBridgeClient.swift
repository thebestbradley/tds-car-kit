import Foundation
import Network

/// Connects the iPad to the Raspberry Pi bridge (Tools/pi-bridge) and receives
/// CarPlay video from a CarPlay adapter plugged into the Pi.
///
/// Wire format, both directions: 4-byte big-endian length (type + payload), 1 type byte, payload.
///   Pi → iPad  0x01 H.264 Annex-B access unit
///              0x02 status text (UTF-8)
///   iPad → Pi  0x10 hello: JSON {"width","height","fps"}
///              0x11 touch: x UInt16 BE, y UInt16 BE (0…10000 of the picture), action UInt8 (0 down, 1 move, 2 up)
///              0x12 key frame request (no payload)
final class PiBridgeClient {
    var onVideo: ((Data) -> Void)?
    var onLog: ((String) -> Void)?
    var onConnected: ((Bool) -> Void)?
    private var connection: NWConnection?
    private var wanted = false
    private var host = ""
    private var hello = Data()
    private var retry: DispatchWorkItem?
    private(set) var connected = false
    private let queue = DispatchQueue.main

    func start(host: String, width: Int, height: Int, fps: Int) {
        wanted = true; self.host = host
        hello = (try? JSONSerialization.data(withJSONObject: ["width": width, "height": height, "fps": fps])) ?? Data()
        connect()
    }
    func stop() {
        wanted = false; retry?.cancel(); retry = nil
        connection?.cancel(); connection = nil; setConnected(false)
    }
    func touch(x: Double, y: Double, action: UInt8) {
        let px = UInt16(clamping: Int((min(max(x, 0), 1) * 10000).rounded()))
        let py = UInt16(clamping: Int((min(max(y, 0), 1) * 10000).rounded()))
        send(0x11, Data([UInt8(px >> 8), UInt8(px & 0xff), UInt8(py >> 8), UInt8(py & 0xff), action]))
    }
    func requestKeyFrame() { send(0x12, Data()) }

    private func setConnected(_ value: Bool) {
        guard connected != value else { return }
        connected = value; onConnected?(value)
    }
    private func connect() {
        guard wanted, !host.isEmpty else { return }
        connection?.cancel()
        let tcp = NWProtocolTCP.Options(); tcp.noDelay = true; tcp.connectionTimeout = 5
        let c = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: PiBridgeSettings.port)!, using: NWParameters(tls: nil, tcp: tcp))
        connection = c
        c.stateUpdateHandler = { [weak self, weak c] state in
            guard let self, let c, c === self.connection else { return }
            switch state {
            case .ready:
                self.onLog?("Pi bridge connected at \(self.host)")
                self.setConnected(true); self.send(0x10, self.hello); self.readHeader(c)
            case .failed, .cancelled:
                self.setConnected(false); self.scheduleRetry()
            case .waiting:
                self.setConnected(false); c.cancel()
            default: break
            }
        }
        c.start(queue: queue)
    }
    private func scheduleRetry() {
        guard wanted else { return }
        retry?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.connect() }
        retry = work; queue.asyncAfter(deadline: .now() + 3, execute: work)
    }
    private func readHeader(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] data, _, done, error in
            guard let self, c === self.connection else { return }
            guard let data, data.count == 4, error == nil, !done else { c.cancel(); return }
            let length = data.reduce(0) { ($0 << 8) | Int($1) }
            guard (1...4_000_000).contains(length) else { self.onLog?("Pi bridge sent a bad frame; reconnecting"); c.cancel(); return }
            self.readBody(c, length)
        }
    }
    private func readBody(_ c: NWConnection, _ length: Int) {
        c.receive(minimumIncompleteLength: length, maximumLength: length) { [weak self] data, _, done, error in
            guard let self, c === self.connection else { return }
            guard let data, data.count == length, error == nil else { c.cancel(); return }
            let type = data[data.startIndex]; let payload = data.dropFirst()
            switch type {
            case 0x01: self.onVideo?(Data(payload))
            case 0x02: self.onLog?("Pi bridge: " + (String(data: payload, encoding: .utf8) ?? ""))
            default: break
            }
            if done { c.cancel() } else { self.readHeader(c) }
        }
    }
    private func send(_ type: UInt8, _ payload: Data) {
        guard connected, let c = connection else { return }
        let length = payload.count + 1
        var frame = Data([UInt8(length >> 24 & 0xff), UInt8(length >> 16 & 0xff), UInt8(length >> 8 & 0xff), UInt8(length & 0xff), type])
        frame.append(payload)
        c.send(content: frame, completion: .contentProcessed { _ in })
    }
}
