#!/bin/sh
# Teste la synchronisation contre un serveur Samba jetable, dans deux conteneurs.
cd "$(dirname "$0")/.." || exit 1
podman rm -f bliblonas-smbtest >/dev/null 2>&1
podman run -d --name bliblonas-smbtest docker.io/library/alpine:3.20 sh -c '
  apk add --no-cache samba >/dev/null &&
  adduser -D -H test && printf "secret\nsecret\n" | smbpasswd -a -s test &&
  mkdir /data && chown test /data &&
  printf "[global]\nserver role = standalone server\n[Multimedia]\npath=/data\nread only=no\nvalid users=test\n" > /etc/samba/smb.conf &&
  exec smbd --foreground --no-process-group --debug-stdout' >/dev/null || exit 1
for i in $(seq 1 60); do
  podman exec bliblonas-smbtest sh -c 'nc -z 127.0.0.1 445' 2>/dev/null && break
  sleep 2
done
podman run --rm --network container:bliblonas-smbtest -e SMB_HOST=127.0.0.1 -v "$PWD:/repo" -w /repo/SyncKit \
  docker.io/library/swift:6.0 swift test
status=$?
podman rm -f bliblonas-smbtest >/dev/null
exit $status
