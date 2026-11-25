# Kopia — tester-env deployment

Baseline: `v0.23.1` @ `72ec08fd8edb86c67ed27099bf1b955e1f308ffa`.

## Quick Start

```bash
./tester-env deploy    # Build image from source, start container, seed on first start
./tester-env verify    # Assert UI HTML, 4 snapshots / 3 sources, keepLatest=10, repository
./tester-env reset     # Remove container + config/repo/cache volumes (clean slate)
./tester-env stop      # Stop/remove container, keep volumes
./tester-env status
./tester-env logs
```

Host URL: `http://localhost:51515/` (override with `--port <port>` or `PORT`).
Browser (container) URL: `http://host.docker.internal:51515/`, or
`$TESTER_ENV_BROWSER_ORIGIN` when `scripts/rl-env` provides it.

## Source Build

The upstream `tools/docker/Dockerfile` only COPYs a prebuilt `bin-<arch>/kopia`
binary. `Dockerfile.tester-env` is the source path:

1. `golang:1.25.11-bookworm` deps stage: `go mod download` with a BuildKit
   cache mount on `/go/pkg/mod`.
2. Build stage: `CGO_ENABLED=0 go build -trimpath -buildvcs=false` with fixed
   `-ldflags` (`repo.BuildVersion`, `repo.BuildInfo`) and a `go-build` cache
   mount. The React UI needs no node build: the binary embeds the pinned
   `github.com/kopia/htmluibuild` module (`internal/server/htmlui_embed.go`).
3. `alpine:3.22` runtime with ca-certificates, tzdata, tini.

Measured (this host, warm Docker base images):
- cold build (empty module/build caches): **93.5 s**
- Go source edit + rebuild: **9.0 s**
- no-op rebuild: ~4 s

## Determinism

Seeded by `tester-env-seed.sh` through the image entrypoint, before
`kopia server start`:

| Setting | Value |
|---|---|
| Repository | filesystem at `/repo`, format v3 |
| Repository password | `kopia-tester-pass` (`KOPIA_PASSWORD`, CLI only) |
| Source identity | `tester@kopia-tester` (`--override-username/--override-hostname`) |
| Snapshots | 4 CLI snapshots over 3 sources |
| Snapshot times | pinned via `--start-time/--end-time` (Feb–Mar 2026) |
| Policy | global `keep-latest=10`, `keep-daily=7` |
| Maintenance | quick + full disabled |
| Server auth | none |

Snapshot sources are baked read-only fixtures in the image:
`/fixtures/documents` (2 snapshots), `/fixtures/projects`, `/fixtures/media`.

The machine-readable seed manifest is `tester-env-seed.json` in this directory
(copy it to `apps/kopia/tester-env-seed.json` after forking). Seed/reset/verify
commands, credentials, stable counts and the browser-observed values are
recorded there and below.

### Auth choice

The React UI has no login page. `--server-username/--server-password` would only
produce a native browser Basic-auth dialog — OS-level input, not a DOM oracle —
so this environment runs unauthenticated:

```
kopia server start --address=0.0.0.0:51515 --ui --insecure --without-password \
  --allow-extremely-dangerous-unauthenticated-server-on-the-network
```

To swap in Basic auth, replace `--without-password` and the dangerous-bind flag
with `--server-username=... --server-password=...` in `tester-env-entrypoint.sh`
and add the credentials to `tester-env status`.

## State and Reset

| Volume | Mount | Contents |
|---|---|---|
| `kopia-config<run-id>` | `/config` | `repository.config`, `ui-preferences.json`, logs |
| `kopia-repo<run-id>` | `/repo` | filesystem repository blobs |
| `kopia-cache<run-id>` | `/cache` | content cache |

`reset` removes the container and all three volumes; the next `deploy` re-seeds
from scratch. The image is kept (content-addressed tags may be shared; use
`scripts/rl-env gc --prune-images`).

## Seeded UI State (browser-checker, 2026-11-25)

- Repository page: connected to a filesystem repository at `/repo`.
- Snapshots: 3 sources / 4 snapshots — `documents` 2026-02-03 and 2026-03-03,
  `media` 2026-02-17, `projects` 2026-02-10 (UTC).
- Policies: global keep-latest 10, keep-daily 7.
- State change: New Snapshot of `/fixtures/projects` + Snapshot Now added a
  2026-11-25 snapshot row and a finished Task.
- `./tester-env reset && ./tester-env deploy` then `./tester-env verify` restored
  exactly the 4 seeded snapshots with the same pinned dates.

## Caveats

- Repository ID, encryption keys and snapshot IDs are runtime-generated. Assert
  counts, source labels, paths, sizes and policy values.
- The server caches repository state (refresh interval 4h); reseeding requires
  `reset` + `deploy` rather than a live reload.
- Scheduled snapshots and maintenance stay disabled so no background task
  mutates state mid-episode.
- UI API calls require the session cookie and `X-Kopia-Csrf-Token` header that
  the served `index.html` injects; plain curl API probes need both.
- Local-repository mode is a single-user admin console; per-user ACLs need
  repository-server mode plus a kopia client, so they are not browser-testable.
- The React source lives in `github.com/kopia/htmlui`; this tree embeds a pinned
  build, so client-side-only mutants are out of scope here.

## Fork Integration (2026-11-25)

Canonical fork: <https://github.com/sma-rl-dev/kopia> (created with
`gh repo fork https://github.com/kopia/kopia --org sma-rl-dev --remote=false`;
`gh repo view` reports `isFork=true` with parent `kopia/kopia`, no
personal-namespace fork).

Branch `tester-env-baseline` = upstream `v0.23.1` commit
`72ec08fd8edb86c67ed27099bf1b955e1f308ffa` plus the tooling commit (this file,
`Dockerfile.tester-env`, `tester-env`, `tester-env-entrypoint.sh`,
`tester-env-seed.sh`, `tester-env-seed.json`, `.tester-env-fixtures/`); no
upstream source or build file is modified. The corpus submodule
`apps/kopia` pins this branch.

Fresh-checkout gate (run from `apps/kopia` on a spare port, no prior volumes):

```bash
IMAGE_TAG=tester-env-kopia:integrator-check RUN_ID=integrator PORT=51516 \
  ./tester-env deploy   # warm-cache build + start, healthy in 5 s, 11.2 s total
IMAGE_TAG=tester-env-kopia:integrator-check RUN_ID=integrator PORT=51516 \
  ./tester-env verify   # 4 snapshots over 3 sources, keepLatest=10, /repo present
```

`deploy` and `verify` passed; `reset` removes only the `-integrator` container
and `kopia-{config,repo,cache}-integrator` volumes and keeps the image.
