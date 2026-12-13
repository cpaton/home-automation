# Home automation on this host

This checkout (`/opt/home-automation`) deploys **Home Assistant Container** and
supporting services with Docker Compose v2. It is not a Home Assistant OS or
Supervisor install. Compose and maintenance scripts are in Git; most live
configuration and persistent data are bind-mounted from elsewhere under `/opt`.

## Compose projects and operations

- The maintained file is `docker-compose/docker-compose.yaml`. The older
  `/opt/docker-compose.yaml` is not used by any of the inspected containers.
  `docker-compose/docker-network-lt-lan.json` is an old network inspection
  snapshot, not a config file to apply. `notes.md` records the network creation command.
- The PowerShell helpers (`pwsh`) explicitly target project `home-automation`.
  At inspection, seven containers belonged to it: `homeassistant`, `mosquitto`,
  `zigbee2mqtt`, `esphome`, `portainer`, `multicast-relay`, and `cron`. **`onedrive`
  belongs to project `docker-compose`**, even though it uses the same Compose file.
  Check ownership with `docker compose ls --all` and `docker ps -a`. A full
  `scripts/up.ps1` runs `up --detach --remove-orphans` in `home-automation` and
  can hit a container-name conflict with the existing OneDrive container. Don't
  remove or migrate it just to make a blanket `up` work.
- From the repo root, validate without deploying:
  `docker compose -p home-automation -f docker-compose/docker-compose.yaml config --quiet`.
  `pwsh -File scripts/restart.ps1 -Service <service>` restarts an existing
  container in `home-automation`; it does not apply Compose changes.
- This is a live host. Inspect first; don't restart or recreate services,
  change networks, modify data, or prune Docker resources unless requested.

## Services and host data

The Compose network key `home-assistant` refers to the **external** `lt-lan`
macvlan: parent `enp4s0`, subnet `192.168.10.0/24`, gateway `192.168.10.1`.
Use the container LAN addresses from a reachable client, not the Docker host's
IP. Macvlan normally prevents direct access from the parent host, so a failed
host-side probe isn't sufficient evidence of an outage.

| Service | How to reach it / what it does | Persistent host paths |
| --- | --- | --- |
| `homeassistant` | `192.168.10.50:8123`; host D-Bus mounted read-only | `/opt/homeassistant/config` |
| `mosquitto` | `mqtt.lt.lan` → `192.168.10.51:1883`; anonymous access disabled. Compose declares `9001` too, but the on-disk config only sets up listener `1883`. | `/opt/mosquitto/{config,data,log}` |
| `zigbee2mqtt` | `192.168.10.52:8080`; Sonoff USB coordinator mapped by `/dev/serial/by-id` to `/dev/ttyUSB0`; depends on Mosquitto | `/opt/zigbee2mqtt/data` |
| `esphome` | `192.168.10.53:6052` | `/opt/esphome` |
| `portainer` | Host port `9000` published on all interfaces; mounts Docker socket | `/opt/portainer` |
| `multicast-relay` | Host networking; relays between `eno1` and `enp4s0` with mDNS disabled (`--noMDNS`) | None |
| `cron` | Custom `cpaton/cron:latest` image (build with `cron/build.ps1`); mounts Docker socket plus repo scripts and schedule | `cron/scripts/`, `cron/cron.d/` in this repo |
| `onedrive` | Sync client, UID/GID `1000`; `onedrive/config/sync_list` selects backups and `youtube-playlists-app` | Repo `onedrive/config/`, `/home/craig/OneDrive`, `/var/log/onedrive` |

`/opt/ewelink` is legacy data; the service is commented out. The Compose files
contain a commented-out credential for it. Don't copy it; treat it as exposed
and rotate or revoke it if still valid. Keep tokens, live app configs,
databases, backups and logs out of Git. `/opt/containerd` is runtime
infrastructure; `/opt/microsoft/powershell` provides the host's `pwsh`.

## Backups

`cron/cron.d/backup` runs daily at `01:00` in the cron container. Its wrapper
(`cron/scripts/backup.ps1`) starts a disposable .NET SDK container to run
`scripts/backup.ps1` against the host data. The script writes `.tgz` archives
to `/home/craig/OneDrive/home-automation-backup`, with a default seven-day
daily retention window and one archive per month. It backs up Home Assistant,
Mosquitto, Zigbee2MQTT, ESPHome and legacy eWeLink, excluding selected logs and
the ESPHome build cache. It does not back up Portainer or Steam Headless. These
are archives of live files, not coordinated snapshots. The `2026-11-23` daily
archive was present at inspection; cloud sync and restore were not verified.

## Separate Steam Headless deployment

`steam-headless/` was untracked local work at inspection and supplies its own
running Compose project `steam-headless` (service `desktop`). Preserve it.
Its trusted network is the external `lan` macvlan on `eno1`
(`192.168.0.0/24`, gateway `192.168.0.1`), **not** `lt-lan`. The desktop was
at `192.168.0.23` (web UI `https://192.168.0.23:8483`). Use its `compose.sh`
wrapper and see `steam-headless/README.md` and
`/opt/steam-headless/deployment-notes.md`. Local settings are in
`/opt/steam-headless/.env`; data is under `/opt/steam-headless/{home,games,state,journal}`.
Do not share unfiltered Steam Headless startup logs: they can contain the
bootstrap password.

## Live snapshot (2026-11-23)

Home Assistant, ESPHome (healthy), Portainer, multicast relay, cron, OneDrive
and Steam Headless were running. Mosquitto was stopped (exit `255`); the
reason it exited was not established. Zigbee2MQTT repeatedly restarted after
failing to reach `mqtt.lt.lan` with `EHOSTUNREACH`. A brief `Up` in `docker ps`
did not mean it was healthy. For follow-up, check the broker first:
`/opt/mosquitto/log/mosquitto.log` and
`/opt/zigbee2mqtt/data/log/*/log.log` contain the application logs.
