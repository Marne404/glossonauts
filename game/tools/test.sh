#!/usr/bin/env bash
# tools/test.sh house_test [abbruch_test …] : Tests ohne Bildschirm, höchstens 2 gleichzeitig auf diesem Rechner.
# Zeigt nur, was zählt: Fehler und die Anzahl bestandener Prüfungen. ONLY=living/nap für einen einzigen Auftrag.
[[ -n "${GLOSSO_BOX:-}" ]] || exec "$(dirname "$0")/box.sh" "$0" "$@"   # eigener Speicherbereich, siehe box.sh
cd "$(dirname "$0")/.."; bad=0
export TMPDIR=${TMPDIR:-$HOME/.cache/glossonauts-tmp}; mkdir -p "$TMPDIR"
for t in "$@"; do
	while :; do for i in 1 2; do exec 8> "/tmp/glosso-test-$i"; flock -n 8 && break 2; done; sleep 1; done
	log=$(mktemp)
	fix=""; [[ $t == figur_test || $t == chaos_test || $t == spuren_test ]] && fix="--fixed-fps 30"
	timeout "${LIMIT:-400}" godot --headless $fix --path . -s "res://tests/$t.gd" > "$log" 2>&1 8>&-; rc=$?
	grep -A3 -E '^FAIL |SCRIPT ERROR|Parse Error' "$log" | head -40
	n=$(grep -cE '^FAIL |SCRIPT ERROR|Parse Error' "$log")
	echo "$t: $(grep -c ^PASS "$log") bestanden, $n Fehler, Ende $rc"
	[[ $n == 0 && $rc == 0 ]] || bad=1
	rm -f "$log"; exec 8>&-
done
exit $bad
