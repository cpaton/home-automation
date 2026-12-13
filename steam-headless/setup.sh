#!/usr/bin/env bash
# Prepare data directories and local configuration; never start containers.
set -euo pipefail

if [[ $EUID -ne 0 || $# -ne 1 ]]; then
  echo "Usage: sudo $0 <reserved-trusted-LAN-IP>" >&2
  exit 1
fi

python3 - "$1" <<'PY'
import ipaddress
import json
import subprocess
import sys

address = ipaddress.IPv4Address(sys.argv[1])
network = ipaddress.IPv4Network('192.168.0.0/24')
if address not in network or int(str(address).split('.')[-1]) not in range(2, 100) or str(address) == '192.168.0.22':
    raise SystemExit('Choose an unused trusted IP from .2-.99, excluding the host .22; DHCP uses .100-.254.')
details = json.loads(subprocess.check_output(['docker', 'network', 'inspect', 'lan']))[0]
assert details['Driver'] == 'macvlan', 'lan must use macvlan'
assert details['Options'].get('parent') == 'eno1', 'lan must use trusted interface eno1'
assert any(item.get('Subnet') == str(network) and item.get('Gateway') == '192.168.0.1'
           for item in details['IPAM']['Config']), 'Unexpected trusted network subnet/gateway'
for endpoint in (details.get('Containers') or {}).values():
    if endpoint.get('IPv4Address', '').split('/')[0] == str(address):
        assert endpoint['Name'] == 'steam-headless', 'Address is already allocated to another container'
PY

for device in /dev/dri/renderD128 /dev/fuse /dev/uinput /dev/uhid; do
  [[ -c "$device" ]] || { echo "Missing device: $device" >&2; exit 1; }
done
[[ "$(stat -fc %T /sys/fs/cgroup)" == cgroup2fs ]]
[[ "$(sysctl -n fs.inotify.max_user_instances)" -ge 1024 ]]
[[ "$(sysctl -n vm.max_map_count)" -ge 1048576 ]]

ensure_directory() {
  local path="$1" mode="$2" owner="$3" group="$4"
  if [[ -L "$path" || ( -e "$path" && ! -d "$path" ) ]]; then
    echo "Refusing unexpected path: $path" >&2
    exit 1
  fi
  if [[ ! -d "$path" ]]; then
    install -d -m "$mode" -o "$owner" -g "$group" "$path"
  fi
}

ensure_directory /opt/steam-headless 0755 0 0
ensure_directory /opt/steam-headless/home 0700 1000 1000
ensure_directory /opt/steam-headless/games 0750 1000 1000
ensure_directory /opt/steam-headless/state 0700 0 0
ensure_directory /opt/steam-headless/journal 0755 0 0

env_file=/opt/steam-headless/.env
if [[ -L "$env_file" || ( -e "$env_file" && ! -f "$env_file" ) ]]; then
  echo "Refusing unexpected configuration path: $env_file" >&2
  exit 1
fi
if [[ -f "$env_file" ]]; then
  if [[ "$(cat "$env_file")" != "STEAM_HEADLESS_IP=$1" ]]; then
    echo "Existing $env_file differs; inspect it rather than overwriting." >&2
    exit 1
  fi
else
  (umask 077; set -o noclobber; printf 'STEAM_HEADLESS_IP=%s\n' "$1" > "$env_file")
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
"$script_dir/compose.sh" config --quiet
echo 'Setup validated; no containers started or host settings changed.'
