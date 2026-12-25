#!/bin/bash
# Registers an MCP server in Claude Code unless one with that name exists.
# The command is passed through as given; no file it mentions is read.
#
# Usage: register-mcp.sh [--dry-run] [--scope SCOPE] NAME -- COMMAND [ARGS...]
#   SCOPE defaults to user (stored in ~/.claude.json, which init.sh can link
#   into a persistent directory).
# Example, for a server that is an entry point of a uv project:
#   register-mcp.sh NAME -- uv run --directory "$PROJECT_DIR" --env-file "$ENV_FILE" ENTRY_POINT
set -uo pipefail

DRY_RUN=0
SCOPE=user
while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --scope)
            SCOPE="${2:?--scope needs a value}"
            shift
            ;;
        -h | --help)
            sed -n '2,9s/^# \{0,1\}//p' "$0"
            exit 0
            ;;
        *) break ;;
    esac
    shift
done
NAME="${1:-}"
if [ -z "$NAME" ] || [ "${2:-}" != -- ] || [ $# -lt 3 ]; then
    echo "usage: register-mcp.sh [--dry-run] [--scope SCOPE] NAME -- COMMAND [ARGS...]" >&2
    exit 2
fi
shift 2

if ! command -v claude >/dev/null; then
    echo "register-mcp.sh: claude not found" >&2
    exit 3
fi
if claude mcp get "$NAME" >/dev/null 2>&1 </dev/null; then
    echo "'$NAME' is already registered: nothing done ('claude mcp remove $NAME' first to change it)"
    exit 0
fi
if [ "$DRY_RUN" = 1 ]; then
    printf 'DRY-RUN: claude mcp add --scope %q %q --' "$SCOPE" "$NAME"
    printf ' %q' "$@"
    echo
    exit 0
fi
claude mcp add --scope "$SCOPE" "$NAME" -- "$@" </dev/null
