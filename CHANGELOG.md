# Changelog

What changed for the people who use InvoiceGen, newest first. Versions before 0.3.0 are on the
[releases page](https://github.com/megabyte0x/invoicegen/releases).

## 0.4.0 - 2027-01-01

PDFs from the command line tool now keep the letters of names, and they look like an invoice. The
Mac app is the same as in 0.3.0.

- Names and notes keep their letters: Zoë, Łódź, Nguyễn, 東京, €. Before, anything but plain English
  was garbled in the PDF.
- The PDF has a proper page, like the one from the Mac app: a table of items, the amounts right below
  it, and page numbers.
- If no font on your computer has a letter, you get an error that names it and no PDF. This also
  happens with most emoji, and with Tamil, Telugu and a few other scripts that are not supported yet.
  On a Linux server without fonts, install one such as Noto Sans.

Your invoices, backups and all other output are as before. PDFs are now written with
[pdfc](https://github.com/megabyte0x/pdf-common).

## 0.3.0 - 2026-12-31

This release is about not losing invoices. The app, the command line tool and the website were
rewritten part by part to follow [TigerStyle](https://tigerstyle.dev), and that turned up a number
of old bugs. Your invoices, backups, commands, output formats and PDFs work as before.

### Mac app and command line tool

- A store file that cannot be read no longer replaces your last good backup. When you restore over
  it, the unreadable file is kept next to it as `store.json.unreadable`.
- Every save is read back and compared before it replaces the old file.
- A store that was made by a newer version of InvoiceGen is refused, so an older version cannot drop
  what it does not know. Files over 256 MB are refused too.
- A store that is a link to another place, such as a synced folder, stays a link.
- The next invoice number no longer repeats one that differs only in case or spaces.

### Mac app

- Changes that the command line tool makes while the app is open are no longer overwritten.
- Exporting a backup as `Store.json` into the store's own folder no longer deletes the store.
- The app no longer crashes on a very large quantity or invoice number, on an automatic invoice
  dated centuries away, or on payment details with the same ID.
- When an automatic invoice cannot be saved, the app tries again after an hour. Before, it tried
  without a pause.

### Command line tool

- Dates that do not exist, such as 2026-02-31, are refused. They made a store that the Mac app could
  not open. If a script of yours passes one, it now gets an error.
- A field of the wrong type in the store gives an error that names it. Before, it was read as zero
  or as empty.
- A damaged store, a closed pipe or an unusual file name gives an error message and not a crash.
- An automatic invoice with a next date that cannot be read gives an error. Before, every run made
  24 copies.
- `invoice add --client none` now makes an invoice without a client.
- `--name=value` works, and so does `--format json` before `--store`.
- Every command and option has a description in `--help`, and an error names what is missing or
  which values are possible.
- Shell completions also work for the name `invoicegen`.
- The tool no longer uses any outside packages.

### Website

- The home page opens in browsers that block storage. Before, it stayed blank.
- The download button on the home page never leads to a file that is not published yet.
- All packages are up to date, which closes 14 known security findings in the tools that build the
  site.
