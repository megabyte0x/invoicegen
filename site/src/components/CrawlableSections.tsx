import type { ReactElement } from 'react';

/**
 * The sections that say in plain text what InvoiceGen is, for search engines and assistants. Their
 * wording is checked by script/verify_site_seo.mjs.
 */

const resourceLinks = [
    {
        term: 'CLI',
        href: '/cli',
        label: 'Rust invoice CLI workflows',
    },
    {
        term: 'Privacy',
        href: '/privacy',
        label: 'Privacy-first invoice generation',
    },
    {
        term: 'Guide',
        href: '/docs/local-first-invoicing',
        label: 'Local-first invoicing guide',
    },
    {
        term: 'Backup',
        href: '/docs/backup-restore',
        label: 'Backup and restore invoices',
    },
    {
        term: 'Open source',
        href: '/open-source-invoice-generator',
        label: 'Open-source invoice generator',
    },
    {
        term: 'Alternative',
        href: '/alternatives/manta',
        label: 'Manta alternative for Mac invoicing',
    },
    {
        term: 'Invoice Ninja',
        href: '/alternatives/invoice-ninja',
        label: 'Invoice Ninja alternative for Mac freelancers',
    },
    {
        term: 'Offline Mac',
        href: '/offline-invoice-generator-mac',
        label: 'Offline invoice generator for Mac',
    },
    {
        term: 'Launch kit',
        href: '/launch-kit',
        label: 'InvoiceGen launch and directory assets',
    },
] as const;

export function DefinitionSection(): ReactElement {
    return (
        <section className="overview-section" aria-labelledby="what-is-invoicegen">
            <div className="overview-copy">
                <p className="section-label">Definition</p>
                <h2 id="what-is-invoicegen">What is InvoiceGen?</h2>
                <p>
                    InvoiceGen is a local-first invoicing workspace for macOS that combines a native
                    Swift app with a Rust command-line interface. It is designed for freelancers,
                    consultants, and small teams who want to manage clients, projects, invoice line
                    items, due dates, payment details, taxes, notes, backups, and PDF-ready invoice
                    exports without creating a cloud account or storing billing data on a hosted
                    service. The macOS app and CLI use the same local store format, so users and AI
                    agents can inspect, create, list, render, export, and restore invoice data
                    through scripts while preserving compatibility with the desktop app. InvoiceGen
                    is open source under the Apache 2.0 license, targets macOS 14 Sonoma or newer,
                    and publishes its source, releases, and agent workflow at
                    github.com/megabyte0x/invoicegen and invoicegen.megabyte.sh/SKILL.md. This
                    combination differentiates it from browser-only invoice generators and cloud
                    accounting tools by emphasizing privacy, local ownership, and scriptable
                    workflows.
                </p>
            </div>
            <dl className="fact-list" aria-label="InvoiceGen citation facts">
                <div>
                    <dt>Cloud</dt>
                    <dd>No account or hosted invoice store required</dd>
                </div>
                <div>
                    <dt>CLI</dt>
                    <dd>Script invoice, client, project, render, export, and restore workflows</dd>
                </div>
                <div>
                    <dt>Source</dt>
                    <dd>github.com/megabyte0x/invoicegen</dd>
                </div>
                <div>
                    <dt>Agent skill</dt>
                    <dd>invoicegen.megabyte.sh/SKILL.md</dd>
                </div>
            </dl>
        </section>
    );
}

export function ResourcesSection(): ReactElement {
    return (
        <section className="overview-section" id="resources" aria-labelledby="resources-title">
            <div className="overview-copy">
                <p className="section-label">Resources</p>
                <h2 id="resources-title">Indexable guides for local-first invoice generation.</h2>
                <p>
                    InvoiceGen publishes focused resources for Rust invoice CLI workflows,
                    privacy-first invoice generation, local-first invoicing, invoice backup and
                    restore, open-source invoice generator positioning, Manta and Invoice Ninja
                    alternative submissions, offline Mac invoice searches, launch-directory assets,
                    and release notes. These pages give reviewers, directories, and community posts
                    specific URLs to cite instead of pointing every backlink at the homepage.
                </p>
            </div>
            <dl className="fact-list" aria-label="InvoiceGen resource pages">
                {resourceLinks.map((resource) => (
                    <div key={resource.href}>
                        <dt>{resource.term}</dt>
                        <dd>
                            <a href={resource.href}>{resource.label}</a>
                        </dd>
                    </div>
                ))}
            </dl>
        </section>
    );
}
