#!/bin/sh
# Raise the version in VERSION:  ./bump.sh patch | minor | major | X.Y.Z
#   patch  1.4.2 -> 1.4.3   fixes
#   minor  1.4.2 -> 1.5.0   new features
#   major  1.4.2 -> 2.0.0   changes that break existing installs
set -eu
cd "$(dirname "$0")"
cur=$(tr -d ' \t\r\n' <VERSION)
case ${1:-} in
	patch|minor|major)
		echo "$cur" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+' || { echo "VERSION isn't X.Y.Z: $cur" >&2; exit 1; }
		new=$(echo "$cur" | awk -F'[.-]' -v k="$1" '{
			if (k == "major") print $1 + 1 ".0.0"
			else if (k == "minor") print $1 "." $2 + 1 ".0"
			else print $1 "." $2 "." $3 + 1 }') ;;
	[0-9]*.[0-9]*.[0-9]*) new=$1 ;;
	*) echo "usage: $0 patch|minor|major|X.Y.Z  (current: $cur)" >&2; exit 2 ;;
esac
echo "$new" >VERSION
echo "$cur -> $new  (commit it, then publish)"
