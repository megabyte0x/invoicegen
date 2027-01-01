---
name: invoicegen
description: Use when working in the InvoiceGen repository on the Rust CLI, the shared InvoiceGen store.json format, invoice/client/project/payment-detail workflows, or when an agent needs to inspect, test, document, or operate the invoicegen-rs command-line tool that mirrors the macOS app.
---

# InvoiceGen CLI

Run every command from the root of the repository.

## Core Rule

Treat the Swift app and Rust CLI as two clients for the same local-first invoice store. Preserve compatibility with the Swift `InvoiceCore` models and the versioned JSON document at `store.json`.

## Files To Inspect

- Rust CLI entrypoint: `src/main.rs`
- Every command and option, as one table: `src/command_line/table.rs`
- What each command does: `src/commands/`
- Invoices, clients, projects, validation and automatic invoices: `src/book/`
- Invoice text and PDF: `src/render/`. The PDF is written with [`pdfc`](https://github.com/megabyte0x/pdf-common)
- Reading and writing the store: `src/store/`
- JSON, money and dates: `src/json.rs`, `src/money.rs`, `src/calendar.rs`
- Limits, the same as in the Mac app: `src/limits.rs` and `Sources/InvoiceCore/Limits.swift`
- Tests: `RustTests/rust_cli_contract.rs`, `RustTests/store_safety.rs`, `RustTests/invoice_pdf.rs`, `RustTests/completion.rs`, `RustTests/tidy.rs`
- Code style: `docs/TIGER_STYLE.md`
- npm package metadata and wrapper: `npm/`
- CLI release scripts: `script/build_cli_release.mjs`, `script/stage_npm_packages.mjs`, `script/render_homebrew_formula.mjs`, `script/verify_cli_packaging.mjs`
- Homebrew formula template: `Formula/invoicegen.rb`
- Release workflows: `.github/workflows/publish.yml` for the CLI and `.github/workflows/release.yml` for the Mac app
- Swift source of truth: `Sources/InvoiceCore/`

## How To Use The CLI

If the CLI has already been published, install and use it through a package manager:

```sh
npm install -g @megabyte0x/invoicegen
invoicegen --help
```

Or with Homebrew:

```sh
brew tap megabyte0x/tap
brew install invoicegen
invoicegen --help
```

Prefer the installed `invoicegen` command when verifying the published user experience. Use `cargo run` for repo-local development, debugging, or unpublished changes.

Run from the repo root:

```sh
cargo run -- --help
cargo run -- invoice --help
cargo run -- completion zsh
```

Use `--store PATH` for experiments so agent work does not mutate the user's real app data:

```sh
cargo run -- --store /tmp/invoicegen-store.json seed-sample --force
cargo run -- --store /tmp/invoicegen-store.json summary
cargo run -- --store /tmp/invoicegen-store.json invoice list --status overdue --format json
cargo run -- --store /tmp/invoicegen-store.json invoice generate-due
cargo run -- --store /tmp/invoicegen-store.json invoice render INV-2026-0001
cargo run -- --store /tmp/invoicegen-store.json store export /tmp/invoicegen-backup.json
cargo run -- --store /tmp/invoicegen-store.json store restore /tmp/invoicegen-backup.json --force
```

When `--store` is omitted, the CLI honors `INVOICEGEN_APP_STORE`. If that environment variable is also unset, it uses the same default app store convention as the macOS app.

Parsing, help, error messages and shell completions all come from the one table in `src/command_line/table.rs`. Add a command or option there, and a test in `RustTests/rust_cli_contract.rs`.

List, show, summary, and config commands support `--format text|tsv|csv|json`. List commands support targeted filters such as `--query`, `--status`, `--client`, `--sort`, and `--reverse` where relevant.

CLI defaults can be stored separately from invoice data:

```sh
cargo run -- --config /tmp/invoicegen-config.json config set --store /tmp/invoicegen-store.json --default-output json
cargo run -- --config /tmp/invoicegen-config.json client list
cargo run -- config show --format json
```

## Common Workflows

Create and inspect sample data:

```sh
cargo run -- --store /tmp/invoicegen-store.json seed-sample --force
cargo run -- --store /tmp/invoicegen-store.json client list
cargo run -- --store /tmp/invoicegen-store.json project list
cargo run -- --store /tmp/invoicegen-store.json payment-detail list
cargo run -- --store /tmp/invoicegen-store.json invoice list
```

Create an invoice flow:

```sh
cargo run -- --store /tmp/invoicegen-store.json client add --name "Ada Lovelace" --email ada@example.com
cargo run -- --store /tmp/invoicegen-store.json project add --name "Launch" --client <client-id> --rate 125.00
cargo run -- --store /tmp/invoicegen-store.json payment-detail add --kind bank-details --label "Primary bank" --detail "Account: 123456789"
cargo run -- --store /tmp/invoicegen-store.json invoice add --number INV-2026-0001 --client <client-id> --project <project-id> --issue-date 2026-01-01 --due-date 2026-01-15 --currency USD --terms "Net 14."
cargo run -- --store /tmp/invoicegen-store.json invoice add-item INV-2026-0001 --title "Design implementation" --quantity 2 --unit-price 100.00 --tax-rate 10
cargo run -- --store /tmp/invoicegen-store.json invoice accept-payment INV-2026-0001 <payment-detail-id>
cargo run -- --store /tmp/invoicegen-store.json invoice render INV-2026-0001
```

Automatic invoice generation:

```sh
cargo run -- --store /tmp/invoicegen-store.json invoice update INV-2026-0001 --auto-generate --auto-interval-days 30 --next-generation-date 2026-02-01
cargo run -- --store /tmp/invoicegen-store.json invoice generate-due
cargo run -- --store /tmp/invoicegen-store.json invoice generate-due --now 2026-03-01 --format json
cargo run -- --store /tmp/invoicegen-store.json invoice update INV-2026-0001 --disable-auto-generate
```

The macOS app runs automatic generation while it is open and on save; the CLI is not a daemon, so `invoice generate-due` is the explicit command for cron jobs, launchd jobs, scripts, and manual catch-up. Generated invoices must match Swift behavior: draft status, copied client/project/line-items/notes/terms/payment acceptance details, no payments, `autoGeneration` disabled on generated copies, and the source invoice's `nextGenerationDate` advanced by `intervalDays`.

Payment and status commands:

```sh
cargo run -- --store /tmp/invoicegen-store.json invoice mark-sent INV-2026-0001
cargo run -- --store /tmp/invoicegen-store.json invoice mark-paid INV-2026-0001
cargo run -- --store /tmp/invoicegen-store.json invoice mark-unpaid INV-2026-0001
cargo run -- --store /tmp/invoicegen-store.json invoice set-status INV-2026-0001 void
```

Invoice commands accept either the invoice UUID or invoice number. Client, project, payment-detail, and line-item commands require UUIDs.

Destructive delete commands require `--force`; do not remove that guard when extending delete behavior.

## Store Safety

- Prefer `/tmp/...` stores while testing.
- Do not run `seed-sample --force` against the user's real app store unless explicitly asked.
- Keep backup behavior intact: saving over an existing store creates `store.json.bak`. A store that cannot be read never replaces the backup. It is kept as `store.json.unreadable` when a backup is restored over it.
- Stores with a `schemaVersion` that is newer than the program knows are refused, because saving one would drop what it cannot read.
- Use `store export PATH` and `store restore PATH --force` for explicit backup and recovery workflows.
- Keep shared validation intact so invalid invoice numbers, duplicate invoice numbers, invalid dates, invalid currency codes, non-positive quantities, negative prices, invalid tax rates, and overpayments cannot replace the store.
- Preserve legacy decoding behavior for stores missing v2 fields such as `paymentAcceptanceDetails`, `acceptedPaymentDetailIDs`, and `autoGeneration`.

## Compatibility Notes

- Money parsing and formatting must match `Sources/InvoiceCore/Money.swift`.
- Text invoice rendering must match `Sources/InvoiceCore/InvoiceTextRenderer.swift` closely enough for copied raw invoice text to remain compatible.
- Status refresh behavior must match Swift: paid invoices become `paid`; sent, paid, or overdue invoices can refresh to `sent` or `overdue`; void invoices stay void.
- Automatic invoice generation must match `Sources/InvoiceCore/`: `intervalDays` is clamped to `1...3650`, legacy `intervalSeconds` decodes to days, generated copies are appended with fresh IDs, and catch-up is capped at 24 generated copies per source invoice per run.
- The Rust CLI and the Mac app have no outside dependencies. Do not add one unless the user explicitly accepts that tradeoff.

## Verification

Run Rust verification after CLI changes:

```sh
cargo fmt --check
cargo clippy --all-targets --locked -- -D warnings
cargo test --locked
```

Run Swift verification when changes might affect shared behavior or compatibility:

```sh
swift test
```

If `swift test` fails because SwiftPM cannot write cache files outside the workspace sandbox, rerun it with the appropriate sandbox approval instead of treating that as a code failure.

## Publishing

Keep the root `package.json` private for the static website. The publishable npm CLI package lives at `npm/invoicegen` as `@megabyte0x/invoicegen` and exposes the `invoicegen` command. Platform-specific native packages live under `npm/invoicegen-*`.

Run packaging checks after changing npm/Homebrew/release files:

```sh
npm run test:cli-packaging
npm run build:cli-release
ALLOW_MISSING_CLI_BINARIES=1 npm run stage:npm-cli
```

Use strict `npm run stage:npm-cli` only when all platform binaries exist in `dist/cli/<rust-target>/bin/`; it should fail if a publishable native package would be missing its binary.

The release workflow expects this publishing setup:

- One version in every file: `pnpm set:version 1.2.3` sets it, and `CHANGELOG.md` needs a heading for it
- npm Trusted Publishers configured for `@megabyte0x/invoicegen` and each platform package with workflow filename `publish.yml`
- `HOMEBREW_TAP_TOKEN` for pushing `Formula/invoicegen.rb` to `megabyte0x/homebrew-tap`
