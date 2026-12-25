#!/bin/bash
# One stub for every external command the scripts call: it logs the call and
# answers according to its name and to STUB_* variables.
name="$(basename "$0")"
[ "$name" = id ] || echo "$name $*" >>"${STUB_LOG:?}"

case "$name" in
    id)
        # Only 'id -u' is used: STUB_UID=0 plays root.
        echo "${STUB_UID:-1000}"
        ;;
    getent)
        [ -n "${STUB_USER_HOME:-}" ] && echo "$2:x:1000:100::${STUB_USER_HOME}:/bin/bash"
        ;;
    code-server)
        [ "$1" = --list-extensions ] && echo "${STUB_EXTENSIONS:-}"
        [ "$1" = --install-extension ] && [ "$2" = "${STUB_EXT_FAIL:-}" ] && exit 1
        ;;
    curl)
        [ "${STUB_CURL_RC:-0}" = 0 ] || exit "$STUB_CURL_RC"
        out=""
        while [ $# -gt 0 ]; do
            [ "$1" = -o ] && out="$2"
            shift
        done
        if [ -n "$out" ]; then
            # shellcheck disable=SC2016
            echo 'echo "installer $*" >>"$STUB_LOG"' >"$out"
        else
            echo "${STUB_CURL_BODY:-true}"
        fi
        ;;
    sudo)
        [ "${STUB_SUDO_RC:-0}" = 0 ] || exit "$STUB_SUDO_RC"
        [ "$1" = -n ] && shift
        [ "$1" = true ] && exit 0
        exec "$@"
        ;;
    runuser)
        # runuser -u USER -- COMMAND...
        shift 3
        exec "$@"
        ;;
    apt-get)
        # Installing gh makes a gh stub appear.
        [ "$1" = install ] && ln -sf "$0" "$(dirname "$0")/gh"
        ;;
    uv)
        [ "$1" = --version ] && echo "uv 0.0.0"
        exit "${STUB_UV_RC:-0}"
        ;;
    gh)
        [ "$1 $2" = "auth status" ] && exit "${STUB_GH_AUTH_RC:-0}"
        ;;
    pgrep)
        exit "${STUB_PGREP_RC:-1}"
        ;;
    claude)
        registry="${STUB_STATE:?}/mcp-registry"
        case "$1 $2" in
            "mcp get") grep -qxF -- "$3" "$registry" 2>/dev/null || exit 1 ;;
            "mcp add")
                shift 2
                while [ "${1#-}" != "$1" ]; do
                    [ "$1" = --scope ] && shift
                    shift
                done
                echo "$1" >>"$registry"
                ;;
        esac
        ;;
esac
exit 0
