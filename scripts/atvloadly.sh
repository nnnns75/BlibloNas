#!/bin/sh
# Lance atvloadly (installation sur Apple TV). Usage : atvloadly.sh start|stop|status
# L'interface n'a pas de mot de passe : elle n'écoute que sur le Deck (127.0.0.1:5533).
# Si l'Apple TV n'apparaît pas, relancer avec ATVLOADLY_ROOT=1.
run() {
    if [ "${ATVLOADLY_ROOT:-0}" = 1 ]; then sudo podman "$@"; else podman "$@"; fi
}
data="$HOME/.local/share/atvloadly"
case "$1" in
start)
    if [ ! -S /var/run/avahi-daemon/socket ]; then
        echo "Avahi est éteint. Lancez : sudo systemctl enable --now avahi-daemon" >&2
        exit 1
    fi
    mkdir -p "$data"
    if run container exists atvloadly; then
        run start atvloadly
    else
        run run -d --name=atvloadly --security-opt seccomp:unconfined --restart=always \
            -p 127.0.0.1:5533:80 -v "$data:/data" \
            -v /var/run/dbus:/var/run/dbus -v /var/run/avahi-daemon:/var/run/avahi-daemon \
            docker.io/bitxeno/atvloadly:latest
    fi && echo "Interface : http://127.0.0.1:5533"
    ;;
stop) run stop atvloadly ;;
status) run ps -a --filter name=atvloadly --format '{{.Names}} {{.Status}}' ;;
*) echo "Usage : $0 start|stop|status" >&2; exit 2 ;;
esac
