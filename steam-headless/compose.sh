#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# Shell variables otherwise override --env-file and could select a conflicting IP.
unset STEAM_HEADLESS_IP
exec docker compose \
  --env-file /opt/steam-headless/.env \
  -f "$script_dir/compose.yaml" "$@"
