# gh-device-login 🔑

Log the [GitHub CLI](https://cli.github.com) in on headless machines via the OAuth **device flow** — with nothing but bash and curl.

`gh auth login --web` assumes an interactive terminal and a browser on the same host. This script does the same RFC 8628 handshake with two `curl` calls, so you get a short code on the headless machine, authorize it from **any** device that has a browser (phone is fine), and the token lands straight in the `gh` keyring of the machine that ran the script.

Built and verified on a real headless Windows/WSL setup where `gh auth login --web` was not an option.

## Use cases

- SSH one-liners on remote servers
- VMs, containers, chroots without a browser
- CI bootstrap steps that need repo access before cloning
- AI agent sandboxes where an interactive prompt is impossible

## Usage

```bash
./gh-device-login.sh
# Open this URL on any device with a browser:
#   https://github.com/login/device
# Enter this code:
#   3A68-2092
```

Options via environment variables:

| Variable | Default | Purpose |
|---|---|---|
| `GH_SCOPES` | `repo read:org gist workflow` | OAuth scopes to request — ask for fewer, stay safer |
| `GH_HOST` | `github.com` | GitHub Enterprise Server hostname |
| `GH_CLIENT_ID` | gh CLI's public client id | only if you registered your own OAuth app |
| `GH` | `gh` | path to the gh binary |

Examples:

```bash
GH_SCOPES="repo" ./gh-device-login.sh        # minimal scope set
GH_HOST=ghe.corp.internal ./gh-device-login.sh
```

After authorization it runs `gh auth setup-git`, so `git push`/`git pull` over HTTPS works immediately.

## Security notes

- The token is piped directly into `gh auth login --with-token`; it is never echoed, logged, or written to a file.
- The script polls at the server-provided interval and honors `slow_down` / `expired_token`.
- Device flow is phishing-resistant by design: the code is entered on github.com, not the other way around. GitHub shows the requesting app and scopes before you approve.
- Verify the URL is `https://github.com/login/device` (or your GHES host) — never enter a code on a page you were sent to by someone else.

## Requirements

- bash + curl
- [gh CLI](https://cli.github.com) installed on the target machine

## License

MIT — see [LICENSE](LICENSE).
