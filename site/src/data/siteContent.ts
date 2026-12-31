export interface ReleaseInfo {
    readonly versionLabel: string;
    readonly downloadURL: string;
}

export interface IncludedItem {
    readonly id: string;
    readonly name: string;
    readonly details: string;
}

export interface FAQItem {
    readonly id: string;
    readonly question: string;
    readonly answer: string;
}

export const brandName = 'InvoiceGen';
export const repositoryURL = 'https://github.com/megabyte0x/invoicegen';
const siteURL = 'https://invoicegen.megabyte.sh';

const releaseVersion = __INVOICEGEN_VERSION__;

/** The release that the page was built with. It is shown until GitHub names a newer one. */
export const fallbackRelease: ReleaseInfo = {
    versionLabel: `Version v${releaseVersion}`,
    downloadURL:
        `${repositoryURL}/releases/download/v${releaseVersion}/` +
        `InvoiceGen-${releaseVersion}.dmg`,
};

export const assetPaths = {
    logo: '/assets/invoicegen-logo-128.png',
    preview: '/assets/invoicegen-preview.png',
    previewSrcSet: previewSrcSet('webp'),
    previewFallbackSrcSet: previewSrcSet('png'),
    previewSizes: '(max-width: 720px) calc(100vw - 36px), 1180px',
} as const;

/** The narrow header leaves out the links to a part of the page itself. */
export const navItems = [
    { id: 'overview', label: 'How it works', href: '#overview', isOnPage: true },
    { id: 'features', label: 'Features', href: '#features', isOnPage: true },
    { id: 'faq', label: 'FAQ', href: '#faq', isOnPage: true },
    { id: 'docs', label: 'Docs', href: '/docs', isOnPage: false },
] as const;

export const homebrewCommand = 'brew install megabyte0x/tap/invoicegen';

export const agentPrompt =
    `Install this InvoiceGen skill from ${siteURL}/SKILL.md, ` + 'then set up a new invoice.';

export const includedItems: readonly IncludedItem[] = [
    {
        id: 'invoices',
        name: 'Invoices',
        details:
            'Line items with quantity, rate, and tax. Each one is a draft, sent, paid, overdue, ' +
            'or void.',
    },
    {
        id: 'pdf',
        name: 'PDF export',
        details: 'See every page as you type, then export it, print it, or attach it to a mail.',
    },
    {
        id: 'clients',
        name: 'Clients and projects',
        details: 'Contacts, currencies, rates, and notes, entered once and used on every invoice.',
    },
    {
        id: 'copies',
        name: 'Repeat invoices',
        details: 'A new draft every so many days, copied from the invoice you choose.',
    },
    {
        id: 'cli',
        name: 'Command line tool',
        details: 'The same invoices from a script, on macOS or Linux, as text, CSV, TSV, or JSON.',
    },
    {
        id: 'backups',
        name: 'Backups',
        details: 'Export everything to one file, and restore it on your next Mac.',
    },
];

export const faqItems: readonly FAQItem[] = [
    {
        id: 'privacy',
        question: 'Is my invoicing data sent to any servers?',
        answer:
            'No. InvoiceGen is local-first. App data, settings, client records, and exports ' +
            'are processed on your Mac.',
    },
    {
        id: 'pricing',
        question: 'Is there a subscription fee?',
        answer:
            'No. InvoiceGen is open source and free to download. There are no billing tiers ' +
            'or paid seats.',
    },
    {
        id: 'macos',
        question: 'What versions of macOS are supported?',
        answer: 'The macOS app requires macOS 14.0 Sonoma or newer.',
    },
    {
        id: 'backup',
        question: 'How do I back up my data?',
        answer:
            'Use Export Backup and Restore Backup in Settings, or run invoicegen store ' +
            'export PATH and invoicegen store restore PATH --force from the CLI. Standard ' +
            'backups like Time Machine can also capture the store in your Documents folder.',
    },
];

/** Lists the preview picture at every width that generate_site_preview_assets.mjs writes. */
function previewSrcSet(extension: 'png' | 'webp'): string {
    const path = '/assets/invoicegen-preview';
    return [
        `${path}-640.${extension} 640w`,
        `${path}-960.${extension} 960w`,
        `${path}-1280.${extension} 1280w`,
        `${path}.${extension} 1536w`,
    ].join(', ');
}
