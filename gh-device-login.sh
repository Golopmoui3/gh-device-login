#!/usr/bin/env bash
# gh-device-login — log the GitHub CLI in on headless machines via the OAuth device flow.
#
# `gh auth login --web` wants an interactive terminal and a browser on the same host.
# This script performs the same device-flow handshake with curl, so it works over SSH
# one-liners, in VMs, containers, CI bootstrap steps, and agent sandboxes: you get a
# short code, authorize it from ANY device that has a browser, and the token lands in
# the gh keyring on the machine that ran this script.
#
# Usage:
#   ./gh-device-login.sh                          # repo, read:org, gist, workflow scopes
#   GH_SCOPES="repo" ./gh-device-login.sh         # fewer scopes, fewer problems
#   HOST=ghe.example.com ./gh-device-login.sh     # GitHub Enterprise Server
set -euo pipefail

GH="${GH:-gh}"
HOST="${HOST:-${GH_HOST:-github.com}}"
# gh CLI's own public OAuth client id (github.com/cli/cli/blob/trunk/internal/authflow)
CLIENT_ID="${GH_CLIENT_ID:-178c6fc778ccc68e1d6a}"
SCOPES="${GH_SCOPES:-repo read:org gist workflow}"

command -v curl >/dev/null || { echo "curl is required" >&2; exit 1; }
command -v "$GH" >/dev/null || { echo "gh CLI is required: https://cli.github.com" >&2; exit 1; }

resp=$(curl -fsS -X POST "https://${HOST}/login/device/code" \
  -H "Accept: application/json" \
  --data-urlencode "client_id=${CLIENT_ID}" \
  --data-urlencode "scope=${SCOPES}")

user_code=$(sed -n 's/.*"user_code":"\([^"]*\)".*/\1/p' <<< "$resp")
device_code=$(sed -n 's/.*"device_code":"\([^"]*\)".*/\1/p' <<< "$resp")
verification_uri=$(sed -n 's/.*"verification_uri":"\([^"]*\)".*/\1/p' <<< "$resp")
interval=$(sed -n 's/.*"interval":\([0-9]*\).*/\1/p' <<< "$resp")
: "${interval:=5}"

if [[ -z "$user_code" || -z "$device_code" ]]; then
  echo "Could not start the device flow:" >&2
  echo "$resp" >&2
  exit 1
fi

echo "Open this URL on any device with a browser:"
echo "  ${verification_uri}"
echo "Enter this code:"
echo "  ${user_code}"
echo "Waiting for authorization (ctrl+c to abort)..."

while true; do
  sleep "$interval"
  tok=$(curl -sS -X POST "https://${HOST}/login/oauth/access_token" \
    -H "Accept: application/json" \
    --data-urlencode "client_id=${CLIENT_ID}" \
    --data-urlencode "device_code=${device_code}" \
    --data-urlencode "grant_type=urn:ietf:params:oauth:grant-type:device_code") || continue

  if grep -q '"access_token"' <<< "$tok"; then
    token=$(sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p' <<< "$tok")
    break
  fi

  err=$(sed -n 's/.*"error":"\([^"]*\)".*/\1/p' <<< "$tok")
  case "$err" in
    authorization_pending) : ;;
    slow_down) interval=$((interval + 5)) ;;
    expired_token) echo "The device code expired. Run the script again." >&2; exit 1 ;;
    *) echo "Authorization error: ${err:-unknown}" >&2; echo "$tok" >&2; exit 1 ;;
  esac
done

# The token is piped straight into the gh keyring; it is never echoed or written to disk.
printf '%s' "$token" | "$GH" auth login --with-token --hostname "$HOST"
"$GH" auth setup-git
"$GH" auth status
