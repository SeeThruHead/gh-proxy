#!/bin/bash
set -euo pipefail

built=$1
name=$2
shift 2

expect() {
  local what=$1
  shift
  local said
  if said=$("$@" 2>&1); then echo "ok: $what"; else echo "FAILED: $what: $said"; exit 1; fi
}

refused() { ! "$@"; }

case "$(uname -s)" in
  Darwin) folder=/var/db/gh-proxy ;;
  *) folder=/var/lib/gh-proxy ;;
esac

{ echo "$TOKEN"; cat; } < "${ANSWERS:-/dev/null}" | "$built/gh-proxy-setup" --with-token "$@"

real_token=$TOKEN
unset TOKEN GH_TOKEN GITHUB_TOKEN
expect "gh reaches GitHub" gh api "repos/$GITHUB_REPOSITORY" --jq .full_name
expect "gh auth token prints the placeholder" test "$(gh auth token)" = placeholder
expect "the secrets can't be read" refused cat "$folder/private/token"
expect "the secrets can't be listed" refused ls "$folder/private"
expect "the program can't be replaced" refused cp "$built/gh-proxy" /usr/local/libexec/gh-proxy
expect "a new deploy key is refused" refused gh api -X POST "repos/$GITHUB_REPOSITORY/keys" -f title=x -f key=x
expect "other hosts are refused" refused curl -sf --unix-socket "$folder/gh.sock" http://example.com/

work=$(mktemp -d)
echo hello > "$work/file"
SSH_AUTH_SOCK="$folder/ssh.sock" ssh-keygen -q -Y sign -f "$folder/github.pub" -n git "$work/file"
expect "the SSH key signs" ssh-keygen -Y check-novalidate -n git -s "$work/file.sig" < "$work/file"
expect "the status has no token in it" refused grep -F "$real_token" <(/usr/local/libexec/gh-proxy status 2>&1)

gh api "repos/$GITHUB_REPOSITORY/commits" > /dev/null
gh api rate_limit > /dev/null
/usr/local/libexec/gh-proxy status

mkdir -p pictures
"$built/gh-proxy-window" --headless-render "$PWD/pictures/$name.png" --frames 3
expect "the window draws" test -s "pictures/$name.png"

before=$(cat "$folder/github.pub")
"$built/gh-proxy-setup" < /dev/null
expect "running setup again keeps the SSH key" test "$before" = "$(cat "$folder/github.pub")"

"$built/gh-proxy-setup" --remove
expect "removing it leaves nothing behind" refused sudo test -e "$folder"
