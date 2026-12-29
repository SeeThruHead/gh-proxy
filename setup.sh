#!/bin/bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
blood="$HOME/.blood/toolchains/0.0.26/blood"
folder=/var/db/gh-proxy
program=/usr/local/libexec/gh-proxy
label=com.seethruhead.gh-proxy
plist="/Library/LaunchDaemons/$label.plist"
service_user=_ghproxy
gh_config="${GH_CONFIG_DIR:-$HOME/.config/gh}"

built=$(mktemp -d)
trap 'rm -rf "$built"' EXIT
(cd "$here" && "$blood" build ghproxy.main -o "$built/gh-proxy")
codesign -f -s - -o runtime -i "$label" "$built/gh-proxy"

echo "Your Mac password is needed once, to give the proxy its own user."
sudo -v

if ! dscl . -read "/Users/$service_user" > /dev/null 2>&1; then
  id=350
  while dscl . -list /Users UniqueID | awk '{print $2}' | grep -x "$id" > /dev/null; do id=$((id + 1)); done
  sudo dscl . -create "/Users/$service_user"
  sudo dscl . -create "/Users/$service_user" UniqueID "$id"
  sudo dscl . -create "/Users/$service_user" PrimaryGroupID 20
  sudo dscl . -create "/Users/$service_user" UserShell /usr/bin/false
  sudo dscl . -create "/Users/$service_user" NFSHomeDirectory "$folder"
  sudo dscl . -create "/Users/$service_user" RealName "GitHub Proxy"
  sudo dscl . -create "/Users/$service_user" IsHidden 1
fi

sudo mkdir -p /usr/local/libexec "$folder"
sudo chown root:wheel /usr/local/libexec
sudo chown "$service_user:staff" "$folder"
sudo chmod 755 "$folder"
sudo launchctl bootout "system/$label" 2> /dev/null || true
sudo install -o root -g wheel -m 755 "$built/gh-proxy" "$program"

(cd / && sudo -u "$service_user" "$program" make-ssh-key)
(sleep 3 && open https://github.com/login/device) &
(cd / && sudo -u "$service_user" "$program" login)

sudo tee "$plist" > /dev/null << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>UserName</key><string>$service_user</string>
  <key>GroupName</key><string>staff</string>
  <key>ProgramArguments</key><array><string>$program</string><string>serve</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
</dict></plist>
PLIST
sudo chown root:wheel "$plist"
sudo chmod 644 "$plist"
sudo launchctl bootstrap system "$plist"
sleep 2

trial="$built/gh"
mkdir "$trial"
printf 'version: "1"\nhttp_unix_socket: %s\n' "$folder/gh.sock" > "$trial/config.yml"
user=$(GH_CONFIG_DIR="$trial" GH_TOKEN=placeholder gh api user --jq .login)
echo "The proxy works, signed in as $user. Switching gh over."

gh auth logout --hostname github.com --user "$user" || true
gh config set http_unix_socket "$folder/gh.sock"
printf 'github.com:\n    git_protocol: ssh\n    user: %s\n    oauth_token: placeholder\n' "$user" > "$gh_config/hosts.yml"

echo
echo "gh is done. For SSH, add this key at https://github.com/settings/ssh/new, once as"
echo "an authentication key and once as a signing key, then run ./use-ssh.sh:"
echo
cat "$folder/github.pub"
