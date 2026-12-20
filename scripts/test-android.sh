#!/bin/sh
# Tests du cœur Android, contre un serveur Samba jetable.
cd "$(dirname "$0")/.." || exit 1
scripts/samba-test.sh start || exit 1
podman run --rm --network container:bliblonas-smbtest -e SMB_HOST=127.0.0.1 -e CORE_ONLY=1 \
  -v "$PWD/android:/project" -v bliblonas-gradle:/root/.gradle -w /project \
  ghcr.io/cirruslabs/android-sdk:35 ./gradlew -q :core:test --no-daemon
status=$?
scripts/samba-test.sh stop
exit $status
