#!/bin/bash
# Fails when a tracked file holds something a public repository must not hold:
# token shapes, e-mail addresses, literal bucket names, GitHub owners other than
# the upstream projects named below, and the repository owner's login.
#
#   PUBLIC_GUARD_EXTRA   extra extended regex to forbid (case-insensitive),
#                        for names that cannot be written in this file
#   GITHUB_REPOSITORY_OWNER  set by GitHub Actions; forbidden when present
set -u
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)" || exit 2

ALLOWED_OWNERS='owner|kermitt2|actions|InseeFrLab|adoptium'
status=0

forbid() { # forbid LABEL GREP_OPTIONS REGEX [EXCLUDE_REGEX]
    local label="$1" options="$2" regex="$3" exclude="${4:-}" hits
    hits="$(git grep -nI "$options" -e "$regex" -- . || true)"
    [ -n "$exclude" ] && hits="$(grep -vE -- "$exclude" <<<"$hits" || true)"
    if [ -n "$hits" ]; then
        # Only the place is printed, never the matched text.
        echo "FORBIDDEN ($label):" >&2
        cut -d: -f1,2 <<<"$hits" | sed 's/^/  /' >&2
        status=1
    fi
}

forbid "GitHub token" -E 'gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}'
forbid "JWT" -E 'eyJ[A-Za-z0-9_-]{20,}'
forbid "S3 client alias with credentials" -E 'MC_HOST_[A-Za-z0-9_]*='
forbid "AWS key" -E 'AKIA[0-9A-Z]{16}|AWS_(SECRET_ACCESS_KEY|SESSION_TOKEN)=[A-Za-z0-9/+]'
forbid "e-mail address" -E '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' \
    '@(v[0-9]|example\.)|git@github\.com'
forbid "literal bucket" -E 's3://[A-Za-z0-9]' 's3://(bucket|example)'
forbid "GitHub owner" -E '(github|githubusercontent)\.com[/:][A-Za-z0-9-]+/' \
    "(github|githubusercontent)\.com[/:]($ALLOWED_OWNERS)/"
if [ -n "${GITHUB_REPOSITORY_OWNER:-}" ]; then
    forbid "repository owner login" -iF "$GITHUB_REPOSITORY_OWNER"
fi
if [ -n "${PUBLIC_GUARD_EXTRA:-}" ]; then
    forbid "PUBLIC_GUARD_EXTRA" -iE "$PUBLIC_GUARD_EXTRA"
fi

[ "$status" = 0 ] && echo "public-repo guard: clean"
exit "$status"
