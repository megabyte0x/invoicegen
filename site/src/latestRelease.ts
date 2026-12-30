/**
 * Asks GitHub for the newest release, so that the download button does not wait for the website to
 * be deployed again.
 *
 * The answer comes from outside, so nothing in it is used before it is checked. In particular the
 * download address must be in this project's own releases.
 */

import { type ReleaseInfo, repositoryURL } from './data/siteContent';

const latestReleaseURL = 'https://api.github.com/repos/megabyte0x/invoicegen/releases/latest';
const downloadURLPrefix = `${repositoryURL}/releases/download/`;

const REQUEST_TIMEOUT_MS = 8_000;

/** A release here has about ten files: the Mac app, and four archives with their checksums. */
const ASSETS_COUNT_MAX = 100;

/**
 * Returns null when there is nothing better to show than the release that the page was built with:
 * GitHub cannot be reached or limits this visitor, `signal` stopped the request, or the newest
 * release has no Mac app, as in the minutes while it is still being notarized.
 */
export async function fetchLatestRelease(signal: AbortSignal): Promise<ReleaseInfo | null> {
    const controller = new AbortController();
    const abort = (): void => controller.abort();
    const timeoutId = window.setTimeout(abort, REQUEST_TIMEOUT_MS);
    signal.addEventListener('abort', abort, { once: true });
    if (signal.aborted) abort();
    try {
        const response = await fetch(latestReleaseURL, {
            method: 'GET',
            headers: { Accept: 'application/vnd.github+json' },
            signal: controller.signal,
        });
        if (!response.ok) return null;
        const body: unknown = await response.json();
        return parseRelease(body);
    } catch {
        // The visitor can do nothing about it, and the page shows a release that works.
        return null;
    } finally {
        window.clearTimeout(timeoutId);
        signal.removeEventListener('abort', abort);
    }
}

export function parseRelease(body: unknown): ReleaseInfo | null {
    if (!isRecord(body)) return null;
    const { tag_name: tagName, assets } = body;
    if (typeof tagName !== 'string' || !/^v\d+\.\d+\.\d+$/.test(tagName)) return null;
    if (!Array.isArray(assets)) return null;

    for (const asset of assets.slice(0, ASSETS_COUNT_MAX) as readonly unknown[]) {
        if (!isRecord(asset)) continue;
        const downloadURL = asset['browser_download_url'];
        if (typeof downloadURL !== 'string') continue;
        if (downloadURL.startsWith(downloadURLPrefix) && downloadURL.endsWith('.dmg')) {
            return { versionLabel: `Version ${tagName}`, downloadURL };
        }
    }
    return null;
}

function isRecord(value: unknown): value is Readonly<Record<string, unknown>> {
    return typeof value === 'object' && value !== null;
}
