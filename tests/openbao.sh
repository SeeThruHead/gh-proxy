#!/bin/bash
set -euo pipefail

built=$1
certificates=$(mktemp -d)
chmod 777 "$certificates"

docker run -d --name openbao --cap-add IPC_LOCK -p 127.0.0.1:8200:8200 -v "$certificates:/certificates" \
  openbao/openbao:2.7.4 server -dev -dev-tls -dev-tls-cert-dir=/certificates -dev-root-token-id=root -dev-listen-address=0.0.0.0:8200 > /dev/null

bao() {
  docker exec -i -e BAO_ADDR=https://127.0.0.1:8200 -e BAO_TOKEN=root -e BAO_SKIP_VERIFY=true openbao bao "$@"
}

for _ in $(seq 1 30); do
  if bao status > /dev/null 2>&1; then break; fi
  sleep 1
done

bao policy write gh-proxy - < docs/openbao-policy.hcl
bao auth enable approle
bao write auth/approle/role/gh-proxy token_policies=gh-proxy token_ttl=5m

answers=$(mktemp)
{
  bao read -field=role_id auth/approle/role/gh-proxy/role-id
  echo
  bao write -f -field=secret_id auth/approle/role/gh-proxy/secret-id
  echo
} > "$answers"
sudo cat "$certificates"/*ca*.pem | tee certificate.pem > /dev/null

ANSWERS="$answers" tests/installed.sh "$built" linux-openbao \
  --openbao https://127.0.0.1:8200 secret/gh-proxy --certificate certificate.pem

fields=$(bao kv get -format=json secret/gh-proxy)
grep '"token"' <<< "$fields" > /dev/null
grep '"ssh-key"' <<< "$fields" > /dev/null
echo "ok: OpenBao holds the token and the SSH key"
