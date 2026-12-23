#!/usr/bin/env bash
# Baut das Spiel und stellt es als Debug-Version online: https://marne404.github.io/glossonauts-debug/
# Nur der fertige Build geht dorthin, nie der Quelltext. Das Live-Spiel (glossonauts, Branch main) bleibt unberührt.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=${REPO:-Marne404/glossonauts-debug}
site=https://marne404.github.io/${repo#*/}/
v=$(git rev-parse --short HEAD)
[[ -z "$(git status --porcelain)" ]] || v="$v+"
rm -rf build/web && mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html > build/export.log 2>&1
[[ -s build/web/index.pck && -s build/web/index.wasm ]] || { tail -20 build/export.log >&2; exit 1; }
sed -i 's#<title>[^<]*</title>#<title>Glossonauts (Debug)</title>#; s#</title>#&<meta name="robots" content="noindex">#' build/web/index.html
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git clone -q --depth 1 "https://github.com/$repo.git" "$tmp/web"
git -C "$tmp/web" symbolic-ref HEAD refs/heads/main   # ein leeres Repo hat noch keinen Branch
find "$tmp/web" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
find build/web -maxdepth 1 -type f ! -name '*.import' -exec cp {} "$tmp/web/" \;
cp assets/CREDITS.md "$tmp/web/"
touch "$tmp/web/.nojekyll"
printf '# Glossonauts (Debug)\n\nTest build: %s\n\nAll rooms open: %s?ola=1\n\nModels, photos and sounds: [CREDITS.md](CREDITS.md)\n' "$site" "$site" > "$tmp/web/README.md"
cd "$tmp/web"
git add -A
if git diff --cached --quiet; then echo "schon online: $v"; exit 0; fi
mail=$(gh api user -q '"\(.id)+\(.login)@users.noreply.github.com"')
git -c user.name=Marne404 -c user.email="$mail" commit -qm "Glossonauts debug build $v" ${TRAILER:+-m "$TRAILER"}
git push -q origin HEAD:main
echo "gepusht: $v"
[[ "${NO_WAIT:-}" == 1 ]] && exit 0
want=$(sha1sum < index.pck)
for _ in $(seq 20); do
	sleep 5
	if [[ "$(curl -sf "${site}index.pck?$RANDOM" | sha1sum)" == "$want" ]]; then echo "online: $v  $site"; exit 0; fi
done
echo "gepusht, aber die Seite zeigt noch nicht den neuen Stand" >&2
exit 1
