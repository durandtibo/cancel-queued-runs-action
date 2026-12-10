#!/usr/bin/env bats

# Tests of dev/check_export.sh: the archive has the required files, none of the ignored directories and a
# small size.

setup() {
	REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
	SCRIPT="${REPO_ROOT}/dev/check_export.sh"
	TMP_REPO="${BATS_TEST_TMPDIR:-$(mktemp -d)}/repo"
}

# Create a throwaway git repository with the required files, the given extra files (paths) and the
# given .gitattributes content.
make_repo() {
	local attributes="$1"
	shift
	mkdir -p "${TMP_REPO}/scripts"
	cd "${TMP_REPO}"
	git init -q
	git config user.email t@example.com
	git config user.name t
	touch LICENSE CODEOWNERS README.md SECURITY.md action.yaml scripts/cancel.sh
	for f in "$@"; do
		mkdir -p "$(dirname "$f")"
		touch "$f"
	done
	printf '%s' "$attributes" >.gitattributes
	git add -A
	git commit -q -m init
}

@test "passes on the repository" {
	cd "${REPO_ROOT}"
	run "${SCRIPT}"
	[ "$status" -eq 0 ]
	[[ "$output" == *"scripts/cancel.sh"* ]] || false
}

@test "passes when the ignored directories are not exported" {
	make_repo $'/tests/ export-ignore\n' tests/file
	run "${SCRIPT}"
	[ "$status" -eq 0 ]
}

@test "passes when a small extra file is exported" {
	make_repo '' CONTRIBUTING.md
	run "${SCRIPT}"
	[ "$status" -eq 0 ]
}

@test "fails when a required file is not exported" {
	make_repo $'/README.md export-ignore\n'
	run "${SCRIPT}"
	[ "$status" -eq 1 ]
	[[ "$output" == *"❌"* ]] || false
	[[ "$output" == *"README.md"* ]] || false
}

@test "fails when an ignored directory is exported" {
	make_repo '' tests/file
	run "${SCRIPT}"
	[ "$status" -eq 1 ]
	[[ "$output" == *"tests/"* ]] || false
}

@test "fails when the archive is too big" {
	make_repo ''
	head -c 400000 /dev/zero >big.bin
	git add big.bin
	git commit -q -m big
	run "${SCRIPT}"
	[ "$status" -eq 1 ]
	[[ "$output" == *"bytes"* ]] || false
}

# A listing bigger than the pipe buffer: a `printf | grep -q` would get SIGPIPE under pipefail.
@test "finds the required files when the file list is long" {
	local dir files=() i
	dir="z$(printf 'd%.0s' {1..120})"
	for i in $(seq 600); do
		files+=("${dir}/$(printf 'f%.0s' {1..90})${i}")
	done
	make_repo '' "${files[@]}"
	run "${SCRIPT}"
	[[ "$output" != *"is needed but is not exported"* ]] || false
}
