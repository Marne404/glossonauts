#!/usr/bin/env bash
# hidden.sh befehl… : führt etwas (z. B. godot) in einem unsichtbaren Compositor aus – kein Fenster auf dem Monitor.
# Höchstens SLOTS (Standard 2) gleichzeitig auf diesem Rechner, der Rest wartet.
set -u
[[ -n "${GLOSSO_BOX:-}" ]] || exec "$(dirname "$0")/box.sh" "$0" "$@"   # eigener Speicherbereich, siehe box.sh
export TMPDIR=${TMPDIR:-$HOME/.cache/glossonauts-tmp}; mkdir -p "$TMPDIR"   # nicht /tmp: das liegt im Arbeitsspeicher
for n in $(seq 600); do
	for i in $(seq "${SLOTS:-2}"); do
		exec 9> "/tmp/glosso-slot-$i"
		flock -n 9 && break 2
	done
	sleep 1
done
d=$(mktemp -d)
cat > "$d/run.sh" <<R
#!/usr/bin/env bash
echo "\$WAYLAND_DISPLAY" > $d/ready
R
chmod +x "$d/run.sh"
printf 'xwayland disable\noutput HEADLESS-1 resolution %s\ndefault_border none\nexec %s\n' "${SIZE:-1280x720}" "$d/run.sh" > "$d/conf"
env -u DISPLAY -u WAYLAND_DISPLAY -u SWAYSOCK -u HYPRLAND_INSTANCE_SIGNATURE WLR_BACKENDS=headless \
	WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=gles2 sway -c "$d/conf" > "$d/sway.log" 2>&1 9>&- &
sway=$!
trap 'kill $sway 2>/dev/null; rm -rf "$d"' EXIT
for _ in $(seq 100); do [[ -s "$d/ready" ]] && break; sleep 0.05; done
[[ -s "$d/ready" ]] || { cat "$d/sway.log" >&2; exit 99; }
env -u DISPLAY WAYLAND_DISPLAY="$(cat "$d/ready")" timeout "${LIMIT:-120}" "$@" 9>&-
