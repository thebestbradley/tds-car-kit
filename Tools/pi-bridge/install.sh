#!/bin/sh
# Installs the TDS Car Kit Pi bridge on Raspberry Pi OS. Run on the Pi:  sudo sh install.sh [--audio] [--usb-gadget]
set -eu
[ "$(id -u)" = 0 ] || { echo "Run with sudo"; exit 1; }
AUDIO=""; GADGET=0
for arg in "$@"; do case "$arg" in --audio) AUDIO=" --audio";; --usb-gadget) GADGET=1;; esac; done
apt-get update -qq && apt-get install -y -qq python3-usb alsa-utils
install -d /opt/carkit-pi-bridge
install -m 0755 "$(dirname "$0")/carkit_pi_bridge.py" /opt/carkit-pi-bridge/
sed "s|carkit_pi_bridge.py|carkit_pi_bridge.py$AUDIO|" "$(dirname "$0")/carkit-pi-bridge.service" > /etc/systemd/system/carkit-pi-bridge.service
systemctl daemon-reload && systemctl enable --now carkit-pi-bridge
if [ "$GADGET" = 1 ]; then
  # USB Ethernet to the iPad over the Pi's USB-C port (Pi 4 / Zero 2 W). The iPad gets 10.55.0.2; the Pi is 10.55.0.1.
  BOOT=/boot/firmware; [ -d "$BOOT" ] || BOOT=/boot
  grep -q '^dtoverlay=dwc2' "$BOOT/config.txt" || echo 'dtoverlay=dwc2' >> "$BOOT/config.txt"
  grep -q 'modules-load=dwc2,g_ether' "$BOOT/cmdline.txt" || sed -i 's/rootwait/rootwait modules-load=dwc2,g_ether/' "$BOOT/cmdline.txt"
  apt-get install -y -qq dnsmasq
  cat > /etc/dnsmasq.d/carkit-usb0.conf <<'CONF'
interface=usb0
dhcp-range=10.55.0.2,10.55.0.2,255.255.255.0,12h
dhcp-option=3
dhcp-option=6
CONF
  nmcli con add type ethernet ifname usb0 con-name carkit-usb0 ipv4.method manual ipv4.addresses 10.55.0.1/24 ipv6.method link-local 2>/dev/null || true
  systemctl enable dnsmasq
  echo "USB gadget set up. Reboot the Pi, then in TDS Car Kit on the iPad set the Pi bridge address to 10.55.0.1."
fi
echo "Pi bridge installed and running (port 7020). Logs: journalctl -u carkit-pi-bridge -f"
