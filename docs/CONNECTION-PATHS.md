# Connection paths

Setup lists each way CarPlay can reach the iPad, with its own on/off switch.
Beta paths stay hidden until **Advanced → Beta → Show beta connection paths** is on.

| Path | Where | Status | How it works |
|---|---|---|---|
| Home Wi-Fi | iPhone | Works | Both devices on one Wi-Fi network; the iPhone gives iOS that network for CarPlay. |
| Travel router in the car | iPhone | Works (same mechanism) | A small USB-powered router (no internet needed). Used automatically while the iPhone is joined to it. Its password is kept in the Keychain. |
| iPad's Personal Hotspot | iPhone | Needs an active iPad data plan: without one, iOS greys out Personal Hotspot even with Cellular Data on (checked 2026-12-27), so there is no local-only hotspot | A cellular iPad with a hotspot-capable data plan shares its hotspot; the iPhone joins it and keeps its own cellular data. The iPad receiver uses its hotspot address automatically. Used automatically while the iPhone is joined to it. Password kept in the Keychain. |
| Raspberry Pi bridge | iPad | Beta, untested on hardware | A CarPlay adapter on a Pi sends the picture to the iPad. See `Tools/pi-bridge`. |
| USB cable, iPhone to iPad | iPhone | Beta, refused by iOS | Sends iOS only the cable address. Used only when no Wi-Fi path applies. |

## Choosing a path (iPhone)
1. Travel router, if it is on and the iPhone is joined to it.
2. iPad's Personal Hotspot, if it is on and the iPhone is joined to it.
3. Home Wi-Fi, if it is on and filled in (and the iPhone is on it, or its network is unknown).
4. Travel router, then iPad's hotspot, then home Wi-Fi: the first that is on and filled in.
5. USB cable (beta), if it is on and no Wi-Fi path applies.

## Why the USB cable path fails
Tested 2026-12-26 with the iPhone cabled straight to the iPad. The iPad is reachable
over the cable (link-local 169.254.x), but iOS answers
`USB eligible: N (USB transport type mismatch:8)`: CarPlay over USB needs a real
USB hardware accessory. Every CoreAccessories transport type (0 USB Device Mode …
8 USB Host Mode) and connection type (1 Lightning, 2 Bluetooth, 6 USB) was tried;
iOS refused every attempt it logged. The Pi bridge exists for that case: the
adapter is real hardware.
