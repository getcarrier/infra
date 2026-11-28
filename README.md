# carrierbbs.com

The deployment for [carrierbbs.com](https://carrierbbs.com): one Fly.io machine that serves the
website and the art editor, and runs the demo board.

| Address | Goes to |
|---|---|
| `https://carrierbbs.com` | nginx: the static site built from [getcarrier/website](https://github.com/getcarrier/website) with the docs from [getcarrier/docs](https://github.com/getcarrier/docs) |
| `https://editor.carrierbbs.com` | nginx: the art editor, built from [getcarrier/editor](https://github.com/getcarrier/editor) |
| `wss://carrierbbs.com/ws` | nginx → the board's web listener (the browser demo) |
| `https://carrierbbs.com/files/` | nginx → the board's web listener (file area download and upload links) |
| `telnet carrierbbs.com` (23, or 2323) | the board, through Fly's TCP proxy with a PROXY header |
| `ssh new@carrierbbs.com` (22, or 2222) | the board, the same way |

The board is made with `composer create-project carrier/app` from Packagist, with the `games`
kit added. Its database, SSH host keys and logs live on the `carrier_data` volume at `/data`.

## Files

| File | What |
|---|---|
| `Dockerfile` | builds the website and the editor, creates the board, and puts them in one image with nginx |
| `docker/website.env`, `docker/board.env` | the site's and the board's settings |
| `docker/nginx.conf` | the site, `/ws`, `/files/`, the editor host, `www` → apex |
| `docker/entrypoint.sh` | migrates, creates the sysop, then runs nginx and the board |
| `fly.toml` | the machine, the volume, HTTPS, and telnet/SSH with `proxy_proto` |
| `bin/deploy` | `flyctl deploy` with each source's current commit as a build argument |
| `.github/workflows/deploy.yml` | runs `bin/deploy` on push, nightly, by hand, or on a `deploy` dispatch |

## Secrets

| Where | Name | What |
|---|---|---|
| Fly | `SYSOP_PASSWORD` | the board's sysop password; the account is created on first boot |
| Fly | `SYSOP_HANDLE` | optional, default `Sysop` |
| GitHub | `FLY_API_TOKEN` | a deploy token for the `carrierbbs` app |
| GitHub, on getcarrier/carrier, website and editor | `DEPLOY_TOKEN` | a fine-grained token with Contents read and write on this repository only, for the `deploy` dispatch; expires 2027-11-29 |

## Deploy

```bash
bin/deploy
```

`bin/deploy` looks up the current commit of getcarrier/website, docs and editor and the newest
Carrier tags, and passes them to `flyctl deploy` as build arguments, so a change in any of them
rebuilds that part of the image. The GitHub workflow runs it on every push here, nightly, by
hand, and on a `deploy` repository dispatch.

These send the dispatch:

| Source | When |
|---|---|
| getcarrier/website | every push to `main` |
| getcarrier/editor | every push to `main` |
| getcarrier/carrier | a `v*` tag, once Packagist lists it; a push to `main` that changes `docs/` |

Every deploy rebuilds the site and the editor from the latest website, docs and editor and installs the newest
`carrier/app` that matches `CARRIER_VERSION` in the Dockerfile. A deploy restarts the machine,
which disconnects callers.

## Build and run locally

```bash
docker build -t carrierbbs .
```

```bash
docker run --rm -p 8080:8080 -p 2323:2323 -p 2222:2222 -v carrier-data:/data -e SYSOP_PASSWORD=change-me carrierbbs
```

Telnet and SSH expect a PROXY header, as Fly sends one. To call in locally, send it first:
`printf 'PROXY TCP4 127.0.0.1 127.0.0.1 1 2323\r\n' | cat - /dev/tty | nc localhost 2323`.
