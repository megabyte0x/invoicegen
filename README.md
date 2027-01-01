# InvoiceGen

InvoiceGen is a free, local-first invoicing app for freelancers and small teams.
Manage clients and projects, create invoices, and export PDFs in the native
macOS app. The Rust CLI uses the same data format for scripting and automation.
Your invoice data stays on your machine; no account or cloud service is required.

[Website](https://invoicegen.megabyte.sh/) ·
[Docs](https://invoicegen.megabyte.sh/docs) ·
[CLI guide](https://invoicegen.megabyte.sh/cli) ·
[Changelog](https://invoicegen.megabyte.sh/changelog)

## Install

### macOS app

Requires macOS 14 Sonoma or later. Download the `.dmg` from the
[latest release](https://github.com/megabyte0x/invoicegen/releases/latest), open
it, and drag InvoiceGen into Applications.

### CLI

Install with npm on macOS or Linux (Apple Silicon/ARM64 and x86-64):

```sh
npm install -g @megabyte0x/invoicegen
```

Or use Homebrew on macOS:

```sh
brew install megabyte0x/tap/invoicegen
```

Both install the `invoicegen` command. To build from a local checkout instead,
run `cargo install --locked --path .` and use `invoicegen-rs`.

## CLI quick start

Try sample data in a temporary store so you don't touch your own invoices:

```sh
demo=$(mktemp -d)
invoicegen --store "$demo/store.json" seed-sample
invoicegen --store "$demo/store.json" invoice list --format json
invoice="INV-$(date -u +%Y)-0001"
invoicegen --store "$demo/store.json" invoice render "$invoice" --output "$demo"
```

The PDF is saved as `$invoice.pdf` inside `$demo`. Names and notes can be in any language that a
font on your computer has letters for. If one is missing, such as on a bare Linux server, the CLI
names the letters and writes no file.
See `invoicegen --help` and the [CLI guide](https://invoicegen.megabyte.sh/cli)
for more commands.

## Data and backups

On macOS the app and CLI default to `~/Documents/InvoiceGen/store.json`. If
that file is missing, InvoiceGen can migrate the legacy store from
`~/Library/Application Support/InvoiceGen/store.json` without deleting it.
On Linux the CLI defaults to `~/.local/share/invoicegen-app/store.json`, or
`$XDG_DATA_HOME/invoicegen-app/store.json` when `XDG_DATA_HOME` is set.

Run `invoicegen store path` to see the CLI's active store. Set
`INVOICEGEN_APP_STORE` to override the default for either client, or pass
`--store PATH` to the CLI for a single command.

Use Export Backup and Restore Backup in the app's Settings, or run
`invoicegen store export PATH` and `invoicegen store restore PATH --force`.
Restoring replaces the active store. See the
[backup and restore guide](https://invoicegen.megabyte.sh/docs/backup-restore).

## Development

| Component | Run from the repo root | Verify |
| --- | --- | --- |
| macOS app (Swift, macOS only) | `./script/build_and_run.sh` | `swift test` |
| Rust CLI | `cargo run -- --help` | `cargo fmt --check`, `cargo clippy --all-targets`, then `cargo test --locked` |
| Website (Node.js 22.13+, pnpm) | `pnpm install --frozen-lockfile`, then `pnpm dev` | `pnpm typecheck`, `pnpm build:site`, then `pnpm test:site-seo` |

The website builds to `dist/site`. To refresh the product preview, replace
`site/source-assets/invoicegen-preview.png` and run `pnpm generate:site-preview`.

The code follows [TigerStyle](https://tigerstyle.dev). [How it applies
here](docs/TIGER_STYLE.md) lists each rule and the ones that are left out.

See the [release guide](docs/releases.md) for DMG packaging, signing, and CLI
publishing. The project is licensed under [Apache 2.0](LICENSE).
