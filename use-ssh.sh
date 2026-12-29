#!/bin/bash
set -euo pipefail

if [ $# -eq 0 ]; then
  echo "Name at least one private repository to check the key against: ./use-ssh.sh owner/repo"
  exit 2
fi

folder=/var/db/gh-proxy
mine="$HOME/.config/gh-proxy"
mkdir -p "$mine"

cat > "$mine/ssh_config" << CONFIG
Host github.com
  IdentityAgent "$folder/ssh.sock"
  IdentityFile "$folder/github.pub"
  IdentitiesOnly yes
CONFIG

printf '#!/bin/sh\nSSH_AUTH_SOCK="%s" exec /usr/bin/ssh-keygen "$@"\n' "$folder/ssh.sock" > "$mine/ssh-sign"
chmod +x "$mine/ssh-sign"

greeting=$(ssh -F "$mine/ssh_config" -o BatchMode=yes -T git@github.com 2>&1 || true)
if [[ "$greeting" != *"successfully authenticated"* ]]; then
  echo "GitHub doesn't accept the new key yet, so nothing was changed: $greeting"
  exit 1
fi

for repo in "$@"; do
  if ! GIT_SSH_COMMAND="ssh -F $mine/ssh_config -o BatchMode=yes" git ls-remote "git@github.com:$repo.git" HEAD > /dev/null 2>&1; then
    echo "The key works, but not for $repo yet. On GitHub's SSH keys page, press Configure SSO next to it. Nothing was changed."
    exit 1
  fi
done

config="$HOME/.ssh/config"
include="Include \"$mine/ssh_config\""
if ! grep -F -x "$include" "$config" > /dev/null 2>&1; then
  touch "$config"
  next=$(mktemp)
  { echo "$include"; echo; cat "$config"; } > "$next"
  cp "$config" "$config.before-gh-proxy"
  cat "$next" > "$config"
  rm "$next"
fi

printf '%s %s\n' "$(git config --global user.email)" "$(cut -d' ' -f1,2 "$folder/github.pub")" >> "$(git config --global gpg.ssh.allowedsignersfile)"
git config --global user.signingkey "$folder/github.pub"
git config --global gpg.ssh.program "$mine/ssh-sign"
git config --global url."git@github.com:".insteadOf "https://github.com/"
echo "Done. Pushes and commit signing now go through the proxy."
