#!/usr/bin/env bash
# Sert uniquement le dossier docs/, et seulement sur cette machine.
cd "$(dirname "$0")" || exit 1
exec python3 -m http.server "${1:-8042}" --bind 127.0.0.1
