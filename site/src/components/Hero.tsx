import type { ReactElement } from 'react';
import { assetPaths, brandName, homebrewCommand, type ReleaseInfo } from '../data/siteContent';
import { CopyCommand } from './CopyCommand';

interface HeroProps {
    readonly release: ReleaseInfo;
}

const previewDescription =
    'InvoiceGen macOS workspace showing an invoice editor beside a multi-page invoice preview';

export function Hero({ release }: HeroProps): ReactElement {
    return (
        <section className="hero wrap" aria-labelledby="hero-title">
            <h1 id="hero-title">Local-first invoices, built for your Mac.</h1>
            <div className="hero-intro">
                <p className="hero-subtitle">
                    Write an invoice, check the page, and export the PDF. Your clients and your
                    numbers stay in a file on your Mac, with no account and no server.
                </p>
                <div>
                    <div className="actions">
                        <a className="button primary" href={release.downloadURL}>
                            Download for macOS
                        </a>
                        <CopyCommand text={homebrewCommand} label="the Homebrew command" />
                    </div>
                    <p className="download-meta">
                        {release.versionLabel}, free, for macOS 14 or newer. Homebrew installs the
                        command line tool.
                    </p>
                </div>
            </div>
            <PreviewPicture />
        </section>
    );
}

function PreviewPicture(): ReactElement {
    return (
        <figure className="hero-window" aria-label={`${brandName} product preview`}>
            <picture className="hero-window-picture">
                <source
                    type="image/webp"
                    srcSet={assetPaths.previewSrcSet}
                    sizes={assetPaths.previewSizes}
                />
                <source
                    type="image/png"
                    srcSet={assetPaths.previewFallbackSrcSet}
                    sizes={assetPaths.previewSizes}
                />
                <img
                    src={assetPaths.preview}
                    srcSet={assetPaths.previewFallbackSrcSet}
                    sizes={assetPaths.previewSizes}
                    alt={previewDescription}
                    width="1536"
                    height="1024"
                    fetchPriority="high"
                />
            </picture>
        </figure>
    );
}
