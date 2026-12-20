#!/bin/sh
# Serveur Samba jetable avec quelques vidéos d'essai. Usage : samba-test.sh start|stop [vidéo]
NAME=bliblonas-smbtest
if [ "$1" = stop ]; then podman rm -f $NAME >/dev/null 2>&1; exit 0; fi
podman rm -f $NAME >/dev/null 2>&1
podman run -d --name $NAME $2 docker.io/library/alpine:3.20 sh -c '
  apk add --no-cache samba >/dev/null &&
  adduser -D -H test && printf "secret\nsecret\n" | smbpasswd -a -s test &&
  F="/data/Disque 6to/Films" && mkdir -p "$F/Alien ³ BD-50/BDMV/STREAM" "$F/Plat/STREAM" &&
  head -c 1000 /dev/urandom > "$F/Alien ³ BD-50/BDMV/STREAM/00000.m2ts" &&
  head -c 9000 /dev/urandom > "$F/Alien ³ BD-50/BDMV/STREAM/00800.m2ts" &&
  head -c 500 /dev/urandom > "$F/Plat/index.bdmv" && head -c 500 /dev/urandom > "$F/Plat/STREAM/00001.m2ts" &&
  head -c 500 /dev/urandom > "$F/Dune (2021).mkv" && echo 1 > "$F/Dune (2021).fr.srt" &&
  chown -R test /data &&
  printf "[global]\nserver role = standalone server\n[Multimedia]\npath=/data\nread only=no\nvalid users=test\n" > /etc/samba/smb.conf &&
  exec smbd --foreground --no-process-group --debug-stdout' >/dev/null || exit 1
for i in $(seq 1 60); do
  podman exec $NAME sh -c 'nc -z 127.0.0.1 445' 2>/dev/null && exit 0
  sleep 2
done
exit 1
