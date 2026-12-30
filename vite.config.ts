/**
 * Builds the website from site/ into dist/site. Run it through `pnpm build`, because the home page
 * is rendered to .site-shell/homepage.html first.
 */

import react from '@vitejs/plugin-react';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { type Connect, defineConfig, type Plugin } from 'vite';
import { readSiteVersion } from './script/release_metadata.mjs';
import {
    fillPlaceholders,
    readDateModified,
    versionPlaceholder,
} from './script/site_placeholders.mjs';

const homepageShellPath = resolve(import.meta.dirname, '.site-shell/homepage.html');
const homepageShellMarker = '<!--INVOICEGEN_APP_SHELL-->';

const version = readSiteVersion();
const dateModified = readDateModified();

/** Vercel serves /cli from cli.html. This is the same list for the two local servers. */
const cleanResourceRoutes: ReadonlyMap<string, string> = new Map(
    [
        '/alternatives/invoice-ninja',
        '/alternatives/manta',
        '/changelog',
        '/cli',
        '/docs',
        '/docs/backup-restore',
        '/docs/local-first-invoicing',
        '/launch-kit',
        '/offline-invoice-generator-mac',
        '/open-source-invoice-generator',
        '/privacy',
    ].map((path) => [path, `${path}.html`]),
);

export default defineConfig({
    root: 'site',
    publicDir: 'public',
    plugins: [cleanResourceRoutePlugin(), react(), homepageShellPlugin()],
    define: {
        [versionPlaceholder]: JSON.stringify(version),
    },
    build: {
        outDir: '../dist/site',
        emptyOutDir: true,
    },
    // Both servers answer only this machine.
    server: {
        host: '127.0.0.1',
        port: 5173,
    },
    preview: {
        host: '127.0.0.1',
        port: 4173,
    },
});

function cleanResourceRoutePlugin(): Plugin {
    const rewriteRequest: Connect.NextHandleFunction = (request, _response, next) => {
        if (request.url !== undefined) request.url = rewriteURL(request.url);
        next();
    };
    return {
        name: 'invoicegen-clean-resource-routes',
        configureServer(server) {
            server.middlewares.use(rewriteRequest);
        },
        configurePreviewServer(server) {
            server.middlewares.use(rewriteRequest);
        },
    };
}

function rewriteURL(url: string): string {
    const queryIndex = url.indexOf('?');
    const pathEnd = queryIndex === -1 ? url.length : queryIndex;
    const route = cleanResourceRoutes.get(url.slice(0, pathEnd));
    return route === undefined ? url : `${route}${url.slice(pathEnd)}`;
}

function homepageShellPlugin(): Plugin {
    return {
        name: 'invoicegen-html-placeholders',
        transformIndexHtml(html) {
            if (!html.includes(homepageShellMarker)) {
                throw new Error(`site/index.html must contain ${homepageShellMarker}`);
            }
            const homepageShell = readFileSync(homepageShellPath, { encoding: 'utf8' });
            // As a function, because a string here would give a meaning to every $ in the page.
            const page = html.replace(homepageShellMarker, () => homepageShell);
            return fillPlaceholders(page, { version, dateModified });
        },
    };
}
