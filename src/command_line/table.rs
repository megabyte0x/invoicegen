//! Every command, option and argument. Their names are a contract with people's scripts.

use super::{CommandSpec, OptionSpec, PositionalSpec, ValueSpec};
use crate::limits::COMMAND_DEPTH_MAX;
use crate::output::OutputFormat;

const STATUSES: &[&str] = &["draft", "sent", "paid", "overdue", "void"];
const KINDS: &[&str] = &["bank-details", "cryptocurrency"];
const SHELLS: &[&str] = &["bash", "zsh", "fish"];

pub const FORMAT: OptionSpec = choice(
    "format",
    "FORMAT",
    &OutputFormat::NAMES,
    "Output format for commands that support structured output",
);
const FORCE: OptionSpec = flag("force", "Confirm a destructive operation");
const REVERSE: OptionSpec = flag("reverse", "Reverse the sort order");
const QUERY: OptionSpec = option("query", "TEXT", "Show only entries that contain this text");

const ID: PositionalSpec = positional("id", "Identifier, as shown by list");
const INVOICE: PositionalSpec = positional("id-or-number", "Invoice identifier or number");
const ITEM: PositionalSpec = positional("item-id", "Line item identifier");
const PAYMENT_DETAIL: PositionalSpec = positional("payment-detail-id", "Payment detail identifier");

pub static ROOT: CommandSpec = CommandSpec {
    options: &[
        option("store", "PATH", "Use this store file"),
        option("config", "PATH", "Use this config file"),
    ],
    subcommands: &[
        COMPLETION,
        CONFIG,
        STORE,
        SEED_SAMPLE,
        SUMMARY,
        PROFILE,
        CLIENT,
        PROJECT,
        PAYMENT_DETAILS,
        INVOICES,
    ],
    examples: &[
        "--store /tmp/invoicegen-store.json seed-sample --force",
        "--store /tmp/invoicegen-store.json invoice list --status overdue --format json",
        "config set --store ~/invoices/store.json --default-output json",
    ],
    ..command("", "Local-first invoice generation CLI for InvoiceGen")
};

const COMPLETION: CommandSpec = CommandSpec {
    positionals: &[PositionalSpec {
        value: ValueSpec { name: "shell", choices: SHELLS },
        help: "Shell to generate the script for",
    }],
    ..command("completion", "Generate shell completion scripts")
};

const CONFIG: CommandSpec = CommandSpec {
    subcommands: &[
        command("path", "Show where the config file is"),
        command("show", "Show the defaults"),
        CommandSpec {
            options: &[
                option("store", "PATH", "Store file to use when --store is not given"),
                choice(
                    "default-output",
                    "FORMAT",
                    &OutputFormat::NAMES,
                    "Output format to use when --format is not given",
                ),
                choice("output", "FORMAT", &OutputFormat::NAMES, "Same as --default-output"),
            ],
            ..command("set", "Change the defaults")
        },
    ],
    examples: &[
        "config show --format json",
        "config set --store ~/invoices/store.json --default-output json",
    ],
    ..command("config", "Inspect or update CLI defaults")
};

const STORE: CommandSpec = CommandSpec {
    subcommands: &[
        command("path", "Show where the store file is"),
        CommandSpec {
            positionals: &[positional("path", "File to write the copy to")],
            ..command("export", "Write a copy of the store")
        },
        CommandSpec {
            positionals: &[positional("path", "File that export wrote")],
            options: &[FORCE],
            ..command("restore", "Replace the store with a copy")
        },
    ],
    examples: &[
        "store path",
        "store path --format json",
        "store export ./store-backup.json",
        "store restore ./store-backup.json --force",
    ],
    ..command("store", "Inspect, export, or restore the local store")
};

const SEED_SAMPLE: CommandSpec =
    CommandSpec { options: &[FORCE], ..command("seed-sample", "Seed sample data") };

const SUMMARY: CommandSpec = CommandSpec {
    examples: &["summary", "summary --format json"],
    ..command("summary", "Show invoice totals")
};

const PROFILE: CommandSpec = CommandSpec {
    subcommands: &[
        command("show", "Show the business profile"),
        CommandSpec {
            options: &[
                option("name", "TEXT", "Name of the business"),
                option("email", "TEXT", "Email address"),
                option("address", "TEXT", "Postal address"),
                option("tax-id", "TEXT", "Tax identifier"),
                option("currency", "CODE", "Currency of new invoices, such as USD"),
                option("terms-days", "N", "Days to pay a new invoice, 0 to 120"),
            ],
            ..command("set", "Change the business profile")
        },
    ],
    examples: &["profile show --format json", "profile set --name \"Acme Studio\" --currency USD"],
    ..command("profile", "Manage the business profile")
};

const CLIENT: CommandSpec = CommandSpec {
    subcommands: &[
        CommandSpec {
            options: &[
                QUERY,
                option("sort", "FIELD", "Sort by name, id, email or company"),
                REVERSE,
            ],
            ..command("list", "List clients")
        },
        CommandSpec { options: CLIENT_FIELDS, ..command("add", "Add a client") },
        CommandSpec {
            options: CLIENT_FIELDS,
            positionals: &[ID],
            ..command("update", "Change a client")
        },
        CommandSpec {
            options: &[FORCE],
            positionals: &[ID],
            ..command("delete", "Delete a client")
        },
    ],
    examples: &[
        "client list --query acme --format csv",
        "client add --name \"Acme Co\" --email billing@acme.example",
        "client delete CLIENT_ID --force",
    ],
    ..command("client", "Manage clients")
};

const CLIENT_FIELDS: &[OptionSpec] = &[
    option("name", "TEXT", "Name of the client"),
    option("company", "TEXT", "Company"),
    option("email", "TEXT", "Email address"),
    option("address", "TEXT", "Postal address"),
    option("notes", "TEXT", "Notes for yourself"),
];

const PROJECT: CommandSpec = CommandSpec {
    subcommands: &[
        CommandSpec {
            options: &[
                QUERY,
                option("client", "ID|none", "Show only projects of this client"),
                option("sort", "FIELD", "Sort by name, id or rate"),
                REVERSE,
            ],
            ..command("list", "List projects")
        },
        CommandSpec { options: PROJECT_FIELDS, ..command("add", "Add a project") },
        CommandSpec {
            options: PROJECT_FIELDS,
            positionals: &[ID],
            ..command("update", "Change a project")
        },
        CommandSpec {
            options: &[FORCE],
            positionals: &[ID],
            ..command("delete", "Delete a project")
        },
    ],
    examples: &[
        "project list --client CLIENT_ID --format json",
        "project add --name Launch --client CLIENT_ID --rate 125.00",
        "project delete PROJECT_ID --force",
    ],
    ..command("project", "Manage projects")
};

const PROJECT_FIELDS: &[OptionSpec] = &[
    option("name", "TEXT", "Name of the project"),
    option("client", "ID|none", "Client that the project is for"),
    option("summary", "TEXT", "What the project is about"),
    option("rate", "AMOUNT", "Hourly rate, such as 125.00"),
    option("currency", "CODE", "Currency of the rate, such as USD"),
];

const PAYMENT_DETAILS: CommandSpec = CommandSpec {
    subcommands: &[
        CommandSpec { options: &[QUERY], ..command("list", "List payment details") },
        CommandSpec { options: PAYMENT_DETAIL_FIELDS, ..command("add", "Add a payment detail") },
        CommandSpec {
            options: PAYMENT_DETAIL_FIELDS,
            positionals: &[ID],
            ..command("update", "Change a payment detail")
        },
        CommandSpec {
            options: &[FORCE],
            positionals: &[ID],
            ..command("delete", "Delete a payment detail")
        },
    ],
    examples: &[
        "payment-detail list --query bank",
        "payment-detail add --kind bank-details --label \"Primary bank\" --detail \"Account: 123\"",
        "payment-detail delete PAYMENT_DETAIL_ID --force",
    ],
    ..command("payment-detail", "Manage payment acceptance details")
};

const PAYMENT_DETAIL_FIELDS: &[OptionSpec] = &[
    choice("kind", "bank-details|cryptocurrency", KINDS, "How the client pays"),
    option("label", "TEXT", "Name of the account or wallet"),
    option("details", "TEXT", "All the details as one text"),
    OptionSpec {
        is_repeatable: true,
        ..option("detail", "LINE", "One line of the details, can be given several times")
    },
];

const INVOICES: CommandSpec = CommandSpec {
    subcommands: &[
        CommandSpec {
            options: &[option("now", "YYYY-MM-DD", "Generate as if it were this day")],
            ..command("generate-due", "Generate due automatic invoice copies")
        },
        CommandSpec {
            options: &[
                choice("status", "STATUS", STATUSES, "Show only invoices with this status"),
                option("client", "ID|none", "Show only invoices of this client"),
                QUERY,
                option(
                    "sort",
                    "FIELD",
                    "Sort by issue-date, id, number, due-date, balance or status",
                ),
                REVERSE,
            ],
            ..command("list", "List invoices")
        },
        INVOICE_ADD,
        CommandSpec {
            options: INVOICE_FIELDS,
            positionals: &[INVOICE],
            ..command("update", "Change an invoice")
        },
        CommandSpec {
            options: &[FORCE],
            positionals: &[INVOICE],
            ..command("delete", "Delete an invoice")
        },
        CommandSpec {
            options: ITEM_FIELDS,
            positionals: &[INVOICE],
            ..command("add-item", "Add a line item")
        },
        CommandSpec {
            options: ITEM_FIELDS,
            positionals: &[INVOICE, ITEM],
            ..command("update-item", "Change a line item")
        },
        CommandSpec {
            options: &[FORCE],
            positionals: &[INVOICE, ITEM],
            ..command("delete-item", "Delete a line item")
        },
        CommandSpec { positionals: &[INVOICE], ..command("mark-sent", "Mark an invoice as sent") },
        INVOICE_MARK_PAID,
        CommandSpec {
            positionals: &[INVOICE],
            ..command("mark-unpaid", "Remove the payments of an invoice")
        },
        CommandSpec {
            positionals: &[
                INVOICE,
                PositionalSpec {
                    value: ValueSpec { name: "status", choices: STATUSES },
                    help: "New status",
                },
            ],
            ..command("set-status", "Set the status of an invoice")
        },
        CommandSpec {
            positionals: &[INVOICE, PAYMENT_DETAIL],
            ..command("accept-payment", "Show a payment detail on an invoice")
        },
        CommandSpec {
            positionals: &[INVOICE, PAYMENT_DETAIL],
            ..command("detach-payment", "Take a payment detail off an invoice")
        },
        CommandSpec {
            options: &[option("output", "PATH", "Write a PDF to this file or directory")],
            positionals: &[INVOICE],
            ..command("render", "Print an invoice as text, or write it as a PDF")
        },
    ],
    examples: &[
        "invoice list [--status STATUS]",
        "invoice list --status overdue --format json",
        "invoice add --auto-generate --auto-interval-days 30",
        "invoice generate-due",
        "invoice render INV-2026-0001 --output ./exports",
    ],
    ..command("invoice", "Manage invoices")
};

const INVOICE_ADD: CommandSpec = CommandSpec {
    options: &{
        // The fields of an invoice, and one flag that only makes sense for a new one.
        let mut options = [NO_DEFAULT_ITEM; INVOICE_FIELDS_COUNT + 1];
        let mut index = 0;
        while index < INVOICE_FIELDS_COUNT {
            options[index] = INVOICE_FIELDS_ARRAY[index];
            index += 1;
        }
        options
    },
    ..command("add", "Add an invoice")
};
const NO_DEFAULT_ITEM: OptionSpec = flag("no-default-item", "Start without a line item");

const INVOICE_FIELDS: &[OptionSpec] = &INVOICE_FIELDS_ARRAY;
const INVOICE_FIELDS_COUNT: usize = 13;
const INVOICE_FIELDS_ARRAY: [OptionSpec; INVOICE_FIELDS_COUNT] = [
    option("number", "TEXT", "Invoice number"),
    option("client", "ID|none", "Client to bill"),
    option("project", "ID|none", "Project that the invoice is for"),
    option("issue-date", "YYYY-MM-DD", "Date of the invoice"),
    option("due-date", "YYYY-MM-DD", "Date by which to pay"),
    option("currency", "CODE", "Currency, such as USD"),
    option("notes", "TEXT", "Notes on the invoice"),
    option("terms", "TEXT", "Payment terms on the invoice"),
    choice("status", "STATUS", STATUSES, "Status of the invoice"),
    flag("auto-generate", "Repeat this invoice"),
    flag("disable-auto-generate", "Stop repeating this invoice"),
    option("auto-interval-days", "DAYS", "Days between copies, 1 to 3650"),
    option("next-generation-date", "YYYY-MM-DD", "Date of the next copy"),
];

const INVOICE_MARK_PAID: CommandSpec = CommandSpec {
    options: &[
        option("amount", "AMOUNT", "Amount paid, the whole balance if not given"),
        option("reference", "TEXT", "Reference of the payment"),
        option("notes", "TEXT", "Notes about the payment"),
    ],
    positionals: &[INVOICE],
    ..command("mark-paid", "Record a payment")
};

const ITEM_FIELDS: &[OptionSpec] = &[
    option("title", "TEXT", "What was delivered"),
    option("details", "TEXT", "More about it"),
    option("tax-code", "CODE", "Tax code, such as an HSN or SAC code"),
    option("quantity", "N", "Quantity"),
    option("unit-price", "AMOUNT", "Price of one, such as 100.00"),
    option("tax-rate", "N", "Tax rate in percent, 0 to 100"),
];

const fn command(name: &'static str, about: &'static str) -> CommandSpec {
    CommandSpec { name, about, examples: &[], options: &[], positionals: &[], subcommands: &[] }
}

const fn option(name: &'static str, value: &'static str, help: &'static str) -> OptionSpec {
    choice(name, value, &[], help)
}

const fn choice(
    name: &'static str,
    value: &'static str,
    choices: &'static [&'static str],
    help: &'static str,
) -> OptionSpec {
    let value = Some(ValueSpec { name: value, choices });
    OptionSpec { name, value, help, is_repeatable: false }
}

const fn flag(name: &'static str, help: &'static str) -> OptionSpec {
    OptionSpec { name, value: None, help, is_repeatable: false }
}

const fn positional(name: &'static str, help: &'static str) -> PositionalSpec {
    PositionalSpec { value: ValueSpec { name, choices: &[] }, help }
}

const _: () = assert!(COMMAND_DEPTH_MAX == 2);

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeSet;

    /// The parser, the help and the completions rely on the shape of the table.
    #[test]
    fn the_table_is_well_formed() {
        let commands = ROOT.subcommands.iter().flat_map(|group| {
            assert!(group.subcommands.iter().all(|command| !command.is_group()), "two levels");
            std::iter::once(group).chain(group.subcommands)
        });
        for command in commands.chain(std::iter::once(&ROOT)) {
            assert!(!command.about.is_empty(), "{}", command.name);
            assert!(command.subcommand("help").is_none(), "the parser adds help");
            assert!(!command.is_group() || command.positionals.is_empty());

            let names: Vec<&str> = command.options_all().map(|option| option.name).collect();
            let unique: BTreeSet<&&str> = names.iter().collect();
            assert_eq!(unique.len(), names.len(), "{} repeats an option", command.name);
            assert!(!names.contains(&"help") && !names.contains(&"version"));
            for option in command.options_all() {
                assert!(!option.name.starts_with('-') && !option.help.is_empty());
                assert!(!option.help.contains(['\'', ':', '[', ']']), "safe in shell scripts");
            }
            assert!(!command.about.contains(['\'', ':', '[', ']']), "safe in shell scripts");
        }
    }
}
