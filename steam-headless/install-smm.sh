#!/usr/bin/env bash
# Install only the manager and launchers; do not launch it or change game mods.
set -euo pipefail

docker exec --interactive --user 1000 --env HOME=/home/steamheadless steam-headless bash -s <<'CONTAINER'
set -euo pipefail

version=3.1.0
expected_sha256=ce69b68903b6e6c931218b3ce2cc08574646db86e1544dd9f14c5897f83d15dd
url="https://github.com/satisfactorymodding/SatisfactoryModManager/releases/download/v${version}/SatisfactoryModManager_linux_amd64.AppImage"
app="$HOME/Applications/SatisfactoryModManager.AppImage"
launcher="$HOME/.local/share/applications/satisfactory-mod-manager.desktop"
desktop="$HOME/Desktop/satisfactory-mod-manager.desktop"

for directory in "$HOME/Applications" "$HOME/.local/share/applications" "$HOME/Desktop"; do
  if [[ -L "$directory" || ( -e "$directory" && ! -d "$directory" ) ]]; then
    echo "Refusing unexpected directory: $directory" >&2
    exit 1
  fi
  mkdir -p -- "$directory"
done
for path in "$app" "$launcher" "$desktop"; do
  if [[ -L "$path" || ( -e "$path" && ! -f "$path" ) ]]; then
    echo "Refusing unexpected file: $path" >&2
    exit 1
  fi
done

download="$(mktemp "$HOME/Applications/.smm-download.XXXXXX")"
entry="$(mktemp --suffix=.desktop "$HOME/.local/share/applications/.smm-launcher.XXXXXX")"
trap 'rm -f -- "$download" "$entry"' EXIT

cat > "$entry" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Satisfactory Mod Manager
Comment=Manage Satisfactory mods; close the game and back up saves first
Exec=/home/steamheadless/Applications/SatisfactoryModManager.AppImage
Icon=applications-games
Terminal=false
Categories=Game;Utility;
StartupNotify=true
DESKTOP
desktop-file-validate "$entry"
for path in "$launcher" "$desktop"; do
  if [[ -e "$path" ]] && ! cmp --silent "$entry" "$path"; then
    echo "Existing launcher differs; inspect rather than overwriting: $path" >&2
    exit 1
  fi
done

if [[ -f "$app" ]]; then
  printf '%s  %s\n' "$expected_sha256" "$app" | sha256sum --check --status
else
  curl --fail --location --silent --show-error --retry 3 --connect-timeout 15 \
    --proto '=https' --proto-redir '=https' "$url" --output "$download"
  printf '%s  %s\n' "$expected_sha256" "$download" | sha256sum --check --status
  chmod 0755 "$download"
  mv --no-clobber -- "$download" "$app"
  printf '%s  %s\n' "$expected_sha256" "$app" | sha256sum --check --status
fi
chmod u+x "$app"

for path in "$launcher" "$desktop"; do
  if [[ ! -e "$path" ]]; then
    install -m 0755 "$entry" "$path"
  fi
  chmod u+x "$path"
done
update-desktop-database "$HOME/.local/share/applications"
"$app" --appimage-version
printf 'Installed Satisfactory Mod Manager %s with verified SHA-256. No game/mod files changed and manager not launched.\n' "$version"
CONTAINER
