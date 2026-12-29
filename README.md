# gh-proxy

Lets programs on a Mac use your GitHub login without being able to read it. Written in [Blood](https://blood-lang.org).

It runs as its own macOS user and holds a GitHub token and an SSH key.

- `gh` sends its traffic to the proxy over a local socket, using a placeholder token. The proxy puts the real one in and passes the request on to GitHub over HTTPS.
- `git` uses it as the SSH agent for pushes and for signing commits. The private key never leaves the proxy.

## What it protects against

Anything running as you can use the token and key, but can't copy them. That includes `gh auth token`, which prints the placeholder.

It doesn't limit what those programs do on GitHub while they run on this Mac. It only refuses requests that would create another credential, such as a deploy key or a runner token, and it sends the token to GitHub's API hosts and nowhere else.

Someone with your administrator password can still read everything.

## Set up

Needs an Apple silicon Mac, `gh`, and Blood 0.0.26 in `~/.blood/toolchains/0.0.26`.

```bash
./setup.sh
```

This creates the user, installs the program, signs in to GitHub and switches `gh` over. It prints an SSH key: add it to GitHub as an authentication key and as a signing key. Then name some private repositories to check it against:

```bash
./use-ssh.sh owner/repo another-owner/repo
```

It changes your SSH and git settings only if the new key can read all of them.

## Look at it

```bash
/usr/local/libexec/gh-proxy status
```

prints the most recent requests. `window/` has a small window that shows the same list.

## Tests

```bash
~/.blood/toolchains/0.0.26/blood test
```
