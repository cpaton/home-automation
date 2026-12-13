# Beelink Steam Headless

One monitor-free KDE Wayland/Steam desktop using the Radeon 680M and Sunshine.
Ubuntu is an upstream candidate platform: verify rendering and hardware encoding,
then browser and Moonlight streaming, rather than assuming a running container works.

## Files and network

- Git-managed setup: `/opt/home-automation/steam-headless` (this directory).
- All persistent data: `/opt/steam-headless/{home,games,state,journal}`.
- Local configuration: `/opt/steam-headless/.env`; `.env.example` is only a template.
- Runtime results and deployed address/digest: `/opt/steam-headless/deployment-notes.md`.
- Existing external Docker network `lan`: macvlan on trusted `eno1`,
  `192.168.0.0/24`, gateway `192.168.0.1`. Never attach to IoT `lt-lan` or use host networking.
- DNS and search domain are explicitly `192.168.0.1` / `lan`, rather than the host's
  shared resolver and IoT search domain.
- Allocate an unused static address outside router DHCP (`.100-.254`), excluding
  host `.22` and gateway `.1`. Docker macvlan does not request a DHCP lease.
- The switch must allow multiple MAC addresses on the trusted port. Router rules
  must block IoT-initiated access, including IPv6 if enabled: macvlan traffic
  bypasses the host's ordinary IP firewall. This setup does not change router rules.

The required container capabilities and relaxed seccomp/AppArmor settings follow
the upstream example, but are not a strong security boundary. Never replace them
with privileged mode or expose the Docker socket. Do not install a host desktop,
Steam, or Mesa gaming packages, restart Docker, or alter existing services.

## Prepare and validate

Run on the Beelink after confirming the address and firewall boundary:

```sh
cd /opt/home-automation/steam-headless
sudo ./setup.sh <reserved-trusted-LAN-IP>
python3 ./test-config.py
./compose.sh config --quiet
```

Setup checks devices, kernel limits, and the existing network. It creates only
missing data directories/configuration, preserving existing data and ownership.
It refuses to overwrite a different local IP setting and never starts containers.
It does not establish whether a LAN address is unused: check router assignments
and other static hosts first. Do not put runtime data, logs, or credentials in Git.

## Start and stop

The deployed image is pinned by digest in `compose.yaml`. Before first startup,
resolve `josh5/steam-headless:2`, verify it is the current Wayland/systemd image,
and pin its registry digest (not its local image ID).

```sh
./compose.sh pull
./compose.sh up -d
./compose.sh ps
./compose.sh down
```

The wrapper selects this project's Compose file and the external `.env` from any
working directory, ignoring an exported `STEAM_HEADLESS_IP` so it cannot override
the validated address in that file. `down` leaves the data and existing `lan` network intact.
Never run `down -v`, delete profile/state directories, or prune volumes as a repair.
Initial limits are 8 CPU equivalents, 12 GiB container RAM, and a 1080p/60 display.
Graphics share host RAM. Review resource pressure before increasing these limits.
Back up home/state and save data outside Git before changing the image digest.

## First run from Windows

1. Retrieve the temporary password in your own private terminal, not chat/log files:

   ```sh
   ssh bee-root 'docker exec steam-headless cat /var/lib/steam-headless/auth/bootstrap-password'
   ```

2. Open `https://<gaming-ip>:8483` in Edge, using the container address from the
   external `.env`, not the host address. Accept the expected self-signed certificate.
   Complete setup as `steamheadless`, choosing your own permanent password.
3. Open Desktop Portal, check image, audio and input, and sign into Steam yourself.
   Add `/mnt/games` as a Steam library. Handle Steam Guard privately.
4. Install Moonlight on Windows if needed. Add the gaming IP, then enter its pairing
   PIN through SHUI's Sunshine page. Start with 1080p/60, H.264, SDR, 15-20 Mb/s.
5. Test Desktop and a modest game. Confirm audio/input and real Sunshine VA-API
   encoding during the stream. SHUI's encoder probe alone does not prove Sunshine.

Macvlan blocks direct parent-host-to-container access by default. Windows can
connect normally; no host shim is required. A host-side curl failure is expected.

## Diagnostics

```sh
docker exec steam-headless systemctl --failed --no-pager
docker exec steam-headless vulkaninfo --summary
docker exec steam-headless vainfo --display drm --device /dev/dri/renderD128
docker exec steam-headless journalctl -u steam-headless-plasma.service --no-pager
docker exec steam-headless /usr/local/bin/steam-headless-healthcheck
docker exec steam-headless curl -k -s -o /dev/null -w '%{http_code}\n' https://127.0.0.1:8483/
docker inspect steam-headless --format '{{json .NetworkSettings.Networks}}'
docker inspect steam-headless --format '{{range .Mounts}}{{println .Source "->" .Destination}}{{end}}'
docker stats --no-stream steam-headless
```

Confirm the compositor uses hardware rendering, not llvmpipe; VA-API must report
H.264 encode entrypoints. Inspect narrowly filtered SHUI/Sunshine logs for actual
encoder selection. Unfiltered container startup logs contain the bootstrap password:
do not save, publish, or commit them. Keep diagnostic results outside the checkout.

Sources: [deployment](https://steamheadless.com/docs/installation/deployment/docker-compose),
[macvlan](https://steamheadless.com/docs/installation/networking/macvlan),
[GPU](https://steamheadless.com/docs/installation/configuration/gpu),
[first run](https://steamheadless.com/docs/shui/first-run).
