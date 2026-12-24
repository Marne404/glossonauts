#!/usr/bin/env bash
# Filmt eine Animation unsichtbar und macht einen Bilderbogen daraus.
#   tools/film.sh living/nap [ausgabeordner]       ein Auftrag von Anfang bis Ende
#   tools/film.sh cut [ausgabeordner]              tests/films/cut.gd
# Umgebung: VIEW=player|close|side  HUD=1 (Oberfläche zeigen)  FPS=4 (Bilder je Sekunde im Bogen)
#           SIZE=1024x768 (Tablet), 1600x740 (Handy)
#           FROM=3 TO=6 (nur diese Sekunden, dann ruhig FPS=12)  COLS=5  W=384 (Breite je Bild)
# Ergebnis: <name>.mp4 und <name>_1.png, _2.png … (je höchstens 30 Bilder, oben links die Sekunde)
set -u
export TMPDIR=${TMPDIR:-$HOME/.cache/glossonauts-tmp}; mkdir -p "$TMPDIR"   # nicht /tmp: das liegt im Arbeitsspeicher
cd "$(dirname "$0")/.."
name=${1//\//_}; out=${2:-$HOME/.cache/glossonauts-shots/film}; mkdir -p "$out"
[[ -d .godot ]] || godot --headless --path . --import > /dev/null 2>&1
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
if [[ -n ${SIZE:-} ]]; then
	# Der Film ist immer so groß wie das Grundbild: dieses auf das Seitenverhältnis bringen, wie es das Fenster täte
	SIZE=$(awk -F x '{a = $1 / $2; if (a > 16 / 9) printf "%dx720", 720 * a; else printf "1280x%d", 1280 / a}' <<< "$SIZE"); export SIZE
	printf '[display]\nwindow/size/viewport_width=%d\nwindow/size/viewport_height=%d\n' "${SIZE%x*}" "${SIZE#*x}" > override.cfg
	trap 'rm -rf "$t" override.cfg' EXIT
fi
FILM=$1 GLOSSO_WEB_LOOK=1 LIMIT=${LIMIT:-240} tools/hidden.sh godot --path . --display-driver wayland --rendering-method gl_compatibility \
	--audio-driver Dummy --resolution "${SIZE:-1280x720}" --write-movie "$t/a.avi" --fixed-fps 30 -s tests/film.gd > "$t/log" 2>&1
grep -E 'SCRIPT ERROR|FILM_|Parse Error|^ +at: .*\.gd|^ +\[[0-9]+\]' "$t/log" | sort | uniq -c | sort -rn | head -${ERR:-25}
s=$(grep -oP 'FILM_START \K\d+' "$t/log" || echo 0)
[[ -s "$t/a.avi" ]] || { tail -20 "$t/log"; exit 1; }
rm -f "$out/$name"_*.png
sec=$(awk "BEGIN{print $s/30}")
ffmpeg -v error -y -ss "$sec" -i "$t/a.avi" -an -c:v libx264 -crf 23 -pix_fmt yuv420p "$out/$name.mp4"
a=${FROM:-0}; len=${TO:+-t $(awk "BEGIN{print ${TO:-0}-$a}")}
ffmpeg -v error -y -ss "$a" ${len:-} -i "$out/$name.mp4" -vf "fps=${FPS:-4},scale=${W:-384}:-1,drawtext=text='%{eif\:floor(t+$a)\:d}.%{eif\:mod((t+$a)*10\,10)\:d}':x=6:y=4:fontsize=20:fontcolor=white:borderw=2,tile=${COLS:-5}x$((30 / ${COLS:-5}))" "$out/${name}_%d.png"
ls "$out/$name"*
