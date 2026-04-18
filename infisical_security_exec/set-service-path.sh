#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Find the service file
resolve_service_file() {
  local requested="${1:-${SERVICE_FILE:-}}"
  if [[ -n "$requested" ]]; then
    echo "$requested"
    return
  fi

  local candidates=(
    # Standard systemd unit search paths (man systemd.unit)
    "/etc/systemd/system/openclaw-gateway.service"
    "/run/systemd/system/openclaw-gateway.service"
    "/usr/local/lib/systemd/system/openclaw-gateway.service"
    "/usr/lib/systemd/system/openclaw-gateway.service"
    "/lib/systemd/system/openclaw-gateway.service"
    # User-level units
    "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/openclaw-gateway.service"
    "$HOME/.local/share/systemd/user/openclaw-gateway.service"
  )

  local path
  for path in "${candidates[@]}"; do
    if [[ -f "$path" ]]; then
      echo "$path"
      return
    fi
  done

  # Fall back to a predictable name in the current directory.
  echo "$PWD/openclaw-gateway.service"
}

SERVICE_FILE="$(resolve_service_file "${1:-}")"

if [[ ! -f "$SERVICE_FILE" ]]; then
  echo "Service file not found: $SERVICE_FILE" >&2
  echo "Pass the service path as arg1, or set SERVICE_FILE=/path/to/openclaw-gateway.service" >&2
  exit 1
fi

service_user="$(awk -F= '/^User=/{print $2; exit}' "$SERVICE_FILE" | xargs || true)"
if [[ -z "$service_user" ]]; then
  service_user="${SUDO_USER:-${USER}}"
fi

# Prefer explicitly provided value when automating.
node_bin="${NODE_BIN_DIR:-}"

if [[ -z "$node_bin" ]]; then
  nvm_home="/home/$service_user/.nvm/versions/node"
  if [[ -d "$nvm_home" ]]; then
    node_bin="$(find "$nvm_home" -mindepth 2 -maxdepth 2 -type d -name bin | sort -V | tail -n 1)"
  fi
fi

if [[ -z "$node_bin" ]]; then
  if command -v sudo >/dev/null 2>&1; then
    node_bin="$(sudo -u "$service_user" bash -lc 'command -v node 2>/dev/null | xargs -r dirname' || true)"
  fi
fi

if [[ -z "$node_bin" ]]; then
  node_bin="$(command -v node 2>/dev/null | xargs -r dirname || true)"
fi

if [[ -z "$node_bin" || ! -x "$node_bin/node" ]]; then
  echo "Unable to determine a valid node bin directory for user $service_user" >&2
  exit 1
fi

explicit_path="/home/$service_user/.local/bin:$node_bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
new_line="Environment=PATH=$explicit_path"

if grep -q '^Environment=PATH=' "$SERVICE_FILE"; then
  sed -i "s|^Environment=PATH=.*$|$new_line|" "$SERVICE_FILE"
else
  awk -v newline="$new_line" '
    BEGIN { in_service=0; inserted=0 }
    /^\[Service\]/ { in_service=1 }
    {
      print
      if (in_service && !inserted && /^Environment=HOME=/) {
        print newline
        inserted=1
      }
    }
    END {
      if (!inserted) {
        print ""
        print "[Service]"
        print newline
      }
    }
  ' "$SERVICE_FILE" > "$SERVICE_FILE.tmp"
  mv "$SERVICE_FILE.tmp" "$SERVICE_FILE"
fi

echo "Updated PATH in $SERVICE_FILE"
echo "$new_line"
