import type { ReactElement } from 'react';

/**
 * The sections that say in plain text what InvoiceGen is, for search engines and assistants. Their
 * wording is checked by script/verify_site_seo.mjs.
 */

const resourceLinks = [
    {
        href: '/cli',
        label: 'Rust invoice CLI workflows',
    },
    {
        href: '/privacy',
        label: 'Privacy-first invoice generation',
    },
    {
        href: '/docs/local-first-invoicing',
        label: 'Local-first invoicing guide',
    },
    {
        href: '/docs/backup-restore',
        label: 'Backup and restore invoices',
    },
    {
        href: '/open-source-invoice-generator',
        label: 'Open-source invoice generator',
    },
    {
        href: '/alternatives/manta',
        label: 'Manta alternative for Mac invoicing',
    },
    {
        href: '/alternatives/invoice-ninja',
        label: 'Invoice Ninja alternative for Mac freelancers',
    },
    {
        href: '/offline-invoice-generator-mac',
        label: 'Offline invoice generator for Mac',
    },
    {
        href: '/launch-kit',
        label: 'InvoiceGen launch and directory assets',
    },
] as const;

export function DefinitionSection(): ReactElement {
    return (
        <section className="reference" aria-labelledby="what-is-invoicegen">
            <h2 id="what-is-invoicegen">What is InvoiceGen?</h2>
            <p>
                InvoiceGen is a local-first invoicing workspace for macOS that combines a native
                Swift app with a Rust command-line interface. It is designed for freelancers,
                consultants, and small teams who want to manage clients, projects, invoice line
                items, due dates, payment details, taxes, notes, backups, and PDF-ready invoice
                exports without creating a cloud account or storing billing data on a hosted
                service. The macOS app and CLI use the same local store format, so users and AI
                agents can inspect, create, list, render, export, and restore invoice data through
                scripts while preserving compatibility with the desktop app. InvoiceGen is open
                source under the Apache 2.0 license, targets macOS 14 Sonoma or newer, and publishes
                its source, releases, and agent workflow at github.com/megabyte0x/invoicegen and
                invoicegen.megabyte.sh/SKILL.md. This combination differentiates it from
                browser-only invoice generators and cloud accounting tools by emphasizing privacy,
                local ownership, and scriptable workflows.
            </p>
        </section>
    );
}

export function ResourcesSection(): ReactElement {
    return (
        <section className="reference" id="resources" aria-labelledby="resources-title">
            <h2 id="resources-title">Guides for local-first invoice generation</h2>
            <ul className="guide-list">
                {resourceLinks.map((resource) => (
                    <li key={resource.href}>
                        <a href={resource.href}>{resource.label}</a>
                    </li>
                ))}
            </ul>
        </section>
    );
}
