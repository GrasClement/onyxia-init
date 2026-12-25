#!/bin/bash
# Test helpers: a throwaway HOME and a PATH that holds only stubs plus a fixed
# list of real tools, so that a test cannot touch the machine it runs on.
# shellcheck shell=bash

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$TESTS_DIR")"
export REPO_DIR
FAILED=0
REAL_TOOLS="bash sh jq git grep sed cat mkdir mv rm cp ln getent mktemp chmod dirname basename
readlink rmdir date sleep env find sort diff tr head tail wc cmp touch ls cut awk du sha256sum tar gzip unzip"

# sandbox STUB...: creates $SB with home/, bin/ and calls.log; the named stubs
# are the only commands available besides REAL_TOOLS.
sandbox() {
    local tool path
    SB="$(mktemp -d)"
    mkdir "$SB/home" "$SB/bin"
    : >"$SB/calls.log"
    for tool in $REAL_TOOLS; do
        path="$(command -v "$tool")" || continue
        ln -s "$path" "$SB/bin/$tool"
    done
    for tool in id "$@"; do
        ln -sf "$TESTS_DIR/stub.sh" "$SB/bin/$tool"
    done
}

# in_sandbox COMMAND...: runs with the sandbox HOME and PATH and a minimal
# environment; variables for the command go first as NAME=VALUE words.
in_sandbox() {
    env -i HOME="$SB/home" PATH="$SB/bin" TMPDIR="$SB" STUB_LOG="$SB/calls.log" STUB_STATE="$SB" \
        GIT_CONFIG_NOSYSTEM=1 "$@"
}

cleanup() { [ -n "${SB:-}" ] && rm -rf "$SB"; }

fail() {
    echo "  FAIL: $*" >&2
    FAILED=$((FAILED + 1))
}

assert_eq() { [ "$1" = "$2" ] || fail "$3: expected '$2', got '$1'"; }
assert_contains() { grep -qF -- "$2" <<<"$1" || fail "$3: '$2' not found"; }
assert_not_contains() { ! grep -qF -- "$2" <<<"$1" || fail "$3: '$2' found"; }
assert_called() { grep -qE -- "$1" "$SB/calls.log" || fail "expected a call matching '$1'"; }
assert_not_called() { ! grep -qE -- "$1" "$SB/calls.log" || fail "unexpected call matching '$1'"; }

# Content fingerprint of a directory tree: paths, types, link targets and file hashes.
tree_state() {
    (cd "$1" && find . \( -type f -exec sha256sum {} + \) -o \( -type l -printf 'link %p -> %l\n' \) -o -printf 'dir %p\n' | sort)
}

run_tests() {
    local name
    for name in $(declare -F | awk '{print $3}' | grep '^test_'); do
        echo "- $name"
        SB=""
        "$name"
        cleanup
    done
    if [ "$FAILED" -gt 0 ]; then
        echo "$FAILED assertion(s) failed" >&2
        exit 1
    fi
}
