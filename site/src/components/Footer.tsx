import type { ReactElement } from 'react';
import { assetPaths, brandName, repositoryURL } from '../data/siteContent';

const footerGroups = [
    {
        title: 'Product',
        links: [
            { href: '#features', label: 'Features' },
            { href: '#faq', label: 'FAQ' },
            { href: '/cli', label: 'CLI' },
            { href: '/privacy', label: 'Privacy' },
        ],
    },
    {
        title: 'Guides',
        links: [
            { href: '/docs', label: 'Documentation' },
            { href: '/docs/local-first-invoicing', label: 'Local-first guide' },
            { href: '/docs/backup-restore', label: 'Backup guide' },
            { href: '/launch-kit', label: 'Launch kit' },
            { href: '/changelog', label: 'Changelog' },
        ],
    },
    {
        title: 'Alternatives',
        links: [
            { href: '/alternatives/manta', label: 'Manta alternative' },
            { href: '/alternatives/invoice-ninja', label: 'Invoice Ninja alternative' },
            { href: '/offline-invoice-generator-mac', label: 'Offline Mac' },
            { href: '/open-source-invoice-generator', label: 'Open source' },
        ],
    },
] as const;

/** The static pages have the same footer, written out in site/public. */
export function Footer(): ReactElement {
    return (
        <footer className="site-footer">
            <div className="wrap">
                <div className="footer-grid">
                    <div className="footer-lede">
                        <a className="brand" href="#top">
                            <img src={assetPaths.logo} alt="" width="36" height="36" />
                            {brandName}
                        </a>
                        <p>Invoices for your Mac, kept on your Mac.</p>
                    </div>
                    {footerGroups.map((group) => (
                        <nav key={group.title} aria-label={group.title}>
                            <p className="footer-title">{group.title}</p>
                            <ul className="footer-links">
                                {group.links.map((link) => (
                                    <li key={link.href}>
                                        <a href={link.href}>{link.label}</a>
                                    </li>
                                ))}
                            </ul>
                        </nav>
                    ))}
                </div>
                <FooterMeta />
            </div>
        </footer>
    );
}

function FooterMeta(): ReactElement {
    return (
        <div className="footer-meta">
            <p>&copy; 2026 {brandName}</p>
            <nav aria-label="Source">
                <a href={repositoryURL}>GitHub repository</a>
                <a href="/SKILL.md">Agent guide</a>
                <a href="https://www.apache.org/licenses/LICENSE-2.0">Apache 2.0 license</a>
            </nav>
        </div>
    );
}
