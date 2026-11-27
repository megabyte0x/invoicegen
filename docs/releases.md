# InvoiceGen release guide

Run local commands from the repository root. Pushing a version tag such as
`v0.2.1` triggers both GitHub Actions release workflows. Keep the tag, Cargo
version, root `package.json` version, and npm package versions in sync.

## macOS app

For an ad-hoc signed DMG for local testing, run `./script/package_release.sh`
on macOS. It stages `dist/release/InvoiceGen.app` and produces
`dist/release/InvoiceGen-<version>.dmg`.

To sign and notarize a distributable DMG, store your Apple notarization
credentials in the Keychain and pass the profile and Developer ID identity:

```sh
xcrun notarytool store-credentials invoicegen-notary --apple-id "you@example.com" --team-id "TEAMID"

CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
INVOICEGEN_NOTARY_PROFILE="invoicegen-notary" \
./script/package_release.sh
```

If notarization is still in progress when the script times out, check the
reported submission ID rather than re-uploading:

```sh
xcrun notarytool info SUBMISSION_ID --keychain-profile invoicegen-notary
```

The [GitHub Release workflow](../.github/workflows/release.yml) signs, notarizes,
and uploads the DMG. It requires these GitHub Actions secrets:

| Secret | Value |
| --- | --- |
| `MACOS_CERTIFICATE_P12` | Base64-encoded Developer ID Application `.p12` |
| `MACOS_CERTIFICATE_PASSWORD` | Password for the `.p12` |
| `APP_STORE_CONNECT_API_ISSUER_ID` | Issuer ID for the Team API key |
| `APP_STORE_CONNECT_API_KEY_ID` | Key ID for the Team API key |
| `APP_STORE_CONNECT_API_PRIVATE_KEY` | Contents of the private `.p8` key |

To replace a DMG on an existing release, manually run the workflow with its
version (for example, `0.2.1`).

## Rust CLI

The [CLI publish workflow](../.github/workflows/publish.yml) builds macOS and
Linux archives, uploads them to GitHub Releases, and publishes the wrapper and
platform packages under `@megabyte0x` on npm. Package metadata and the published
README live in [`npm/`](../npm/). The root package is private and builds the site.

- Configure npm trusted publishing for the wrapper and each platform package
  with workflow filename `publish.yml` (not `.github/workflows/publish.yml`).
- To update the [Homebrew tap](https://github.com/megabyte0x/homebrew-tap), set
  `HOMEBREW_TAP_TOKEN` to a token with push access to that repository.

To check packaging on the current host without publishing:

```sh
pnpm test:cli-packaging
pnpm build:cli-release
ALLOW_MISSING_CLI_BINARIES=1 pnpm stage:npm-cli
```

For staging a release, omit `ALLOW_MISSING_CLI_BINARIES` so staging fails if
any required platform binary is missing.
