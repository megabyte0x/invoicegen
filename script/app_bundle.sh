# Builds InvoiceGen.app out of what the Swift compiler makes. build_and_run.sh and
# package_release.sh load this file, so the app that a developer runs and the app that is released
# are put together by the same lines.
#
# macOS still comes with Bash 3.2, so everything here has to work in that version. The one-letter
# options are those of the BSD tools in macOS, most of which have no long form.

# shellcheck shell=bash

readonly APP_NAME="InvoiceGen"
readonly APP_ICON_NAME="InvoiceGenAppIcon"
readonly BUNDLE_ID="com.megabyte0x.InvoiceGen"
readonly SYSTEM_VERSION_MIN="14.0"
readonly BUILD_NUMBER="${INVOICEGEN_BUILD_NUMBER:-2}"
# A dash is an ad-hoc signature, which is good for this Mac only.
readonly CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"

ROOT_DIRECTORY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly ROOT_DIRECTORY
readonly APP_ICON_SOURCE="$ROOT_DIRECTORY/Sources/InvoiceGenApp/Resources/invoicegen-logo.png"

# Compiles the app and writes a complete, unsigned bundle.
create_app_bundle() {
    local configuration="$1" version="$2" app_bundle="$3"
    local contents_directory="$app_bundle/Contents"
    local products_directory

    swift build --configuration "$configuration" --product "$APP_NAME"
    products_directory="$(swift build --configuration "$configuration" --show-bin-path)"

    rm -rf "$app_bundle"
    mkdir -p "$contents_directory/MacOS" "$contents_directory/Resources"
    cp "$products_directory/$APP_NAME" "$contents_directory/MacOS/$APP_NAME"
    chmod +x "$contents_directory/MacOS/$APP_NAME"
    write_app_information "$version" "$contents_directory/Info.plist"
    install_app_icon "$contents_directory/Resources"
}

# INVOICEGEN_VERSION comes from the tag in a workflow. Without it, Cargo.toml has the version.
read_version() {
    local version="${INVOICEGEN_VERSION:-}"
    if [[ -z "$version" ]]; then
        version="$(sed -n 's/^version = "\(.*\)"/\1/p' "$ROOT_DIRECTORY/Cargo.toml" | head -n 1)"
    fi
    if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        fail "the version must look like 1.2.3, got \"$version\""
    fi
    echo "$version"
}

write_app_information() {
    local version="$1" path="$2"
    local document_type="http://www.apple.com/DTDs/PropertyList-1.0.dtd"
    local events_reason="InvoiceGen needs permission to open a Mail draft"
    events_reason="$events_reason with your invoice PDF attached."

    cat >"$path" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "$document_type">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>
  <string>$APP_ICON_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$version</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_NUMBER</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.business</string>
  <key>LSMinimumSystemVersion</key>
  <string>$SYSTEM_VERSION_MIN</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSAppleEventsUsageDescription</key>
  <string>$events_reason</string>
</dict>
</plist>
PLIST
}

install_app_icon() {
    local resources_directory="$1"
    local iconset_directory="$resources_directory/$APP_ICON_NAME.iconset"
    local size_points

    if [[ ! -f "$APP_ICON_SOURCE" ]]; then
        fail "missing app icon source: $APP_ICON_SOURCE"
    fi

    rm -rf "$iconset_directory"
    mkdir -p "$iconset_directory"
    # macOS picks one of these by the size it needs. A name with @2x is for a sharper display.
    for size_points in 16 32 128 256 512; do
        write_icon "$size_points" "$iconset_directory/icon_${size_points}x${size_points}.png"
        write_icon "$((size_points * 2))" \
            "$iconset_directory/icon_${size_points}x${size_points}@2x.png"
    done

    iconutil -c icns "$iconset_directory" -o "$resources_directory/$APP_ICON_NAME.icns"
    rm -rf "$iconset_directory"
    cp "$APP_ICON_SOURCE" "$resources_directory/invoicegen-logo.png"
}

write_icon() {
    local size_pixels="$1" path="$2"
    sips -z "$size_pixels" "$size_pixels" "$APP_ICON_SOURCE" --out "$path" >/dev/null
}

fail() {
    echo "error: $1" >&2
    exit 1
}
