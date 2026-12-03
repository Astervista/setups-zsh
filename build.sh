#!/bin/sh
# Build the files to publish.
#
#   ./build.sh [--url BASE_URL] [--out DIR] [--allow-dirty]
#
# The version is the semantic version in the VERSION file (e.g. 1.4.2); raise it
# with ./bump.sh. Uncommitted changes are refused unless --allow-dirty, which
# builds VERSION-dirty for testing.
#
# Output (default DIR: dist):
#   DIR/install.sh  DIR/readme  DIR/readme.md  DIR/bundle-VERSION.tar.gz  DIR/VERSION
#       served at BASE_URL/
#   DIR/versions/VERSION/  the same files, pointing at BASE_URL/versions/VERSION
#       (an archived install.sh downloads its own archived bundle)
#
# Needs: git, tar, gzip, sed, awk, sha256sum or shasum, and glow for the readme.
set -eu

URL=https://configs.astervista.com/zsh
OUT=dist
ALLOW_DIRTY=0

while [ $# -gt 0 ]; do
	case $1 in
		--url) URL=$2; shift ;;
		--out) OUT=$2; shift ;;
		--allow-dirty) ALLOW_DIRTY=1 ;;
		*) echo "usage: $0 [--url BASE_URL] [--out DIR] [--allow-dirty]" >&2; exit 2 ;;
	esac
	shift
done
URL=${URL%/}

cd "$(dirname "$0")"
ROOT=$(pwd)
case $OUT in /*) ;; *) OUT=$ROOT/$OUT ;; esac

for tool in git tar gzip sed awk glow; do
	command -v $tool >/dev/null 2>&1 || { echo "missing: $tool" >&2; exit 1; }
done

# ------------------------------------------------------------------ version

git rev-parse --git-dir >/dev/null 2>&1 || { echo "not a git repository" >&2; exit 1; }
git rev-parse HEAD >/dev/null 2>&1 || { echo "no commits yet: commit first" >&2; exit 1; }
VERSION=$(tr -d ' \t\r\n' <VERSION 2>/dev/null || true)
if ! printf '%s\n' "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$'; then
	echo "VERSION must hold a version like 1.2.3 (found: '$VERSION')" >&2
	exit 1
fi
if [ -n "$(git status --porcelain)" ]; then
	if [ "$ALLOW_DIRTY" -eq 1 ]; then
		VERSION="$VERSION-dirty"
		echo "warning: uncommitted changes, building $VERSION" >&2
	else
		echo "uncommitted changes: commit them first (or use --allow-dirty for a test build)" >&2
		exit 1
	fi
fi

sha256() {
	if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
	else shasum -a 256 "$1" | awk '{print $1}'
	fi
}

# ------------------------------------------------------------------ bundle

BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD"' EXIT INT TERM
B=$BUILD/bundle
mkdir -p "$B/zsh"

# Bundle layout (what install.sh expects):
#   VERSION  init.zsh  config.zsh  zsh/plugins/...  atuin/config.toml  nvim/...  nvim.files
cp src/zsh/init.zsh src/zsh/config.zsh "$B/"
cp -R src/zsh/plugins "$B/zsh/"
cp -R src/atuin "$B/atuin"
cp -R src/nvim "$B/nvim"
find "$B" -name .DS_Store -exec rm -f {} +
echo "$VERSION" >"$B/VERSION"
(cd "$B/nvim" && find . -type f | sed 's|^\./||' | sort) >"$B/nvim.files"
chmod +x "$B/zsh/plugins/atuin-fzf/atuin-fzf-list"

rm -rf "$OUT"
mkdir -p "$OUT"
BUNDLE=bundle-$VERSION.tar.gz
# Plain ustar format so any tar (GNU, BSD, busybox) can unpack it.
(cd "$B" && COPYFILE_DISABLE=1 tar -cf - --format ustar . | gzip -9 >"$OUT/$BUNDLE")
SHA=$(sha256 "$OUT/$BUNDLE")

# ------------------------------------------------------------------ installer + readme

# render DIR URL: install.sh, readme.md and readme for files served at URL.
render() {
	sed -e "s|@VERSION@|$VERSION|g" -e "s|@BASE_URL@|$2|g" -e "s|@SHA256@|$SHA|g" \
		install.sh.in >"$1/install.sh"
	chmod +x "$1/install.sh"
	sed -e "s|@VERSION@|$VERSION|g" -e "s|@BASE_URL@|$2|g" src/readme.md >"$1/readme.md"
	# glow reads stdin when it isn't a terminal, hence </dev/null. It pads every
	# line to the full width with coloured spaces: strip that padding.
	CLICOLOR_FORCE=1 glow -s dark -w 88 "$1/readme.md" </dev/null |
		awk '{
			while (sub(/\033\[[0-9;]*m *\033\[m[ \t]*$/, "")) {}
			gsub(/\033\[[0-9;]*m\033\[m/, "")
			sub(/[ \t]+$/, "")
			print
		}' >"$1/readme"
	echo "$VERSION" >"$1/VERSION"
}

render "$OUT" "$URL"
ARCHIVE=$OUT/versions/$VERSION
mkdir -p "$ARCHIVE"
cp "$OUT/$BUNDLE" "$ARCHIVE/"
render "$ARCHIVE" "$URL/versions/$VERSION"

echo "Built $VERSION in $OUT"
echo "  install.sh, readme, readme.md, $BUNDLE  -> $URL/"
echo "  versions/$VERSION/                      -> $URL/versions/$VERSION/"
