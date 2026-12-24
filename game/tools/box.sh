#!/usr/bin/env bash
# box.sh befehl… : führt etwas Speicherhungriges (godot, Chromium) in einem eigenen Bereich mit Obergrenze aus. Sonst zählt es zur App,
# aus der es gestartet wurde, und das System beendet bei vollem Speicher die ganze App statt nur dieses Programms.
# Alle Aufrufe zusammen: BOX_ALL (Standard 4G).
[[ -n "${GLOSSO_BOX:-}" ]] || ! systemctl --user show-environment > /dev/null 2>&1 && exec "$@"
export GLOSSO_BOX=1
systemctl --user set-property --runtime glosso.slice "MemoryMax=${BOX_ALL:-4G}" MemorySwapMax=512M > /dev/null 2>&1
exec systemd-run --user --scope --quiet --collect --slice=glosso.slice -p MemoryMax=2500M -p MemorySwapMax=256M -- "$@"
