#!/usr/bin/env bash
# Builds the app for a release and packs it into dist/release/InvoiceGen-<version>.dmg.
#
# Without any setting the signature is ad-hoc, for a test on this Mac. A release needs both:
#
#   CODESIGN_IDENTITY         the Developer ID Application certificate to sign with
#   INVOICEGEN_NOTARY_PROFILE the keychain profile that notarytool uses
#
# INVOICEGEN_NOTARY_KEYCHAIN and INVOICEGEN_NOTARY_TIMEOUT are optional. See docs/releases.md.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/app_bundle.sh"

readonly NOTARY_PROFILE="${INVOICEGEN_NOTARY_PROFILE:-}"
readonly NOTARY_KEYCHAIN="${INVOICEGEN_NOTARY_KEYCHAIN:-}"
readonly NOTARY_TIMEOUT="${INVOICEGEN_NOTARY_TIMEOUT:-30m}"

readonly DMG_WINDOW_WIDTH=760
readonly DMG_WINDOW_HEIGHT=440
readonly DETACH_ATTEMPTS_MAX=10
readonly DETACH_DELAY_SECONDS=3

VERSION="$(read_version)"
readonly VERSION
readonly RELEASE_DIRECTORY="$ROOT_DIRECTORY/dist/release"
readonly RELEASE_NAME="$APP_NAME-$VERSION"
readonly APP_BUNDLE="$RELEASE_DIRECTORY/$APP_NAME.app"
readonly DMG_PATH="$RELEASE_DIRECTORY/$RELEASE_NAME.dmg"
readonly DMG_WRITABLE_PATH="$RELEASE_DIRECTORY/$RELEASE_NAME-rw.dmg"
readonly DMG_MOUNT_DIRECTORY="$RELEASE_DIRECTORY/$RELEASE_NAME-mount"
readonly DMG_STAGE_DIRECTORY="$RELEASE_DIRECTORY/$RELEASE_NAME-dmg-root"
readonly DMG_BACKGROUND=".background/background.png"

main() {
    if [[ -n "$NOTARY_PROFILE" && "$CODESIGN_IDENTITY" == "-" ]]; then
        fail "INVOICEGEN_NOTARY_PROFILE requires a Developer ID CODESIGN_IDENTITY."
    fi

    trap remove_temporary_files EXIT
    remove_temporary_files
    rm -f "$DMG_PATH"

    create_app_bundle release "$VERSION" "$APP_BUNDLE"
    sign_app_bundle
    stage_dmg
    create_dmg
    if [[ "$CODESIGN_IDENTITY" != "-" ]]; then
        codesign --force --sign "$CODESIGN_IDENTITY" --timestamp "$DMG_PATH"
        codesign --verify --verbose=2 "$DMG_PATH"
    fi
    if [[ -n "$NOTARY_PROFILE" ]]; then
        notarize_dmg
    fi

    echo "Packaged $APP_BUNDLE"
    echo "Created $DMG_PATH with a drag-to-Applications Finder layout"
}

# Runs before the work, for what a run that was killed left behind, and after it, however it ends.
remove_temporary_files() {
    # This fails when nothing is mounted there, which is the usual case.
    hdiutil detach "$DMG_MOUNT_DIRECTORY" -force >/dev/null 2>&1 || true
    rm -rf "$DMG_STAGE_DIRECTORY" "$DMG_MOUNT_DIRECTORY"
    rm -f "$DMG_WRITABLE_PATH"
}

sign_app_bundle() {
    local signing_options=(--force --deep)
    if [[ "$CODESIGN_IDENTITY" != "-" ]]; then
        # Apple notarizes only an app with the hardened runtime and a secure timestamp.
        signing_options+=(--options runtime --timestamp)
    fi
    codesign "${signing_options[@]}" --sign "$CODESIGN_IDENTITY" "$APP_BUNDLE"
    codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
}

# Puts together what a person sees in the window of the disk image.
stage_dmg() {
    mkdir -p "$DMG_STAGE_DIRECTORY/$(dirname "$DMG_BACKGROUND")"
    ditto "$APP_BUNDLE" "$DMG_STAGE_DIRECTORY/$APP_NAME.app"
    ln -s /Applications "$DMG_STAGE_DIRECTORY/Applications"
    swift "$ROOT_DIRECTORY/script/render_dmg_background.swift" \
        "$DMG_STAGE_DIRECTORY/$DMG_BACKGROUND" \
        "$APP_NAME" \
        "$DMG_WINDOW_WIDTH" \
        "$DMG_WINDOW_HEIGHT"
}

# Finder keeps the layout of a window in the volume itself. The image is therefore first made
# writable and mounted, so that Finder can store it, and then converted to the final format.
create_dmg() {
    hdiutil create \
        -volname "$APP_NAME" \
        -srcfolder "$DMG_STAGE_DIRECTORY" \
        -ov \
        -format UDRW \
        "$DMG_WRITABLE_PATH"

    mkdir -p "$DMG_MOUNT_DIRECTORY"
    hdiutil attach "$DMG_WRITABLE_PATH" \
        -readwrite \
        -noverify \
        -nobrowse \
        -mountpoint "$DMG_MOUNT_DIRECTORY"
    arrange_dmg_window
    sync
    rm -rf "$DMG_MOUNT_DIRECTORY/.fseventsd"
    sync
    detach_dmg

    hdiutil convert "$DMG_WRITABLE_PATH" \
        -format UDZO \
        -imagekey zlib-level=9 \
        -o "$DMG_PATH"
    hdiutil verify "$DMG_PATH"
}

# Finder and Spotlight can hold on to a new volume for some seconds, and it cannot be detached
# then. It is not forced, because that could lose what Finder has just stored.
detach_dmg() {
    local attempt
    for ((attempt = 1; attempt <= DETACH_ATTEMPTS_MAX; attempt++)); do
        if hdiutil detach "$DMG_MOUNT_DIRECTORY"; then
            return
        fi
        echo "The disk image is in use, attempt $attempt of $DETACH_ATTEMPTS_MAX." >&2
        sleep "$DETACH_DELAY_SECONDS"
    done
    fail "the disk image at $DMG_MOUNT_DIRECTORY is still in use"
}

arrange_dmg_window() {
    local origin=100
    local right="$((origin + DMG_WINDOW_WIDTH))" bottom="$((origin + DMG_WINDOW_HEIGHT))"

    osascript <<APPLESCRIPT
tell application "Finder"
  set dmgFolder to POSIX file "$DMG_MOUNT_DIRECTORY" as alias
  open dmgFolder
  set dmgWindow to container window of dmgFolder
  set current view of dmgWindow to icon view
  set toolbar visible of dmgWindow to false
  set statusbar visible of dmgWindow to false
  set bounds of dmgWindow to {$origin, $origin, $right, $bottom}
  set viewOptions to icon view options of dmgWindow
  set arrangement of viewOptions to not arranged
  set icon size of viewOptions to 96
  set backgroundImage to POSIX file "$DMG_MOUNT_DIRECTORY/$DMG_BACKGROUND" as alias
  set background picture of viewOptions to backgroundImage
  set position of item "$APP_NAME.app" of dmgFolder to {190, 250}
  set position of item "Applications" of dmgFolder to {565, 250}
  update dmgFolder without registering applications
  delay 1
  close dmgWindow
end tell
APPLESCRIPT
}

# Sends the image to Apple, waits for the answer, and attaches the ticket to the image, so that
# the app also opens on a Mac that is offline.
notarize_dmg() {
    local submission_path="$RELEASE_DIRECTORY/$RELEASE_NAME-notary-submission.json"
    local result_path="$RELEASE_DIRECTORY/$RELEASE_NAME-notary-result.json"
    local submission_id status
    local credentials=(--keychain-profile "$NOTARY_PROFILE")
    if [[ -n "$NOTARY_KEYCHAIN" ]]; then
        credentials+=(--keychain "$NOTARY_KEYCHAIN")
    fi

    echo "Submitting $DMG_PATH for notarization with keychain profile $NOTARY_PROFILE"
    xcrun notarytool submit "$DMG_PATH" \
        "${credentials[@]}" \
        --no-s3-acceleration \
        --output-format json >"$submission_path"
    submission_id="$(plutil -extract id raw -o - "$submission_path")"
    echo "Notary submission ID: $submission_id"

    if ! xcrun notarytool wait "$submission_id" \
        "${credentials[@]}" \
        --timeout "$NOTARY_TIMEOUT" \
        --output-format json >"$result_path"; then
        echo "Notarization did not complete within $NOTARY_TIMEOUT." >&2
        echo "Poll status with:" >&2
        echo "xcrun notarytool info $submission_id ${credentials[*]}" >&2
        exit 1
    fi

    status="$(plutil -extract status raw -o - "$result_path")"
    if [[ "$status" != "Accepted" ]]; then
        echo "Notarization finished with status: $status" >&2
        echo "Fetch the log with:" >&2
        echo "xcrun notarytool log $submission_id ${credentials[*]}" >&2
        exit 1
    fi

    xcrun stapler staple "$DMG_PATH"
    xcrun stapler validate "$DMG_PATH"
}

main "$@"
