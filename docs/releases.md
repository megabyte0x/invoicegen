# InvoiceGen release guide

Run local commands from the repository root. Pushing a version tag such as
`v0.2.1` triggers both GitHub Actions release workflows.

## Steps of a release

Merging to `main` publishes the website, and the website links to the DMG of the
version in the repository. So the files are published first and the new version
reaches `main` last.

1. Merge the changes themselves, with the version still the released one.
2. On a branch, run `pnpm set:version 1.2.3`. It writes the version in all nine
   files that hold it.
3. In `CHANGELOG.md`, write what changed for the people who use InvoiceGen, under
   a heading such as `## 1.2.3 - 2026-01-31`. It becomes the text of the GitHub
   release. `pnpm release:notes 1.2.3` shows it. Update
   `site/public/changelog.html` too.
4. Start the workflow "CLI, npm, and Homebrew Release" on that branch with the dry
   run ticked. It builds and packs everything and publishes nothing.
5. Tag the last commit of the branch and push the tag:
   `git tag -a v1.2.3 -m "InvoiceGen 1.2.3"`, then `git push origin v1.2.3`. Or
   draft a release on GitHub with the new tag `v1.2.3` and that branch as its
   target, leave the notes empty, and publish it. The workflows fill in the notes
   and the files. A version on npm cannot be replaced or used again.
6. When both workflows have finished, merge the branch with a merge commit, so
   that the tagged commit is part of `main`.

If one workflow fails after another has published, run the failed jobs again.
Every step can be repeated: files on the GitHub release are replaced, and npm
versions that exist are skipped.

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
version (for example, `0.2.1`), and pick the tag of that version as the branch.
The workflow stops when the two do not agree.

## Rust CLI

Each archive and each platform package holds the binary, `LICENSE` and
`THIRD-PARTY-NOTICES`. When you change the version of `pdfc` in `Cargo.toml`, copy
its notices again: `NOTICE` and `THIRD-PARTY-NOTICES` from its packages in
`~/.cargo/registry/src`, and the one in `pdfc-ops/src/std14/metrics.rs`.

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
