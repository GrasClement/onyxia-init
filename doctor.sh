#!/bin/bash
# Read-only check of a pod: tools, authentication, persistent links, optional
# MCP server, GROBID and S3 credentials. Changes nothing and prints no secret,
# account name or bucket content. Exit status: number of failed checks.
#
# Usage: doctor.sh [--mcp NAME] [--s3 URI] [--grobid URL] [--persist DIR]
# The same values can come from MCP_NAME, RESTORE_S3_URI, GROBID_URL and
# INIT_CLAUDE_PERSIST_DIR. A check whose value is missing is skipped.
set -uo pipefail

MCP_NAME="${MCP_NAME:-}"
S3_URI="${RESTORE_S3_URI:-}"
GROBID_URL="${GROBID_URL:-}"
PERSIST="${INIT_CLAUDE_PERSIST_DIR:-}"
FAILURES=0

while [ $# -gt 0 ]; do
    case "$1" in
        --mcp) MCP_NAME="${2:?}" ;;
        --s3) S3_URI="${2:?}" ;;
        --grobid) GROBID_URL="${2:?}" ;;
        --persist) PERSIST="${2:?}" ;;
        -h | --help)
            sed -n '2,9s/^# \{0,1\}//p' "$0"
            exit 0
            ;;
        *)
            echo "doctor.sh: unknown argument '$1'" >&2
            exit 64
            ;;
    esac
    shift 2
done

ok() { echo "OK    $*"; }
skip() { echo "SKIP  $*"; }
fail() {
    echo "FAIL  $*"
    FAILURES=$((FAILURES + 1))
}

check_tool() { # check_tool NAME [VERSION_ARGS...]
    local name="$1" version
    shift
    if ! command -v "$name" >/dev/null; then
        fail "$name: not found"
        return 1
    fi
    version="$("$name" "${@:---version}" 2>&1 </dev/null | head -1)"
    ok "$name: $version"
}

check_link() { # check_link PATH [EXPECTED_TARGET]
    local path="$1" expected="${2:-}" target
    if [ ! -L "$path" ]; then
        if [ -e "$path" ]; then
            fail "$path: not a link, it will be lost with the pod"
        else
            fail "$path: missing"
        fi
        return
    fi
    target="$(readlink "$path")"
    if [ ! -e "$path" ]; then
        fail "$path: link to a target that does not exist"
    elif [ -n "$expected" ] && [ "$target" != "$expected" ]; then
        fail "$path: links to another place than the expected directory"
    else
        ok "$path: linked"
    fi
}

check_tool uv
check_tool git
if [ "$(git config --global --get push.autoSetupRemote 2>/dev/null)" = true ]; then
    ok "git: push.autoSetupRemote"
else
    fail "git: push.autoSetupRemote is not set"
fi

if check_tool gh; then
    # The output names the account: only the status is used.
    if gh auth status >/dev/null 2>&1 </dev/null; then
        ok "gh: authenticated"
    else
        fail "gh: not authenticated (Git token in the Onyxia account, or 'gh auth login')"
    fi
fi

if [ -r "${HOME}/.config/onyxia-init/env.sh" ]; then
    ok "env.sh: present"
else
    fail "env.sh: ${HOME}/.config/onyxia-init/env.sh missing (init.sh has not run)"
fi

if check_tool claude; then
    check_link "${HOME}/.claude" "$PERSIST"
    check_link "${HOME}/.claude.json" "${PERSIST:+${PERSIST}/claude.json}"
    if [ -z "$MCP_NAME" ]; then
        skip "mcp: no server name given (--mcp)"
    elif claude mcp get "$MCP_NAME" >/dev/null 2>&1 </dev/null; then
        ok "mcp: '$MCP_NAME' is registered"
    else
        fail "mcp: '$MCP_NAME' is not registered (see register-mcp.sh)"
    fi
fi

if [ -z "$GROBID_URL" ]; then
    skip "grobid: no URL given (--grobid)"
elif [ "$(curl -fsS -m 5 "${GROBID_URL%/}/api/isalive" 2>/dev/null </dev/null)" = true ]; then
    ok "grobid: alive, version $(curl -fsS -m 5 "${GROBID_URL%/}/api/version" 2>/dev/null </dev/null | head -c 80)"
else
    fail "grobid: no answer from ${GROBID_URL%/}/api/isalive"
fi

if check_tool aws; then
    if { [ -z "${AWS_ACCESS_KEY_ID:-}" ] || [ -z "${AWS_SECRET_ACCESS_KEY:-}" ]; } &&
        ! grep -qs '^aws_access_key_id' "${HOME}/.aws/credentials"; then
        fail "s3: no keys, neither in AWS_* variables nor in ~/.aws/credentials"
    else
        [ -n "${AWS_ENDPOINT_URL:-}" ] || echo "NOTE  s3: AWS_ENDPOINT_URL is not set, the AWS endpoints will be used"
        # Listing a prefix proves the credentials are accepted. Listing all
        # buckets is not used: it can time out on a shared store even with valid keys.
        if [ -z "$S3_URI" ]; then
            skip "s3: no URI given (--s3 s3://bucket/prefix), credentials not tested"
        elif error="$(aws s3 ls "${S3_URI%/}/" --cli-connect-timeout 10 --cli-read-timeout 30 2>&1 >/dev/null </dev/null)"; then
            ok "s3: credentials accepted for the given URI"
        else
            code="$(sed -n 's/.*(\([A-Za-z0-9.]*\)).*/\1/p' <<<"$error" | head -1)"
            fail "s3: listing refused (${code:-no error code}). Wrong URI, or expired pod credentials: start a new service or renew the keys in ~/.aws/credentials"
        fi
    fi
fi

echo "${FAILURES} failed check(s)"
exit "$FAILURES"
