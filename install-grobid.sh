#!/bin/bash
# Optional: installs GROBID from its source archive, with a JDK 21 to run it.
# Nothing is installed system-wide and no running service is touched.
#
# Usage: install-grobid.sh [--dry-run] install | start | status
#   install  download and unpack the JDK and GROBID under GROBID_PREFIX, then make
#            the bundled binaries executable; steps already done are skipped
#   start    run the service in the foreground (first start compiles, needs network)
#   status   ask GROBID_URL whether the service is alive
#
# Variables:
#   GROBID_PREFIX     directory to install into (required by install and start).
#                     About 2.5 GB with the JDK, plus about 1.5 GB of build cache.
#   GROBID_VERSION    default 0.9.1
#   GROBID_ZIP_URL    default: the tag archive of the upstream repository
#   GROBID_SHA256     optional checksum of that archive
#   JDK_HOME          default GROBID_PREFIX/jdk21; kept as is when it holds bin/java
#   JDK_URL           default: latest Temurin 21 GA for linux x64 (tar.gz)
#   GRADLE_USER_HOME  default GROBID_PREFIX/gradle-home, so the build cache
#                     lives and survives with the installation
#   GROBID_URL        default http://localhost:8070
set -uo pipefail

DRY_RUN=0
COMMAND=""
while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        install | start | status) COMMAND="$1" ;;
        -h | --help)
            sed -n '2,21s/^# \{0,1\}//p' "$0"
            exit 0
            ;;
        *)
            echo "install-grobid.sh: unknown argument '$1'" >&2
            exit 2
            ;;
    esac
    shift
done
if [ -z "$COMMAND" ]; then
    echo "usage: install-grobid.sh [--dry-run] install | start | status" >&2
    exit 2
fi

GROBID_VERSION="${GROBID_VERSION:-0.9.1}"
GROBID_URL="${GROBID_URL:-http://localhost:8070}"
GROBID_ZIP_URL="${GROBID_ZIP_URL:-https://github.com/kermitt2/grobid/archive/refs/tags/${GROBID_VERSION}.zip}"
JDK_URL="${JDK_URL:-https://api.adoptium.net/v3/binary/latest/21/ga/linux/x64/jdk/hotspot/normal/eclipse}"

run() {
    if [ "$DRY_RUN" = 1 ]; then
        printf 'DRY-RUN:'
        printf ' %q' "$@"
        echo
    else
        "$@"
    fi
}

is_alive() { [ "$(curl -fsS -m 5 "${GROBID_URL%/}/api/isalive" 2>/dev/null </dev/null)" = true ]; }

if [ "$COMMAND" = status ]; then
    if is_alive; then
        echo "GROBID is alive at $GROBID_URL"
        exit 0
    fi
    echo "no answer from ${GROBID_URL%/}/api/isalive"
    exit 1
fi

if [ -z "${GROBID_PREFIX:-}" ]; then
    echo "install-grobid.sh: set GROBID_PREFIX (a directory on the persistent volume survives the pod)" >&2
    exit 2
fi
GROBID_DIR="${GROBID_PREFIX}/grobid-${GROBID_VERSION}"
JDK_HOME="${JDK_HOME:-${GROBID_PREFIX}/jdk21}"
GRADLE_USER_HOME="${GRADLE_USER_HOME:-${GROBID_PREFIX}/gradle-home}"

install_jdk() {
    local archive="${GROBID_PREFIX}/jdk.tar.gz"
    if [ -x "${JDK_HOME}/bin/java" ]; then
        echo "JDK: present in $JDK_HOME"
        return 0
    fi
    # JDK_HOME may lie outside the prefix, where the archive is downloaded.
    run mkdir -p "$GROBID_PREFIX" "$JDK_HOME" &&
        run curl -fsSL --retry 2 -o "$archive" "$JDK_URL" &&
        run tar -xzf "$archive" -C "$JDK_HOME" --strip-components=1 &&
        run rm -f "$archive" &&
        echo "JDK: installed in $JDK_HOME"
}

install_grobid() {
    local archive="${GROBID_PREFIX}/grobid-${GROBID_VERSION}.zip"
    if [ -f "${GROBID_DIR}/gradlew" ]; then
        echo "GROBID: present in $GROBID_DIR"
        return 0
    fi
    run mkdir -p "$GROBID_PREFIX" &&
        run curl -fsSL --retry 2 -o "$archive" "$GROBID_ZIP_URL" || return 1
    if [ -n "${GROBID_SHA256:-}" ] && [ "$DRY_RUN" = 0 ]; then
        if ! echo "${GROBID_SHA256}  ${archive}" | sha256sum -c --status; then
            echo "install-grobid.sh: checksum mismatch for $archive, removed" >&2
            rm -f "$archive"
            return 1
        fi
    fi
    # The archive holds one top-level directory, grobid-<version>.
    run unzip -q "$archive" -d "$GROBID_PREFIX" &&
        run rm -f "$archive" &&
        echo "GROBID: unpacked in $GROBID_DIR"
}

# The service calls pdfalto and loads the native libraries: an extraction that
# drops the mode bits leaves them unusable.
fix_modes() {
    if [ "$DRY_RUN" = 1 ]; then
        echo "DRY-RUN: chmod +x gradlew, grobid-home/pdfalto/lin-64/* and grobid-home/lib/lin-64/**/*.so"
        return 0
    fi
    chmod +x "${GROBID_DIR}/gradlew" || return 1
    find "${GROBID_DIR}/grobid-home/pdfalto/lin-64" -type f -exec chmod +x {} + &&
        find "${GROBID_DIR}/grobid-home/lib/lin-64" -type f -name '*.so' -exec chmod +x {} + &&
        echo "modes: bundled binaries are executable"
}

case "$COMMAND" in
    install)
        if ! { install_jdk && install_grobid && fix_modes; }; then
            echo "install-grobid.sh: installation incomplete, run it again to resume" >&2
            exit 1
        fi
        echo "next: GROBID_PREFIX=$GROBID_PREFIX $0 start"
        ;;
    start)
        if is_alive; then
            echo "GROBID already answers at $GROBID_URL: not starting a second one"
            exit 0
        fi
        if [ ! -f "${GROBID_DIR}/gradlew" ] || [ ! -x "${JDK_HOME}/bin/java" ]; then
            echo "install-grobid.sh: not installed under $GROBID_PREFIX, run 'install' first" >&2
            exit 1
        fi
        cd "$GROBID_DIR" || exit 1
        run exec env "JAVA_HOME=$JDK_HOME" "GRADLE_USER_HOME=$GRADLE_USER_HOME" ./gradlew run --no-daemon
        ;;
esac
