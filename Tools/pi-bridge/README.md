# Pi bridge (beta)

Shows CarPlay on the iPad through a Raspberry Pi and a Carlinkit-style CarPlay
adapter, for cars with no Wi-Fi network both devices can share.

```
iPhone ──(cable or wireless CarPlay)──▶ CarPlay adapter ──USB──▶ Raspberry Pi ──network──▶ iPad (TDS Car Kit)
```

**Status: untested on hardware.** The adapter protocol follows the open-source
node-carplay project. Touch and the picture are supported; audio plays on the Pi's
own output with `--audio` (or pair the iPhone to the car stereo by Bluetooth).

## You need
- Raspberry Pi 4, 5 or Zero 2 W with Raspberry Pi OS (hostname `carkit-pi` makes the default address work)
- A Carlinkit CPC200-CCPA style adapter (USB ID 1314:1520 or 1314:1521)
- A network between the Pi and the iPad: the same Wi-Fi (for example the travel router), or the Pi's USB-C port as USB Ethernet (`--usb-gadget`)

## Install (on the Pi)
```
git clone https://github.com/thebestbradley/tds-car-kit && cd tds-car-kit/Tools/pi-bridge
sudo sh install.sh            # add --audio and/or --usb-gadget
journalctl -u carkit-pi-bridge -f
```

## On the iPad
Setup → Show advanced settings → Beta → **Show beta connection paths**, turn on
**Raspberry Pi bridge**, and set the address (`carkit-pi.local`, or `10.55.0.1` with the USB gadget).
Start the display; the picture appears when the iPhone connects to the adapter.

## Link format (TCP 7020)
Each message: 4-byte big-endian length (type + payload), 1 type byte, payload.

| Direction | Type | Payload |
|---|---|---|
| Pi → iPad | `0x01` | H.264 Annex-B access unit |
| Pi → iPad | `0x02` | status text |
| iPad → Pi | `0x10` | hello JSON `{"width","height","fps"}` (opens the adapter at that size) |
| iPad → Pi | `0x11` | touch: x u16, y u16 (0–10000), action u8 (0 down, 1 move, 2 up) |
| iPad → Pi | `0x12` | key frame request |
