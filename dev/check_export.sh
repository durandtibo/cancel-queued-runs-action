#!/usr/bin/env bash

# check_export.sh - Check the files exported by git archive
#
# Description:
#   Checks the archive that the consumers of the action get (`git archive`, which applies the
#   export-ignore rules of .gitattributes, and which GitHub also serves as the tarball that tools
#   such as OpenSSF Scorecard read). The repository ships everything by default; this checks that:
#     1. the files the action needs at runtime and the files the tools look for are exported
#        (REQUIRED below),
#     2. the big directories that are not used at runtime are not exported (IGNORED below),
#     3. the archive stays under MAX_BYTES, so a big file does not slip in.
#   `uses: ./` runs the whole checkout, so a file marked export-ignore by mistake would pass the
#   action tests and break the release. When the action starts using a new file, add it to REQUIRED
#   and make sure .gitattributes does not ignore it.
#
# Usage:
#   dev/check_export.sh
#   make check-export
#
# Run it from the root of the repository. It checks the files of HEAD (commit the change
# first).
#
# Exit Codes:
#   0 - The archive has the required files, none of the ignored directories and a small size
#   1 - A required file is missing, an ignored directory is exported or the archive is too big

set -euo pipefail

REQUIRED="CODEOWNERS
LICENSE
README.md
SECURITY.md
action.yaml
scripts/cancel.sh"

IGNORED=".make/
dev/
review/
tests/"

# Maximum size of the archive in bytes (a tar is padded, so this is a rough budget).
MAX_BYTES=262144

archive="$(mktemp)"
trap 'rm -f "$archive"' EXIT
git archive --worktree-attributes HEAD >"$archive"
actual="$(tar tf "$archive" | LC_ALL=C sort)"
size="$(wc -c <"$archive" | tr -d ' ')"

status=0
for f in $REQUIRED; do
	if ! printf '%s\n' "$actual" | grep -Fxq -- "$f"; then
		echo "❌ $f is needed but is not exported (check .gitattributes)" >&2
		status=1
	fi
done
for d in $IGNORED; do
	if printf '%s\n' "$actual" | grep -Fq -- "$d"; then
		echo "❌ $d is exported but must be ignored (check .gitattributes)" >&2
		status=1
	fi
done
if [ "$size" -gt "$MAX_BYTES" ]; then
	echo "❌ The archive is $size bytes, more than $MAX_BYTES: ignore the big files in .gitattributes" >&2
	status=1
fi
[ "$status" -eq 0 ] || exit 1

echo "✅ The archive has the required files and is $size bytes:"
printf '%s\n' "$actual"
