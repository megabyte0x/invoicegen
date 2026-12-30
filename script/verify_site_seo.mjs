/**
 * Checks what search engines, link previews and agents read of the website: titles, canonical
 * addresses, preview pictures, the sitemap, llms.txt and the headers that Vercel sends.
 *
 * It checks the sources, the rendered home page, and the built site when there is one. Problems
 * are collected, so that one run shows all of them.
 */

import { existsSync, statSync } from 'node:fs';
import { join } from 'node:path';
import {
    assert,
    listFiles,
    pathLabel,
    readJSON,
    readText,
    repositoryDirectory,
    runMain,
} from './shared.mjs';
import {
    dateModifiedPlaceholder,
    hasPlaceholder,
    versionPlaceholder,
} from './site_placeholders.mjs';

const siteDirectory = join(repositoryDirectory, 'site');
const publicDirectory = join(siteDirectory, 'public');
const builtDirectory = join(repositoryDirectory, 'dist', 'site');
const homepageShellPath = join(repositoryDirectory, '.site-shell', 'homepage.html');

const siteURL = 'https://invoicegen.megabyte.sh';
const socialPreviewURL = `${siteURL}/assets/invoicegen-social-preview.png`;
const homepageShellMarker = '<!--INVOICEGEN_APP_SHELL-->';

/** Earlier names of the product and of its domain. */
const stalePatterns = [/Local Invoice/, /useinvoicegen\.com/];

/** Long enough to stand on its own when someone quotes it, and short enough to be quoted whole. */
const definitionStart = 'InvoiceGen is a local-first invoicing workspace for macOS';
const DEFINITION_WORDS_MIN = 134;
const DEFINITION_WORDS_MAX = 167;

/** A page with less text than this answers too little for someone who comes from a search. */
const PAGE_CHARACTERS_MIN = 900;

const PREVIEW_BYTES_MAX = 300_000;

const pages = [
    ['/cli', 'InvoiceGen CLI - Rust invoice CLI for local-first invoice workflows'],
    ['/privacy', 'Privacy-first invoice generation for macOS'],
    ['/docs/local-first-invoicing', 'Local-first invoicing guide for freelancers using macOS'],
    ['/docs/backup-restore', 'Back up and restore invoice data on macOS with InvoiceGen'],
    ['/changelog', 'InvoiceGen changelog and release notes'],
    ['/open-source-invoice-generator', 'Open-source invoice generator for macOS'],
    ['/alternatives/manta', 'Manta alternative for local-first macOS invoicing'],
    ['/alternatives/invoice-ninja', 'Invoice Ninja alternative for local-first macOS invoicing'],
    ['/offline-invoice-generator-mac', 'Offline invoice generator for Mac'],
    ['/launch-kit', 'InvoiceGen launch kit for product directories'],
].map(([path, title]) => ({ path, title, fileName: `${path.slice(1)}.html` }));

const homepageTexts = [
    '<h1 id="hero-title">Local-first invoices, built for your Mac.</h1>',
    '<h2 id="what-is-invoicegen">What is InvoiceGen?</h2>',
    '<h2 id="resources-title">Indexable guides for local-first invoice generation.</h2>',
    '<a href="/cli">Rust invoice CLI workflows</a>',
    '<a href="/privacy">Privacy-first invoice generation</a>',
    '<a href="/docs/local-first-invoicing">Local-first invoicing guide</a>',
    '<a href="/docs/backup-restore">Backup and restore invoices</a>',
    '<a href="/open-source-invoice-generator">Open-source invoice generator</a>',
    '<a href="/alternatives/manta">Manta alternative for Mac invoicing</a>',
    '<a href="/alternatives/invoice-ninja">Invoice Ninja alternative for Mac freelancers</a>',
    '<a href="/offline-invoice-generator-mac">Offline invoice generator for Mac</a>',
    '<a href="/launch-kit">InvoiceGen launch and directory assets</a>',
    '<a class="button primary"',
    '<picture class="hero-window-picture">',
    '/assets/invoicegen-preview-640.webp 640w',
    '/assets/invoicegen-preview-960.webp 960w',
    '/assets/invoicegen-preview-1280.webp 1280w',
    '/assets/invoicegen-preview-640.png 640w',
    'sizes="(max-width: 720px) calc(100vw - 36px), 1180px"',
    'alt="InvoiceGen macOS workspace showing an invoice editor beside ' +
        'a multi-page invoice preview"',
];

/** Texts that the head of every page has, the home page included. */
const metadataTexts = [
    'property="og:site_name" content="InvoiceGen"',
    `property="og:image" content="${socialPreviewURL}"`,
    `name="twitter:image" content="${socialPreviewURL}"`,
    '"@type": "WebPage"',
];

const failures = [];

await runMain(main);

function main() {
    verifyNoStaleText();
    verifyHomepageMetadata(join(siteDirectory, 'index.html'), { isBuilt: false });
    verifyHomepageContent(homepageShellPath);
    verifyDirectory(publicDirectory, { isBuilt: false });
    verifyVercelConfiguration();
    verifyPictures();

    const homepagePath = join(builtDirectory, 'index.html');
    if (existsSync(homepagePath)) {
        verifyHomepageMetadata(homepagePath, { isBuilt: true });
        verifyHomepageContent(homepagePath);
        verifyDirectory(builtDirectory, { isBuilt: true });
        verifyPlaceholdersFilled();
    } else {
        console.log('dist/site is not built, so only the sources are checked.');
    }

    if (failures.length > 0) {
        const list = failures.map((failure) => `- ${failure}`).join('\n');
        throw new Error(`Site SEO verification failed:\n${list}`);
    }
    console.log('Site SEO verification passed.');
}

/** Records a problem. `assert` in this file is only for mistakes of the check itself. */
function expect(condition, message) {
    assert(typeof condition === 'boolean', `the check must be true or false: ${message}`);
    if (!condition) failures.push(message);
}

function expectTexts(content, texts, label) {
    assert(texts.length > 0, `there must be something to look for in ${label}`);
    for (const text of texts) {
        expect(content.includes(text), `${label} must include ${JSON.stringify(text)}`);
    }
}

function expectNoStaleText(content, label) {
    for (const pattern of stalePatterns) {
        expect(!pattern.test(content), `${label} must not match ${pattern}`);
    }
}

/** Returns null and records the problem when the file is missing. */
function readTextExpected(path, advice) {
    const isPresent = existsSync(path);
    expect(isPresent, `${pathLabel(path)} must exist${advice}`);
    return isPresent ? readText(path) : null;
}

function verifyNoStaleText() {
    const paths = listFiles(siteDirectory).filter((path) =>
        /\.(html|txt|xml|tsx?|json|mjs)$/.test(path),
    );
    assert(paths.length > 0, 'the site must have sources');
    for (const path of paths) expectNoStaleText(readText(path), pathLabel(path));
}

function verifyHomepageMetadata(path, { isBuilt }) {
    const label = pathLabel(path);
    const html = readText(path);
    expectTexts(html, metadataTexts, label);
    expectTexts(
        html,
        [
            '<title>InvoiceGen - Local-first macOS invoicing</title>',
            `rel="canonical" href="${siteURL}/"`,
            'property="og:image:width" content="1200"',
            'property="og:image:height" content="630"',
            '"mainEntity"',
        ],
        label,
    );
    const hasMarker = html.includes(homepageShellMarker);
    if (isBuilt) {
        expect(!hasMarker, `${label} must have the app shell marker replaced`);
    } else {
        expect(hasMarker, `${label} must include ${homepageShellMarker}`);
    }
}

function verifyHomepageContent(path) {
    const label = pathLabel(path);
    const html = readTextExpected(path, '; run `pnpm build` before this check');
    if (html === null) return;

    // React writes these two attributes in its own case, and HTML ignores the case.
    const htmlNormalized = html
        .replaceAll('srcSet=', 'srcset=')
        .replaceAll('fetchPriority=', 'fetchpriority=');
    expectTexts(htmlNormalized, homepageTexts, label);
    verifyDefinition(htmlNormalized, label);
    verifyText(htmlNormalized, label);
}

function verifyDirectory(directory, { isBuilt }) {
    const robots = readText(join(directory, 'robots.txt'));
    const sitemap = readText(join(directory, 'sitemap.xml'));
    const guide = readText(join(directory, 'llms.txt'));
    const label = pathLabel(directory);

    expectTexts(robots, [`Sitemap: ${siteURL}/sitemap.xml`], `${label}/robots.txt`);
    const paths = ['/', '/SKILL.md', ...pages.map((page) => page.path)];
    const locations = paths.map((path) => `<loc>${siteURL}${path}</loc>`);
    expectTexts(sitemap, locations, `${label}/sitemap.xml`);
    if (isBuilt) {
        expect(!hasPlaceholder(sitemap), `${label}/sitemap.xml must have its dates filled in`);
    } else {
        expectTexts(sitemap, [dateModifiedPlaceholder], `${label}/sitemap.xml`);
    }
    const guideURLs = paths.slice(1).map((path) => `${siteURL}${path}`);
    expectTexts(guide, ['# InvoiceGen', ...guideURLs], `${label}/llms.txt`);
    verifyDefinition(guide, `${label}/llms.txt`);

    expectNoStaleText(robots, `${label}/robots.txt`);
    expectNoStaleText(sitemap, `${label}/sitemap.xml`);
    expectNoStaleText(guide, `${label}/llms.txt`);
    for (const page of pages) verifyPage(directory, page);
}

function verifyPage(directory, { path, title, fileName }) {
    const pagePath = join(directory, fileName);
    const label = pathLabel(pagePath);
    const html = readTextExpected(pagePath, '');
    if (html === null) return;

    expectTexts(html, metadataTexts, label);
    expectTexts(
        html,
        [
            `<title>${title}</title>`,
            `rel="canonical" href="${siteURL}${path}"`,
            '<a class="brand" href="/" aria-label="InvoiceGen home">',
            'https://github.com/megabyte0x/invoicegen',
            'href="/open-source-invoice-generator"',
            'href="/alternatives/manta"',
            'href="/alternatives/invoice-ninja"',
            'href="/offline-invoice-generator-mac"',
            'href="/launch-kit"',
        ],
        label,
    );
    verifyText(html, label);
    for (const tag of ['table', 'thead', 'tbody', 'tr']) {
        const openCount = countMatches(html, new RegExp(`<${tag}\\b`, 'gi'));
        const closeCount = countMatches(html, new RegExp(`</${tag}>`, 'gi'));
        expect(
            openCount === closeCount,
            `${label} must close every <${tag}>, got ${openCount} opened and ${closeCount} closed`,
        );
    }
    expectNoStaleText(html, label);
}

function verifyText(html, label) {
    const headingsCount = countMatches(html, /<h1\b/gi);
    expect(headingsCount === 1, `${label} must have exactly one h1, got ${headingsCount}`);
    const charactersCount = stripHTML(html).length;
    expect(
        charactersCount >= PAGE_CHARACTERS_MIN,
        `${label} must have ${PAGE_CHARACTERS_MIN} characters of text, got ${charactersCount}`,
    );
}

function verifyDefinition(text, label) {
    const definition = findDefinition(text);
    if (definition === null) {
        expect(false, `${label} must include the InvoiceGen definition block`);
        return;
    }
    const wordsCount = definition.split(' ').length;
    expect(
        wordsCount >= DEFINITION_WORDS_MIN && wordsCount <= DEFINITION_WORDS_MAX,
        `${label} definition block must have ${DEFINITION_WORDS_MIN} to ${DEFINITION_WORDS_MAX} ` +
            `words, got ${wordsCount}`,
    );
}

/** The definition ends where its paragraph ends, in HTML or in Markdown. */
function findDefinition(text) {
    const startIndex = text.indexOf(definitionStart);
    if (startIndex === -1) return null;
    const rest = text.slice(startIndex);
    const endIndex = rest.search(/<\/p>|<\/section>|\n#{1,3} |\n- \[/i);
    return stripHTML(endIndex === -1 ? rest : rest.slice(0, endIndex));
}

/** SKILL.md is copied into the built site, so Markdown is checked here and not in the sources. */
function verifyPlaceholdersFilled() {
    const paths = listFiles(builtDirectory).filter((path) =>
        /\.(html|txt|xml|json|md|js|css)$/.test(path),
    );
    assert(paths.length > 0, 'the built site must have files');
    for (const path of paths) {
        const isFilled = !hasPlaceholder(readText(path));
        expect(
            isFilled,
            `${pathLabel(path)} must have ${versionPlaceholder} and the date filled in`,
        );
    }
}

function verifyVercelConfiguration() {
    const configuration = readJSON(join(repositoryDirectory, 'vercel.json'));
    const host = 'www.invoicegen.megabyte.sh';
    const redirect = configuration.redirects?.find(
        (entry) =>
            entry.source === '/:path*' &&
            entry.destination === `${siteURL}/:path*` &&
            entry.permanent === true &&
            entry.has?.some((condition) => condition.type === 'host' && condition.value === host),
    );
    expect(redirect !== undefined, `vercel.json must permanently redirect ${host} to ${siteURL}`);

    const headers = configuration.headers?.find((entry) => entry.source === '/(.*)')?.headers ?? [];
    const names = new Set(headers.map((header) => header.key.toLowerCase()));
    for (const name of [
        'content-security-policy',
        'x-content-type-options',
        'referrer-policy',
        'permissions-policy',
    ]) {
        expect(names.has(name), `vercel.json must define ${name}`);
    }
}

function verifyPictures() {
    const previewName = 'invoicegen-preview-1280.webp';
    const names = [
        'invoicegen-preview-640.png',
        'invoicegen-preview-960.png',
        'invoicegen-preview-1280.png',
        'invoicegen-preview-640.webp',
        'invoicegen-preview-960.webp',
        'invoicegen-preview.webp',
        'invoicegen-logo-128.png',
        'invoicegen-logo-128.webp',
    ];
    for (const name of names) {
        const path = join(publicDirectory, 'assets', name);
        expect(existsSync(path), `${pathLabel(path)} must exist`);
    }

    const previewPath = join(publicDirectory, 'assets', previewName);
    if (existsSync(previewPath)) {
        const bytesCount = statSync(previewPath).size;
        expect(
            bytesCount <= PREVIEW_BYTES_MAX,
            `${previewName} must be at most ${PREVIEW_BYTES_MAX} bytes, got ${bytesCount}`,
        );
    } else {
        expect(false, `${pathLabel(previewPath)} must exist`);
    }
}

function stripHTML(html) {
    return html
        .replace(/<script[\s\S]*?<\/script>/gi, ' ')
        .replace(/<style[\s\S]*?<\/style>/gi, ' ')
        .replace(/<[^>]+>/g, ' ')
        .replace(/\s+/g, ' ')
        .trim();
}

function countMatches(text, pattern) {
    assert(pattern.global, 'counting needs a pattern that finds every match');
    return [...text.matchAll(pattern)].length;
}
