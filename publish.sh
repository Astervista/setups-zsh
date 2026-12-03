#!/bin/sh
# Publish a new version into the folder served at the base URL.
#
#   ./publish.sh PUBLISH_DIR [--url BASE_URL] [--allow-dirty] [--force]
#
# Each version is published once: raise VERSION (./bump.sh) for every change.
# --force replaces an already published version.
#
# 1. builds the current commit (see build.sh)
# 2. removes the currently published files from PUBLISH_DIR (everything except versions/)
# 3. puts the new install.sh, readme, readme.md and bundle there
# 4. archives the version in PUBLISH_DIR/versions/VERSION (its install.sh
#    downloads the archived bundle, so old versions keep working)
#
# Example on the server:
#   git pull && ./publish.sh /var/www/setups.astervista.com/zsh
set -eu

usage() { echo "usage: $0 PUBLISH_DIR [--url BASE_URL] [--allow-dirty] [--force]" >&2; exit 2; }

[ $# -ge 1 ] || usage
PUB=$1
shift
BUILD_ARGS=""
FORCE=0
while [ $# -gt 0 ]; do
	case $1 in
		--url) BUILD_ARGS="$BUILD_ARGS --url $2"; shift ;;
		--allow-dirty) BUILD_ARGS="$BUILD_ARGS --allow-dirty" ;;
		--force) FORCE=1 ;;
		*) usage ;;
	esac
	shift
done

case $PUB in
	''|/) echo "refusing to publish into '$PUB'" >&2; exit 1 ;;
esac
mkdir -p "$PUB/versions"
PUB=$(cd "$PUB" && pwd)

ROOT=$(cd "$(dirname "$0")" && pwd)
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT INT TERM

# shellcheck disable=SC2086
"$ROOT/build.sh" --out "$STAGE/out" $BUILD_ARGS
VERSION=$(cat "$STAGE/out/VERSION")

if [ -e "$PUB/versions/$VERSION" ]; then
	if [ "$FORCE" -eq 1 ]; then
		echo "note: versions/$VERSION already exists, replacing it (--force)" >&2
	else
		echo "version $VERSION is already published: raise it with ./bump.sh (or use --force)" >&2
		exit 1
	fi
fi

# Archive first, so the new top-level install.sh never points at a missing file.
rm -rf "$PUB/versions/.$VERSION.tmp"
cp -R "$STAGE/out/versions/$VERSION" "$PUB/versions/.$VERSION.tmp"
rm -rf "$PUB/versions/$VERSION"
mv "$PUB/versions/.$VERSION.tmp" "$PUB/versions/$VERSION"
date -u +%Y-%m-%d >"$PUB/versions/$VERSION/PUBLISHED"

# Replace the published files: new ones first, then remove the old leftovers.
for f in "$STAGE/out"/*; do
	[ -f "$f" ] || continue
	cp "$f" "$PUB/.$(basename "$f").tmp"
	mv "$PUB/.$(basename "$f").tmp" "$PUB/$(basename "$f")"
done
for f in "$PUB"/* "$PUB"/.[!.]*; do
	[ -e "$f" ] || continue
	name=$(basename "$f")
	[ "$name" = versions ] && continue
	[ -e "$STAGE/out/$name" ] || rm -rf "$f"
done

# versions/index.html: every archived version, newest first, as a terminal window.
BASE=$(sed -n 's|^KIT_URL="${KIT_URL:-\(.*\)}"$|\1|p' "$PUB/install.sh")
HOST=$(echo "$BASE" | sed 's|^[a-z]*://||')
{
	cat <<'HTML'
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>astervista-shell versions</title>
HTML
	echo "<style>"
	cat "$ROOT/src/web/style.css"
	echo "</style>"
	echo "</head><body>"
	echo "<div class=\"term\"><div class=\"bar\"><i></i><i></i><i></i><b>$HOST/versions</b></div>"
	echo "<pre><span class=\"title\">astervista-shell versions</span>"
	echo "<span class=\"mu\">every published version, newest first</span>"
	echo
	echo "<span class=\"intro\">Each version stays available after newer ones are published. Open one"
	echo "for its files and checksum, or install it directly:</span>"
	echo
	echo "<span class=\"ps\">\$</span> <span class=\"cmd\">curl -fsSL $BASE/versions/<span class=\"ac\">VERSION</span>/install.sh | sh</span>"
	echo
	echo "<span class=\"ps\">\$</span> <span class=\"cmd\">cat <a href=\"../VERSION\">../VERSION</a></span>"
	echo "<span class=\"ac\">$VERSION</span>"
	echo
	echo "<span class=\"ps\">\$</span> <span class=\"cmd\">ls -l versions/</span>"
	for d in "$PUB/versions"/*/; do
		[ -f "$d/install.sh" ] || continue
		basename "$d"
	done | sort -t. -k1,1nr -k2,2nr -k3,3nr | while read -r v; do
		pub=$(cat "$PUB/versions/$v/PUBLISHED" 2>/dev/null || echo "          ")
		cur=""
		[ "$v" = "$VERSION" ] && cur='  <span class="ac">← current</span>'
		printf '<span class="mu">drwxr-xr-x  %s</span>  <a href="%s/">%s/</a>%s\n' "$pub" "$v" "$v" "$cur"
	done
	echo
	echo "<span class=\"ps\">\$</span> <span class=\"cmd\">cd <a href=\"../\">..</a></span>"
	echo "<span class=\"ps\">\$</span> <span class=\"cur\"></span></pre>"
	echo "</div></body></html>"
} >"$PUB/versions/.index.html.tmp"
mv "$PUB/versions/.index.html.tmp" "$PUB/versions/index.html"

echo "Published $VERSION to $PUB"
echo "  current:  $(ls "$PUB" | grep -v '^versions$' | tr '\n' ' ')"
echo "  archived: versions/$VERSION ($(ls -d "$PUB/versions"/*/ | wc -l | tr -d ' ') versions kept, index updated)"
