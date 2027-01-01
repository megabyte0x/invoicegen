# TigerStyle in InvoiceGen

InvoiceGen follows [TigerStyle](https://tigerstyle.dev), the engineering style of the TigerBeetle
database. The [original document](https://github.com/tigerbeetle/tigerbeetle/blob/main/docs/TIGER_STYLE.md)
gives the reasons. This page says how each rule applies here, because a Mac app and a website are
not a database, and it lists every rule that is not followed and why.

The goals, in order: safety, performance, developer experience. For InvoiceGen safety means one
thing above all: **nobody loses an invoice, and no amount is ever wrong without the person being
told.**

## The line between an error and an assertion

This is the rule that matters most here, so it comes first.

- **Data from outside is an operating error.** The store file, the config file, command line
  arguments, text typed in the app, a restored backup, the clock and the file system can all be
  wrong while the program is right. Report these in a sentence that says what is wrong and, where
  possible, what to do. Never crash on them, and never replace them with a default in silence.
- **Everything after validation is ours.** A broken invariant past that point is a programmer
  error. Assert it. Crashing there is right, because the alternative is to write a wrong invoice
  to disk.

Assertions stay on in release builds: `assert!` in Rust and `precondition` in Swift. `debug_assert!`
and Swift's `assert` are for checks that cost more than the work they guard.

Money is an integer count of minor units (cents). Arithmetic on it is checked, and an overflow
gives an error, not a wrapped or rounded number.

## Rules, and where they apply

| Rule | Command line tool (Rust) | Mac app (Swift) | Website and scripts |
| --- | --- | --- | --- |
| Assert arguments, results and invariants | Yes | Yes, in `InvoiceCore` and the app's own logic | In build scripts |
| Pair assertions: check on both sides of a boundary | A store is decoded again and compared before it replaces the old one | Same | The site check reads the built pages |
| Assert constants at compile time | Yes | In tests, Swift has no compile-time assertion | No |
| No recursion | Yes, JSON uses an explicit stack | Yes | Yes |
| A limit on everything | Yes, see `src/limits.rs` | Same limits, see `Limits.swift` | Fetches time out, walks are bounded |
| Fixed-width integers | Yes, `usize` only to index a slice | Stored numbers are `Int64` | Not available |
| Functions of at most 70 lines | Yes | Yes, view bodies included | Yes, components included |
| Lines of at most 100 columns | Yes | Yes | Yes, code. HTML pages and CSS are exempt |
| 4 spaces of indentation | Yes | Yes | Yes |
| All errors handled | Yes | Yes | Yes |
| Strictest compiler settings | Warnings are errors | Warnings are errors in CI | TypeScript `strict` |
| No dependencies | One, `pdfc`, see below | None beyond Apple's frameworks | See below |
| Units and qualifiers last in names | Yes: `interval_days_max` | Yes: `intervalDaysMax` | Yes |
| No abbreviations | Yes | Yes | Yes |

`cargo test --test tidy` checks the rules that a machine can check, across every language in the
repository. It runs with the other tests, so a violation fails the build.

## Rules that are not followed

- **No allocation after startup.** This rule gives a server predictable latency and no
  use-after-free. The command line tool runs for milliseconds and exits, SwiftUI allocates on every
  frame, and the website is static. Safe Rust, Swift and JavaScript already rule out use-after-free.
  In its place, everything that grows has a limit.
- **Zero dependencies, for the command line tool.** It has one,
  [`pdfc`](https://github.com/megabyte0x/pdf-common), which writes the PDF. Our own writer knew only
  the letters of English, so a client named Zoë or Łódź got an invoice with the name garbled. Fonts,
  their subsets and the scripts of other languages are too much to keep a second copy of here.
  `pdfc` comes from the same author, follows TigerStyle and brings no package from anyone else.
  `cargo test --test tidy` fails when one appears. The version is exact, and its notices are in
  `THIRD-PARTY-NOTICES`.
- **Zero dependencies, for the website.** The Mac app has none. The
  website keeps React, Vite, TypeScript and Vercel Analytics, at exact versions and with a lock
  file. They build static pages and never touch anyone's invoices. `sharp` resizes the preview
  images when someone runs that script by hand.
- **`snake_case` everywhere.** Rust uses it. Swift and TypeScript use `camelCase`, because their
  standard libraries do, and one file with two conventions is harder to read than either.
- **`InvoiceBook`-style files are not renamed.** Swift files keep the name of the type they hold,
  which is what Xcode and Swift programmers expect.
- **Two assertions per function on average.** We are well below it: about one assertion for every
  three functions, in the command line tool and in `InvoiceCore` alike. Most functions here either
  check data from outside, which has to end in an error message, or have nothing left to assert
  because the type already says it. The assertions are where a wrong value could reach a file or a
  person: before a save, around arithmetic with money, and in the PDF.
- **Tools in one language.** The three scripts that build and sign the Mac app stay in Bash, because
  they are lists of command line calls, and one draws the picture behind the disk image in Swift.
  The others are JavaScript.
- **Fuzzing in the test run.** The port was compared with version 0.2.1 by giving both the same
  random commands, about 69,000 of them. That comparison needs the old program, so it is not part of
  the tests that stay.
- **Named-argument structs in place of positional arguments.** Swift has argument labels, so it
  needs none. Rust uses an options struct when two arguments of the same type could be swapped.
- **Not reacting directly to events.** SwiftUI and React call our code when something happens. The
  handlers stay small and hand over to one model that owns the state.

## Naming

Say what the thing is, then qualify it, with the unit and then the bound last:
`payment_terms_days_max`, not `max_payment_terms`. Stored JSON keys, command names, option names and
output columns are a contract with people's files and scripts. They never change for style.

## Comments and commits

Comments are sentences that say why. Commit messages say what was wrong before and why this is the
answer. The history is read more often than the pull request.
