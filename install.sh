#!/bin/bash

# One-step installer for a self-hosted Grist instance.
#
# Installs Docker and Docker Compose, downloads a sample Grist compose.yaml
# containing a basic Traefik + Redis setup, and deploys it to the web with
# automatic Let's Encrypt TLS certificate issuance and renewal.
#
# Usage:
#   sudo /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/gristlabs/self-hosting-grist-webinar-2026/main/install.sh)"

set -euo pipefail

REPO_URL=https://github.com/gristlabs/self-hosting-grist-webinar-2026.git
REPO_DIR=grist
INSTALL_CMD='sudo /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/gristlabs/self-hosting-grist-webinar-2026/main/install.sh)"'

# Silence some apt/dpkg warnings with these envvars
export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C
export LANG=en_US.UTF-8
export LC_CTYPE=en_US.UTF-8

checkout=""
if [ -f "$0" ] && [ -f "$(dirname "$0")/compose.yaml" ]; then
  checkout=$(cd "$(dirname "$0")" && pwd)
fi

if [ "$(id -u)" -ne 0 ]; then
  [ -n "$checkout" ] && exec sudo -- "$0" "$@"
  echo "This installer must be run as root. Please run:" >&2
  echo >&2
  echo "    $INSTALL_CMD" >&2
  exit 1
fi

if ! : < /dev/tty 2>/dev/null; then
  echo "This installer must be run from a terminal." >&2
  exit 1
fi

OWNER="${SUDO_USER:-root}"

if [ -n "$checkout" ]; then
  repo_path="$checkout"
else
  repo_path="$PWD/$REPO_DIR"
fi

if [ -z "$checkout" ] && [ -d "$repo_path" ] && [ ! -f "$repo_path/compose.yaml" ]; then
  echo "$repo_path already exists and isn't a Docker Compose setup:" >&2
  exit 1
fi

domain=""

LOG=$(mktemp)

exec 3>&1 4>&2

say() { printf '==> %s\n' "$*" >&3; }
warn() { printf '%s\n' "$*" >&4; }

on_exit() {
  local status=$?

  case $status in
    0|130|143) rm -f "$LOG"; return ;;
  esac

  warn ""
  if [ -s "$LOG" ]; then
    warn "Something went wrong. The last few lines of output were:"
    warn ""
    tail -20 "$LOG" >&4
    warn ""
    warn "The full output is in $LOG"
  else
    warn "Something went wrong."
    rm -f "$LOG"
  fi
  warn ""
}
trap on_exit EXIT

trap 'exit 130' INT

have_docker() {
  command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1
}

run_as_owner() {
  if [ "$OWNER" != "root" ]; then
    sudo -u "$OWNER" "$@"
  else
    "$@"
  fi
}

confirm() {
  local c
  say "This script will:"
  have_docker || echo "  - Install Docker and the Docker Compose plugin"
  if [ -n "$checkout" ] || [ -d "$repo_path" ]; then
    echo "  - Use the Grist Docker Compose setup in:"
  else
    echo "  - Download a sample Grist Docker Compose setup to:"
  fi
  echo
  echo "      $repo_path"
  echo
  echo "  - Start Grist and make it available at https://$domain"
  echo
  echo "Press RETURN/ENTER to continue or any other key to abort:"
  IFS='' read -r -n 1 -s c < /dev/tty || exit 130
  echo
  [ -z "$c" ] || { echo "Aborted."; exit 130; }
}

looks_like_domain() {
  grep -qE '^([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,}$' <<<"$1"
}

prompt_domain() {
  local current="" answer prompt
  if [ -f "$repo_path/.env" ]; then
    current=$(sed -n 's/^GRIST_DOMAIN=//p' "$repo_path/.env" | head -1)
  fi

  prompt="Server domain name (e.g. grist.example.com): "
  [ -n "$current" ] && prompt="Server domain name (e.g. grist.example.com) [$current]: "

  while :; do
    read -r -p "$prompt" answer < /dev/tty || exit 130
    domain=${answer:-$current}
    looks_like_domain "$domain" && break
    echo "Invalid domain name."
  done
  echo
}

install_docker() {
  have_docker && return 0
  say "Installing Docker..."

  {
    # Add Docker's official GPG key:
    apt update
    apt install -y ca-certificates curl
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc

    # Add the repository to Apt sources:
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
      $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
      tee /etc/apt/sources.list.d/docker.list > /dev/null
    apt update
    apt upgrade -y
    apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    if [ "$OWNER" != "root" ]; then
      usermod -a -G docker "$OWNER"
    fi
  } >>"$LOG" 2>&1
}

get_env_var() {
  [ -f .env ] || return 0
  sed -n "s/^$1=//p" .env | head -1
}

set_env_var() {
  local key=$1 value=$2 tmp
  touch .env
  tmp=$(mktemp)
  if grep -qE "^${key}=" .env; then
    awk -v k="$key" -v v="$value" '
      BEGIN { FS = "=" }
      $1 == k && !done { print k "=" v; done = 1; next }
      { print }
    ' .env > "$tmp"
  else
    cat .env > "$tmp"
    printf '%s=%s\n' "$key" "$value" >> "$tmp"
  fi
  cat "$tmp" > .env
  rm -f "$tmp"
}

gen_secret() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 32
  else
    head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n'
  fi
}

write_env() {
  [ -f .env ] || cp env-example .env
  set_env_var GRIST_DOMAIN "$domain"
  [ -n "$(get_env_var GRIST_SESSION_SECRET)" ] || set_env_var GRIST_SESSION_SECRET "$(gen_secret)"
  [ -n "$(get_env_var PERSIST_DIR)" ] || set_env_var PERSIST_DIR "./persist"
  [ "$OWNER" != "root" ] && chown "$OWNER" .env
  chmod 600 .env
}

download_grist() {
  say "Downloading Grist..."

  if [ -z "$checkout" ]; then
    {
      command -v git >/dev/null 2>&1 || { apt update && apt install -y git; }
      [ -d "$repo_path" ] || run_as_owner git clone --depth 1 "$REPO_URL" "$repo_path"
    } >>"$LOG" 2>&1
  fi

  cd "$repo_path"
  write_env
  docker compose pull >>"$LOG" 2>&1
}

start_grist() {
  say "Starting Grist..."
  docker compose up -d --wait --wait-timeout 120 >>"$LOG" 2>&1
}

print_boot_key() {
  local boot_key=""
  boot_key=$(docker compose logs grist 2>>"$LOG" | tr -d '\342\224\202' |
             sed -n 's/.*BOOT KEY: *\([^[:space:]]\{1,\}\).*/\1/p' | tail -1)

  echo
  if [ -n "$boot_key" ]; then
    echo "Grist is running. Open https://$domain and enter your boot key to continue setup:"
    echo
    echo "    $boot_key"
  else
    echo "Grist is running. Open https://$domain to continue setup."
  fi
  echo
}

print_next_steps() {
  echo "You can manage your Grist server from the installation directory:"
  echo
  echo "    cd $repo_path"
  echo
  echo "    docker compose logs grist                    # View logs"
  echo "    docker compose restart                       # Restart Grist"
  echo "    docker compose down                          # Stop Grist"
  echo "    docker compose up -d                         # Start Grist after stopping"
  echo "    docker compose pull && docker compose up -d  # Upgrade Grist"
  echo
  echo "NOTE: If Docker was installed by this script, log out and back in to use the commands above without sudo."
  echo
}

prompt_domain
confirm
install_docker
download_grist
start_grist
print_boot_key
print_next_steps
