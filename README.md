# gh-proxy

Lets programs on your computer use your GitHub login without being able to read it. Runs on macOS and Linux.

![The window, listing recent requests](docs/window.png)

It runs as its own user and holds a GitHub token and an SSH key.

- `gh` sends its traffic to the proxy over a local socket, using a placeholder token. The proxy puts the real one in and passes the request on to GitHub over HTTPS.
- `git` uses it as the SSH agent for pushes and for signing commits. The private key never leaves the proxy.

It never asks for a password or a touch once it is set up, so it works over SSH and with the lid closed.

## What it protects against

Anything running as you can use the token and key, but can't copy them. `gh auth token` prints `placeholder`.

It doesn't limit what those programs do on GitHub while they run on this computer. It only refuses requests that would create another credential, such as a deploy key or a runner token, and it sends the token to GitHub's API hosts and nowhere else.

Anyone who can become root can still read everything. If `sudo` doesn't ask for a password on your computer, neither will a program that wants your token.

## Install

```bash
brew install seethruhead/tap/gh-proxy
```

It needs an Apple silicon Mac, or x64 Linux with systemd. On Linux the window also needs a Vulkan driver.

There are two ways to keep the secrets.

### On this computer

```bash
gh-proxy-setup
```

This creates the user, starts the service, signs in to GitHub and switches `gh` over. The token and key are files that only the proxy's user can read.

### In OpenBao

If you run [OpenBao](https://openbao.org) at home, the proxy can keep them there. It reads them when it starts and holds them in memory, so the only secret on the computer is its OpenBao login.

![The window when the secrets are in OpenBao](docs/window-openbao.png)

Give the proxy its own login, which can reach its own path and nothing else. [`docs/openbao-policy.hcl`](docs/openbao-policy.hcl) is the policy, for a KV version 2 store at `secret/`:

```bash
bao policy write gh-proxy docs/openbao-policy.hcl
bao auth enable approle
bao write auth/approle/role/gh-proxy token_policies=gh-proxy token_ttl=5m
bao read auth/approle/role/gh-proxy/role-id
bao write -f auth/approle/role/gh-proxy/secret-id
```

Then set it up with OpenBao's address and the path. It asks for the role ID and secret ID:

```bash
gh-proxy-setup --openbao https://bao.example.lan:8200 secret/gh-proxy --certificate ca.pem
```

Leave out `--certificate` if the computer already trusts OpenBao's certificate.

- **Several computers:** the first one signs in and saves the token and key. The others find them there and don't ask again. Give each computer its own secret ID, so you can cut one off.
- **If OpenBao is down:** a running proxy keeps working. One that is starting retries until OpenBao answers.
- **If you change the token or key in OpenBao:** restart the proxy to pick it up.

## Use it for SSH

Setup prints an SSH key. Add it at <https://github.com/settings/ssh/new> twice, once as an authentication key and once as a signing key. Then name a private repository to check it against:

```bash
gh-proxy-use-ssh owner/repo
```

It changes your SSH and git settings only if the new key can read that repository.

## Other programs

A program that runs `gh` needs no change. One that reads `gh auth token` and calls GitHub itself gets the placeholder, so it has to send its requests to the socket too:

```bash
socket=$(gh config get http_unix_socket)
curl --unix-socket "$socket" http://api.github.com/user
```

If that setting is empty there is no proxy, and the program can carry on as before.

## Look at it

`gh-proxy-window` opens the window. `gh-proxy status` prints the same list as JSON.

## Upgrade or remove

```bash
brew upgrade gh-proxy && gh-proxy-setup
gh-proxy-setup --remove
```

Setup keeps your sign-in and key when you run it again. Removing deletes the service and the secrets on this computer, but not those in OpenBao.

## Build it

It is written in [Blood](https://blood-lang.org) 0.0.26. The workflow in [`.github/workflows/ci.yml`](.github/workflows/ci.yml) shows what Linux needs.

```bash
blood test
blood build ghproxy.main -o gh-proxy
(cd window && blood build window.main -o ../gh-proxy-window)
./gh-proxy-setup
```
