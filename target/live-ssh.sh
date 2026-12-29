#!/bin/bash
# Run in the live session: sudo bash /cdrom/snapkit/live-ssh.sh
# Starts key-only SSH in memory, so the rest can be done from another computer. Changes no disk.
set -euo pipefail
fail() { printf 'STOP: %s\n' "$*" >&2; exit 1; }
kit=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
[[ $EUID == 0 ]] || fail 'Run with sudo.'
[[ $(findmnt -nro FSTYPE /) == overlay ]] || fail 'This is not the live USB session.'
(cd "$kit" && sha256sum --quiet -c SHA256SUMS) || fail 'The kit on this USB stick is damaged.'
[[ -s $kit/authorized_keys ]] || fail 'This kit has no SSH key.'
# shellcheck source=/dev/null
. "$kit/profile.env"
[[ $(tr -d '\0' </proc/device-tree/model) == "$MODEL" ]] || fail "Boot the menu entry for $DEVICE_NAME."
if ! command -v sshd >/dev/null; then
    apt-get -q update || fail 'Connect to a network first.'
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends openssh-server
fi
install -d -m 0700 /root/.ssh
install -m 0600 "$kit/authorized_keys" /root/.ssh/authorized_keys
cat >/etc/ssh/sshd_config.d/00-snapkit.conf <<'CONF'
PermitRootLogin prohibit-password
PasswordAuthentication no
KbdInteractiveAuthentication no
CONF
ssh-keygen -A >/dev/null
systemctl restart ssh
systemctl is-active --quiet ssh || fail 'SSH did not start. See: journalctl -u ssh'
printf '\nLog in as root from the computer that has your private key:\n'
ip -brief -4 address show up scope global | awk '{sub("/.*","",$3); print "  ssh root@" $3}'
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
