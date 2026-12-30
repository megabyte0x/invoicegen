#!/usr/bin/env bash
# Builds a debug version of the app into dist/InvoiceGen.app and starts it:
#
#   ./script/build_and_run.sh [run|--debug|--logs|--telemetry|--verify]
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/app_bundle.sh"

readonly APP_BUNDLE="$ROOT_DIRECTORY/dist/$APP_NAME.app"
readonly APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"

main() {
    local mode="${1:-run}"
    local version

    # A mode that does not exist is an error before the build, not minutes later.
    case "$mode" in
        run | --debug | debug | --logs | logs | --telemetry | telemetry | --verify | verify) ;;
        *)
            echo "usage: $0 [run|--debug|--logs|--telemetry|--verify]" >&2
            exit 2
            ;;
    esac

    version="$(read_version)"

    # This fails when the app is not running, which is as good.
    pkill -x "$APP_NAME" >/dev/null 2>&1 || true
    create_app_bundle debug "$version" "$APP_BUNDLE"
    codesign --force --deep --sign "$CODESIGN_IDENTITY" "$APP_BUNDLE" >/dev/null
    start_app "$mode"
}

start_app() {
    local mode="$1"
    case "$mode" in
        run)
            open_app
            ;;
        --debug | debug)
            lldb -- "$APP_BINARY"
            ;;
        --logs | logs)
            open_app
            show_log "process == \"$APP_NAME\""
            ;;
        --telemetry | telemetry)
            open_app
            show_log "subsystem == \"$BUNDLE_ID\""
            ;;
        --verify | verify)
            open_app
            # An app that crashes at the start is gone after this time.
            sleep 1
            pgrep -x "$APP_NAME" >/dev/null
            ;;
        *)
            fail "main must refuse the mode $mode"
            ;;
    esac
}

open_app() {
    /usr/bin/open -n "$APP_BUNDLE"
}

show_log() {
    /usr/bin/log stream --info --style compact --predicate "$1"
}

main "$@"
