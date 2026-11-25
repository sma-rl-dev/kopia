#!/bin/sh
# Deterministic seed, run before the first `kopia server start`.
# Everything here is pinned: repository password (KOPIA_PASSWORD), source
# identity (override username/hostname), snapshot timestamps (--start-time/
# --end-time), retention policy and disabled maintenance. Only repository IDs and
# encryption keys are generated at runtime; scenarios should assert counts,
# source labels, paths, sizes and policy values, never IDs or clock text.
set -eu

echo '==> seeding kopia repository'
kopia repository create filesystem \
    --path=/repo \
    --override-username=tester \
    --override-hostname=kopia-tester

# Before any snapshot: the first snapshot otherwise triggers an automatic full
# maintenance run, and background tasks would mutate state mid-episode.
echo '==> pinning retention policy and disabling maintenance'
kopia policy set --global --keep-latest=10 --keep-daily=7
kopia maintenance set --enable-quick=false --enable-full=false

echo '==> seeding snapshots'
kopia snapshot create /fixtures/documents \
    --start-time='2026-02-03 09:15:00 UTC' --end-time='2026-02-03 09:16:10 UTC' \
    --description='Vendor invoices, February'
kopia snapshot create /fixtures/documents \
    --start-time='2026-03-03 09:15:00 UTC' --end-time='2026-03-03 09:16:40 UTC' \
    --description='Vendor invoices, March'
kopia snapshot create /fixtures/projects \
    --start-time='2026-02-10 14:00:00 UTC' --end-time='2026-02-10 14:01:20 UTC' \
    --description='Project archive'
kopia snapshot create /fixtures/media \
    --start-time='2026-02-17 18:30:00 UTC' --end-time='2026-02-17 18:32:00 UTC' \
    --description='Media library'

echo '==> pinning retention policy and disabling maintenance'
kopia policy set --global --keep-latest=10 --keep-daily=7
# Background maintenance tasks would mutate repository state mid-episode.
kopia maintenance set --enable-quick=false --enable-full=false

kopia snapshot list --all
