#!/bin/bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo 'Please run as root or with sudo.' >&2
    exit 1
fi

source /etc/os-release
packages=(unattended-upgrades apt-listchanges)
case "$ID:$VERSION_ID" in
    debian:12|debian:13)
        origin_pattern='origin=Debian,codename=${distro_codename}-updates'
        packages+=(apt-config-auto-update)
        ;;
    ubuntu:24.04|ubuntu:26.04)
        origin_pattern='origin=Ubuntu,archive=${distro_codename}-updates'
        ;;
    *)
        echo "Unsupported OS: ${PRETTY_NAME:-unknown}" >&2
        exit 1
        ;;
esac

echo "Configuring automatic updates on $PRETTY_NAME"
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a
apt-get update
apt-get install -y -o Dpkg::Options::=--force-confold "${packages[@]}"

cat > /etc/apt/apt.conf.d/99unattended-upgrades-local <<APT
Unattended-Upgrade::Origins-Pattern {
    "$origin_pattern";
};
Unattended-Upgrade::Remove-Unused-Kernel-Packages "true";
Unattended-Upgrade::Remove-New-Unused-Dependencies "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-WithUsers "true";
APT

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

# Validate APT configuration before activating timers.
apt-config dump > /dev/null
systemctl daemon-reload
systemctl enable --now apt-daily.timer apt-daily-upgrade.timer
systemctl restart apt-daily-upgrade.timer

echo 'Effective APT configuration:'
apt-config dump | grep -E '^(APT::Periodic|Unattended-Upgrade::(Origins-Pattern|Allowed-Origins|Remove-|Automatic-Reboot))'
echo 'Next scheduled upgrade:'
systemctl --no-pager list-timers apt-daily-upgrade.timer
systemctl --no-pager status apt-daily-upgrade.timer
echo 'Automatic update configuration complete.'