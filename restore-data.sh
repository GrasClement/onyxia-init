#!/bin/bash
# Restores backed-up data from S3 into a local directory with the aws CLI and
# the credentials of the environment (AWS_* variables, which win) or those of
# ~/.aws/credentials. AWS_ENDPOINT_URL names the store. Shows what it would
# copy unless --apply is given, never deletes anything, and prints object count
# and size on both sides as the reference for a later comparison.
#
# Usage: restore-data.sh [--apply] [--force] [S3_URI [DEST]]
#   S3_URI  s3://bucket/prefix   (or RESTORE_S3_URI)
#   DEST    local directory      (or RESTORE_DEST)
#   --apply  copy for real (default: dry run)
#   --force  with --apply, accept a destination that is not empty
#
# Exit status: 0 done, 2 usage, 3 aws CLI or variables missing,
# 4 credentials refused or expired, 5 nothing under the URI, 6 destination not empty.
set -uo pipefail

APPLY=0
FORCE=0
POSITIONAL=()
while [ $# -gt 0 ]; do
    case "$1" in
        --apply) APPLY=1 ;;
        --force) FORCE=1 ;;
        -h | --help)
            sed -n '2,15s/^# \{0,1\}//p' "$0"
            exit 0
            ;;
        -*)
            echo "restore-data.sh: unknown option '$1'" >&2
            exit 2
            ;;
        *) POSITIONAL+=("$1") ;;
    esac
    shift
done
URI="${POSITIONAL[0]:-${RESTORE_S3_URI:-}}"
DEST="${POSITIONAL[1]:-${RESTORE_DEST:-}}"

case "$URI" in
    s3://?*) URI="${URI%/}" ;;
    *)
        echo "restore-data.sh: give the source as s3://bucket/prefix (argument or RESTORE_S3_URI)" >&2
        exit 2
        ;;
esac
if [ -z "$DEST" ]; then
    echo "restore-data.sh: give the destination directory (argument or RESTORE_DEST)" >&2
    exit 2
fi
if ! command -v aws >/dev/null; then
    echo "restore-data.sh: aws CLI not found" >&2
    exit 3
fi
if { [ -z "${AWS_ACCESS_KEY_ID:-}" ] || [ -z "${AWS_SECRET_ACCESS_KEY:-}" ]; } &&
    ! grep -qs '^aws_access_key_id' "${HOME}/.aws/credentials"; then
    echo "restore-data.sh: no S3 keys, neither in AWS_* variables nor in ~/.aws/credentials" >&2
    exit 3
fi

# One listing serves as credential check and as reference output.
errors="$(mktemp)" || exit 1
trap 'rm -f "$errors"' EXIT
if ! summary="$(aws s3 ls --recursive --summarize "${URI}/" 2>"$errors" </dev/null | tail -2)"; then
    code="$(sed -n 's/.*(\([A-Za-z0-9.]*\)).*/\1/p' "$errors" | head -1)"
    echo "restore-data.sh: the listing was refused (${code:-no error code})." >&2
    echo "Pod credentials expire a few days after the service starts: start a new service" >&2
    echo "or renew the keys in ~/.aws/credentials, then run this again from a new terminal." >&2
    exit 4
fi
objects="$(sed -n 's/.*Total Objects: *//p' <<<"$summary")"
bytes="$(sed -n 's/.*Total Size: *//p' <<<"$summary")"
echo "source:      ${objects:-?} object(s), ${bytes:-?} byte(s)"
if [ "${objects:-0}" = 0 ]; then
    echo "restore-data.sh: nothing under the given URI" >&2
    exit 5
fi

if [ "$APPLY" = 0 ]; then
    echo "dry run: would copy into $DEST (re-run with --apply)"
    existed=0
    [ -e "$DEST" ] && existed=1
    aws s3 sync "$URI" "$DEST" --dryrun </dev/null
    status=$?
    # The CLI creates the destination even for a dry run: leave no trace.
    [ "$existed" = 0 ] && [ -d "$DEST" ] && rmdir "$DEST" 2>/dev/null
    exit "$status"
fi

if [ -d "$DEST" ] && [ -n "$(find "$DEST" -mindepth 1 -print -quit)" ] && [ "$FORCE" = 0 ]; then
    echo "restore-data.sh: $DEST is not empty; files with the same name would be replaced." >&2
    echo "Use --force to restore into it anyway (nothing is ever deleted)." >&2
    exit 6
fi
mkdir -p "$DEST" || exit 1
aws s3 sync "$URI" "$DEST" --no-progress </dev/null || {
    echo "restore-data.sh: the copy stopped with an error; run it again to resume" >&2
    exit 1
}
local_objects="$(find "$DEST" -type f | wc -l)"
local_bytes="$(find "$DEST" -type f -printf '%s\n' | awk '{ total += $1 } END { print total + 0 }')"
echo "destination: ${local_objects} file(s), ${local_bytes} byte(s)"
if [ "$local_objects" = "$objects" ] && [ "$local_bytes" = "$bytes" ]; then
    echo "counts match"
elif [ "$FORCE" = 1 ]; then
    echo "counts differ, which is expected if the destination already held other files"
else
    echo "restore-data.sh: counts differ between source and destination" >&2
    exit 1
fi
