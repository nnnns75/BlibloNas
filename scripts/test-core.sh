#!/bin/sh
# Lance les tests du paquet Core dans un conteneur Swift (pas de Swift sur SteamOS).
cd "$(dirname "$0")/.." || exit 1
exec podman run --rm -v "$PWD/Core:/pkg" -w /pkg docker.io/library/swift:6.0 swift test
