#!/bin/bash
set -euo pipefail

# Check running as root
if [[ $EUID -ne 0 ]]; then
    echo "Please run with sudo or as root."
    exit 1
fi

# Check operating system
source /etc/os-release

if [[ "$ID" != debian || "$VERSION_ID" != 12 ]]; then
    echo "This script is intended for Debian 12 only."
    exit 1
fi

export DEBIAN_FRONTEND=noninteractive

# Install required packages
echo "Installing required packages..."

apt-get update
apt-get install -y \
    unattended-upgrades \
    apt-listchanges \
    apt-config-auto-update

# Configure unattended upgrades
echo "Configuring unattended upgrades..."

cat > /etc/apt/apt.conf.d/99unattended-upgrades-local <<'APT'
Unattended-Upgrade::Origins-Pattern {
    "origin=Debian,codename=${distro_codename}-updates";
};

Unattended-Upgrade::Remove-Unused-Kernel-Packages "true";
Unattended-Upgrade::Remove-New-Unused-Dependencies "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";

Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-WithUsers "true";
APT

# Enable daily automatic updates
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'APT'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT

# Configure daily upgrade timer
echo "Configuring daily upgrade timer..."

install -d -m 0755 \
    /etc/systemd/system/apt-daily-upgrade.timer.d

cat > /etc/systemd/system/apt-daily-upgrade.timer.d/override.conf <<'TIMER'
[Timer]
OnCalendar=
OnCalendar=03:00
RandomizedDelaySec=60m
TIMER

# Reload systemd and enable timers
systemctl daemon-reload

systemctl enable apt-daily.timer apt-daily-upgrade.timer
systemctl start apt-daily.timer
systemctl restart apt-daily-upgrade.timer

# Display effective configuration
echo "Effective APT configuration:"

apt-config dump | grep -E \
    '^(APT::Periodic|Unattended-Upgrade::(Origins-Pattern|Remove-|Automatic-Reboot))'

# Display next scheduled upgrade
echo "Next scheduled upgrade:"

systemctl --no-pager status apt-daily-upgrade.timer
systemctl --no-pager list-timers apt-daily-upgrade.timer

echo "Automatic update configuration complete."
