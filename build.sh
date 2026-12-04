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

URL=https://setups.astervista.com/zsh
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

# Works even when run with sudo on a repo owned by another user.
git() { command git -c safe.directory="$ROOT" "$@"; }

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
# init.zsh learns the base URL, for: shellkit update
sed "s|@BASE_URL@|$URL|g" src/zsh/init.zsh >"$B/init.zsh"
cp src/zsh/config.zsh "$B/"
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
STYLE="<style>
$(cat src/web/style.css)
</style>"

# glow_ansi STYLE FILE: Markdown rendered for the terminal, without glow's
# full-width padding of coloured spaces. The Markdown goes in on stdin, so it
# works with any glow install (a snap-packaged glow can't read files in /tmp).
# Stops the build if glow fails or prints nothing.
glow_ansi() {
	if ! CLICOLOR_FORCE=1 glow -s "$1" -w 88 - <"$2" >"$BUILD/glow.out" 2>"$BUILD/glow.err" ||
		[ ! -s "$BUILD/glow.out" ]; then
		echo "glow failed to render $2 (glow: $(command -v glow), $(glow --version 2>&1 | head -n 1)):" >&2
		cat "$BUILD/glow.err" >&2
		exit 1
	fi
	awk '{
		while (sub(/\033\[[0-9;]*m *\033\[m[ \t]*$/, "")) {}
		gsub(/\033\[[0-9;]*m\033\[m/, "")
		sub(/[ \t]+$/, "")
		print
	}' "$BUILD/glow.out"
}

render() {
	sed -e "s|@VERSION@|$VERSION|g" -e "s|@BASE_URL@|$2|g" -e "s|@SHA256@|$SHA|g" \
		install.sh.in >"$1/install.sh"
	chmod +x "$1/install.sh"
	sed -e "s|@VERSION@|$VERSION|g" -e "s|@BASE_URL@|$2|g" src/readme.md >"$1/readme.md"
	glow_ansi dark "$1/readme.md" >"$1/readme"
	echo "$VERSION" >"$1/VERSION"
}

# Pages: every page is a fake terminal window (see src/web/style.css).
#   page_open TITLE BAR-TEXT   page_close
page_open() {
	cat <<HTML
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>$1</title>
$STYLE
</head><body>
<div class="term"><div class="bar"><i></i><i></i><i></i><b>$2</b></div>
HTML
}
page_close() {
	echo '</div></body></html>'
}
# A prompt line: $ COMMAND (HTML allowed in COMMAND)
cmd() { printf '<span class="ps">$</span> <span class="cmd">%s</span>\n' "$1"; }

# Root page: index.html at the base URL. The readme as printed by curl,
# rendered in the system's light or dark style, then the files.
root_page() { # DIR URL
	_host=${2#*://}
	{
		page_open "astervista-shell" "$_host"
		for _theme in dark light; do
			echo "<pre class=\"theme-$_theme\"><span class=\"title\">astervista-shell</span>"
			cat <<HTML
<span class="mu">zsh + Neovim setup · version $VERSION</span>

<span class="intro">A terminal setup that installs with one command, on macOS and Linux,
with or without oh-my-zsh. It adds mouse support and Shift selection to the
zsh command line, fuzzy history search, a status bar with git status and the
last command's result, and a LazyVim configuration whose colours follow the
mode. It installs only what's missing, and never overwrites files you changed.</span>

<span class="mu"># install or update</span>
$(cmd "curl -fsSL $2/install.sh | sh")

<span class="mu"># everything it does, how to set it up, how to remove it</span>
HTML
			cmd "curl -fsSL $2/readme"
			glow_ansi $_theme "$1/readme.md" | awk -f src/web/ansi2html.awk
			cmd "ls"
			echo "<a href=\"install.sh\">install.sh</a>  <a href=\"readme\">readme</a>  <a href=\"readme.md\">readme.md</a>  <a href=\"$BUNDLE\">$BUNDLE</a>  <a href=\"versions/\">versions/</a>"
			echo
			cmd "git remote get-url origin"
			echo "<a href=\"https://github.com/Astervista/setups-zsh\">https://github.com/Astervista/setups-zsh</a>"
			echo
			echo "<span class=\"ps\">$</span> <span class=\"cur\"></span></pre>"
		done
		page_close
	} >"$1/index.html"
}

# Page for an archived version: versions/VERSION/index.html
version_page() { # DIR URL
	_commit=$(git log -1 --format=%h)
	_date=$(git log -1 --format=%cd --date=format:%Y-%m-%d)
	_host=${2#*://}
	{
		page_open "astervista-shell $VERSION" "$_host"
		echo "<pre><span class=\"title\">astervista-shell $VERSION</span>"
		cat <<HTML
<span class="mu">archived version · $_date</span>

<span class="intro">This is a frozen copy of version $VERSION. Its installer always installs
exactly this version, even after newer ones are published: use it to pin a
machine to a known setup or to go back to an earlier one. The latest version
is at <a href="../../">$(echo "${2%/versions/*}" | sed 's|^[a-z]*://||')</a>.</span>

HTML
		cmd "cd <a href=\"../\">..</a>/$VERSION && ls"
		echo "<a href=\"install.sh\">install.sh</a>  <a href=\"readme\">readme</a>  <a href=\"readme.md\">readme.md</a>  <a href=\"$BUNDLE\">$BUNDLE</a>"
		echo
		cmd "cat VERSION"
		echo "<span class=\"ac\">$VERSION</span>  <span class=\"mu\">commit $_commit · $_date</span>"
		echo
		cmd "sha256sum $BUNDLE"
		echo "$SHA  $BUNDLE"
		echo
		echo "<span class=\"mu\"># install exactly this version</span>"
		cmd "curl -fsSL $2/install.sh | sh"
		echo
		echo "<span class=\"mu\"># instructions for this version</span>"
		cmd "curl -fsSL $2/<a href=\"readme\">readme</a>"
		echo
		echo "<span class=\"ps\">$</span> <span class=\"cur\"></span></pre>"
		page_close
	} >"$1/index.html"
}

render "$OUT" "$URL"
root_page "$OUT" "$URL"
ARCHIVE=$OUT/versions/$VERSION
mkdir -p "$ARCHIVE"
cp "$OUT/$BUNDLE" "$ARCHIVE/"
render "$ARCHIVE" "$URL/versions/$VERSION"
version_page "$ARCHIVE" "$URL/versions/$VERSION"

echo "Built $VERSION in $OUT"
echo "  install.sh, readme, readme.md, $BUNDLE  -> $URL/"
echo "  versions/$VERSION/                      -> $URL/versions/$VERSION/"
