#!/bin/bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo 'Please run with sudo or as root.' >&2
    exit 1
fi
source /etc/os-release
case "$ID:$VERSION_ID" in
    debian:12) origin=Debian ;;
    ubuntu:24.04) origin=Ubuntu ;;
    *) echo "Unsupported OS: $PRETTY_NAME" >&2; exit 1 ;;
esac
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

echo "Configuring automatic updates for $PRETTY_NAME"
apt-get update
apt-get install -y unattended-upgrades apt-listchanges
if [[ $ID == debian ]]; then
    apt-get install -y apt-config-auto-update
fi

cat > /etc/apt/apt.conf.d/99unattended-upgrades-local <<APT
Unattended-Upgrade::Origins-Pattern {
    "origin=$origin,codename=\${distro_codename}-updates";
};
Unattended-Upgrade::Remove-Unused-Kernel-Packages "true";
Unattended-Upgrade::Remove-New-Unused-Dependencies "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-WithUsers "true";
APT
# Ubuntu uses noble as codename and noble-updates as archive/suite.
if [[ $ID == ubuntu ]]; then
    sed -i 's/codename=/archive=/' /etc/apt/apt.conf.d/99unattended-upgrades-local
fi
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'APT'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT
install -d -m 0755 /etc/systemd/system/apt-daily-upgrade.timer.d
cat > /etc/systemd/system/apt-daily-upgrade.timer.d/override.conf <<'TIMER'
[Timer]
OnCalendar=
OnCalendar=03:00
RandomizedDelaySec=60m
TIMER
systemctl daemon-reload
systemctl enable --now apt-daily.timer apt-daily-upgrade.timer
systemctl restart apt-daily-upgrade.timer
apt-config dump | grep -E '^(APT::Periodic|Unattended-Upgrade::(Allowed-Origins|Origins-Pattern|Remove-|Automatic-Reboot))'
systemctl --no-pager list-timers apt-daily-upgrade.timer
echo 'Automatic update configuration complete.'
