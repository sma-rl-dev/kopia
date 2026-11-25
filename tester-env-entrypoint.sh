#!/bin/sh
# Seed once (first start only), then run the UI server.
#
# Auth: kopia's React UI has no login page - with --server-password the tester
# would face a native browser Basic-auth dialog, which is OS input rather than a
# DOM oracle. This environment therefore runs unauthenticated, which binding a
# non-loopback address only allows with the explicitly dangerous flag below.
# Swap in `--server-username=... --server-password=...` (drop --without-password
# and the dangerous flag) if a Basic-auth flow is ever needed.
set -eu

if [ ! -f "${KOPIA_CONFIG_PATH}" ]; then
    /usr/local/bin/tester-env-seed.sh
fi

exec /usr/local/bin/kopia server start \
    --address=0.0.0.0:51515 \
    --ui \
    --insecure \
    --without-password \
    --allow-extremely-dangerous-unauthenticated-server-on-the-network
