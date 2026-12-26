#!/usr/bin/env python3
"""TDS Car Kit Pi bridge (beta).

Runs on a Raspberry Pi with a Carlinkit-style CarPlay adapter (USB 1314:1520 or
1314:1521) plugged in. The iPhone connects to the adapter (by cable or wirelessly),
the adapter sends the CarPlay picture to the Pi over USB, and this program passes
it to the TDS Car Kit app on the iPad over the network (TCP port 7020).

The adapter protocol follows the open-source node-carplay project (MIT).
Untested on hardware so far: report what the log says.

iPad link, both directions: 4-byte big-endian length (type + payload), 1 type byte, payload.
  Pi -> iPad  0x01 H.264 Annex-B access unit, 0x02 status text
  iPad -> Pi  0x10 hello JSON {"width","height","fps"}, 0x11 touch (x u16, y u16 of 10000, action u8),
              0x12 key frame request
"""
import argparse, json, logging, socket, struct, subprocess, threading, time

try:
    import usb.core, usb.util
except ImportError:  # pragma: no cover
    raise SystemExit("pyusb is missing: sudo apt install python3-usb")

LOG = logging.getLogger("pi-bridge")
MAGIC = 0x55AA55AA
VENDOR, PRODUCTS = 0x1314, (0x1520, 0x1521)
# Adapter message types
OPEN, PLUGGED, PHASE, UNPLUGGED, TOUCH, VIDEO, AUDIO, COMMAND = 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08
BOX_SETTINGS, SEND_FILE, HEARTBEAT, SOFTWARE_VERSION = 0x19, 0x99, 0xAA, 0xCC
# Adapter commands
CMD = {"frame": 12, "wifi24g": 24, "wifi5g": 25, "audioTransferOff": 23, "mic": 7,
       "wifiEnable": 1000, "wifiConnect": 1002}
TOUCH_ACTIONS = {0: 14, 1: 15, 2: 16}   # down, move, up
# Audio formats by decode type: (rate, channels)
AUDIO_FORMATS = {1: (44100, 2), 2: (44100, 2), 3: (8000, 1), 4: (48000, 2), 5: (16000, 1), 6: (24000, 1), 7: (16000, 2)}


def header(kind, length):
    return struct.pack("<IIII", MAGIC, length, kind, (~kind) & 0xFFFFFFFF)


class Adapter:
    """The CarPlay adapter on USB."""

    def __init__(self, on_video, on_status, audio=False):
        self.on_video, self.on_status, self.audio = on_video, on_status, audio
        self.dev = self.ep_in = self.ep_out = None
        self.lock = threading.Lock()
        self.running = False
        self.players = {}

    def find(self):
        for product in PRODUCTS:
            dev = usb.core.find(idVendor=VENDOR, idProduct=product)
            if dev is not None:
                return dev
        return None

    def open(self, width, height, fps):
        dev = self.find()
        if dev is None:
            raise RuntimeError("No CarPlay adapter found on USB (looking for 1314:1520/1521)")
        try:
            dev.reset(); time.sleep(3)
        except usb.core.USBError:
            pass
        dev = self.find() or dev
        try:
            if dev.is_kernel_driver_active(0):
                dev.detach_kernel_driver(0)
        except (NotImplementedError, usb.core.USBError):
            pass
        dev.set_configuration()
        intf = dev.get_active_configuration()[(0, 0)]
        self.ep_in = usb.util.find_descriptor(intf, custom_match=lambda e: usb.util.endpoint_direction(e.bEndpointAddress) == usb.util.ENDPOINT_IN)
        self.ep_out = usb.util.find_descriptor(intf, custom_match=lambda e: usb.util.endpoint_direction(e.bEndpointAddress) == usb.util.ENDPOINT_OUT)
        if self.ep_in is None or self.ep_out is None:
            raise RuntimeError("Adapter endpoints not found")
        self.dev = dev
        self.running = True
        # Start-up sequence, as node-carplay sends it.
        self.send_number(160, "/tmp/screen_dpi")
        self.send(OPEN, struct.pack("<7i", width, height, fps, 5, 49152, 2, 2))
        self.send_number(0, "/tmp/night_mode")
        self.send_number(0, "/tmp/hand_drive_mode")
        self.send_number(1, "/tmp/charge_mode")
        self.send_file("/etc/box_name", b"TDS Car Kit")
        settings = {"mediaDelay": 300, "syncTime": int(time.time()), "androidAutoSizeW": width, "androidAutoSizeH": height}
        self.send(BOX_SETTINGS, json.dumps(settings).encode())
        for name in ("wifiEnable", "wifi5g", "mic", "audioTransferOff"):
            self.command(name)
        threading.Timer(1.0, lambda: self.command("wifiConnect")).start()
        threading.Thread(target=self.heartbeat, daemon=True).start()
        threading.Thread(target=self.read_loop, daemon=True).start()
        self.on_status(f"Adapter opened at {width}x{height} {fps} fps; connect the iPhone to it")

    def close(self):
        self.running = False
        for player in self.players.values():
            player.kill()
        self.players.clear()
        if self.dev is not None:
            usb.util.dispose_resources(self.dev)
        self.dev = None

    def send(self, kind, payload=b""):
        if self.dev is None:
            return
        with self.lock:
            try:
                self.ep_out.write(header(kind, len(payload)) + payload, timeout=1000)
            except usb.core.USBError as error:
                LOG.warning("USB write failed: %s", error)

    def send_file(self, name, content):
        encoded = name.encode() + b"\0"
        self.send(SEND_FILE, struct.pack("<I", len(encoded)) + encoded + struct.pack("<I", len(content)) + content)

    def send_number(self, value, name):
        self.send_file(name, struct.pack("<I", value))

    def command(self, name):
        self.send(COMMAND, struct.pack("<I", CMD[name]))

    def touch(self, x, y, action):
        self.send(TOUCH, struct.pack("<IIII", TOUCH_ACTIONS.get(action, 15), x, y, 0))

    def heartbeat(self):
        while self.running:
            self.send(HEARTBEAT)
            time.sleep(2)

    def read_loop(self):
        buffer = bytearray()
        while self.running:
            try:
                buffer += bytes(self.ep_in.read(16384, timeout=3000))
            except usb.core.USBTimeoutError:
                continue
            except usb.core.USBError as error:
                self.on_status(f"Adapter disconnected: {error}")
                self.running = False
                break
            while len(buffer) >= 16:
                magic, length, kind, check = struct.unpack_from("<IIII", buffer)
                if magic != MAGIC or check != (~kind) & 0xFFFFFFFF:
                    found = buffer.find(struct.pack("<I", MAGIC), 1)   # resync on the next header
                    del buffer[:found if found > 0 else len(buffer)]
                    continue
                if len(buffer) < 16 + length:
                    break
                payload = bytes(buffer[16:16 + length]); del buffer[:16 + length]
                self.handle(kind, payload)

    def handle(self, kind, payload):
        if kind == VIDEO and len(payload) > 20:
            self.on_video(payload[20:])
        elif kind == PLUGGED:
            self.on_status("iPhone connected to the adapter")
        elif kind == UNPLUGGED:
            self.on_status("iPhone disconnected from the adapter")
        elif kind == PHASE and len(payload) >= 4:
            LOG.info("Adapter phase %d", struct.unpack("<I", payload[:4])[0])
        elif kind == SOFTWARE_VERSION:
            self.on_status("Adapter software " + payload.split(b"\0")[0].decode(errors="replace"))
        elif kind == AUDIO and self.audio and len(payload) > 12:
            self.play_audio(payload)

    def play_audio(self, payload):
        decode_type, _volume, _audio_type = struct.unpack("<IfI", payload[:12])
        pcm = payload[12:]
        if len(pcm) < 16 or decode_type not in AUDIO_FORMATS:
            return
        rate, channels = AUDIO_FORMATS[decode_type]
        player = self.players.get(decode_type)
        if player is None or player.poll() is not None:
            player = subprocess.Popen(["aplay", "-q", "-t", "raw", "-f", "S16_LE", "-r", str(rate), "-c", str(channels)], stdin=subprocess.PIPE)
            self.players[decode_type] = player
        try:
            player.stdin.write(pcm)
        except BrokenPipeError:
            self.players.pop(decode_type, None)


class Bridge:
    """TCP server for the iPad (one iPad at a time)."""

    def __init__(self, port, audio):
        self.port = port
        self.client = None
        self.client_lock = threading.Lock()
        self.adapter = Adapter(self.forward_video, self.status, audio=audio)
        self.adapter_config = None

    def status(self, text):
        LOG.info(text)
        self.send(0x02, text.encode())

    def send(self, kind, payload):
        with self.client_lock:
            if self.client is None:
                return
            try:
                self.client.sendall(struct.pack(">I", len(payload) + 1) + bytes([kind]) + payload)
            except OSError:
                self.client = None

    def forward_video(self, data):
        self.send(0x01, data)

    def ensure_adapter(self, width, height, fps):
        config = (width, height, fps)
        if self.adapter.running and self.adapter_config == config:
            self.adapter.command("frame")
            return
        self.adapter.close()
        try:
            self.adapter.open(width, height, fps)
            self.adapter_config = config
        except Exception as error:  # noqa: BLE001 - reported to the iPad
            self.status(f"Could not open the adapter: {error}")

    def serve(self):
        server = socket.socket(socket.AF_INET6, socket.SOCK_STREAM)
        server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        server.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
        server.bind(("::", self.port)); server.listen(1)
        LOG.info("Waiting for the iPad on port %d", self.port)
        while True:
            conn, address = server.accept()
            conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            LOG.info("iPad connected from %s", address[0])
            with self.client_lock:
                if self.client is not None:
                    self.client.close()
                self.client = conn
            threading.Thread(target=self.client_loop, args=(conn,), daemon=True).start()

    def client_loop(self, conn):
        def read(count):
            data = b""
            while len(data) < count:
                chunk = conn.recv(count - len(data))
                if not chunk:
                    raise ConnectionError
                data += chunk
            return data
        try:
            while True:
                length = struct.unpack(">I", read(4))[0]
                if not 1 <= length <= 65536:
                    break
                body = read(length)
                kind, payload = body[0], body[1:]
                if kind == 0x10:
                    hello = json.loads(payload or b"{}")
                    self.ensure_adapter(int(hello.get("width", 1280)), int(hello.get("height", 720)), int(hello.get("fps", 30)))
                elif kind == 0x11 and len(payload) == 5:
                    x, y, action = struct.unpack(">HHB", payload)
                    self.adapter.touch(x, y, action)
                elif kind == 0x12:
                    self.adapter.command("frame")
        except (ConnectionError, OSError, ValueError):
            pass
        LOG.info("iPad disconnected")
        with self.client_lock:
            if self.client is conn:
                self.client = None
        conn.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--port", type=int, default=7020)
    parser.add_argument("--audio", action="store_true", help="play CarPlay audio on the Pi's audio output (aplay)")
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args()
    logging.basicConfig(level=logging.DEBUG if args.verbose else logging.INFO, format="%(asctime)s %(message)s")
    Bridge(args.port, args.audio).serve()


if __name__ == "__main__":
    main()
