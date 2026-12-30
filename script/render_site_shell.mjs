/**
 * Renders the home page to HTML, so that the page has its text before any script runs. The Vite
 * plugin in vite.config.ts puts the result into site/index.html.
 */

import react from '@vitejs/plugin-react';
import { join } from 'node:path';
import { createServer } from 'vite';
import { assert, repositoryDirectory, runMain, writeText } from './shared.mjs';
import { versionPlaceholder } from './site_placeholders.mjs';

await runMain(main);

async function main() {
    const server = await createServer({
        root: join(repositoryDirectory, 'site'),
        configFile: false,
        appType: 'custom',
        plugins: [react()],
        // The placeholder stays in the text, and the build fills it in on every page at once.
        define: { [versionPlaceholder]: JSON.stringify(versionPlaceholder) },
        // The server loads one module and closes, so there is nothing to watch or to reload.
        server: { middlewareMode: true, hmr: false, watch: null },
    });

    try {
        const entry = await server.ssrLoadModule('/src/entry-server.tsx');
        const html = entry.renderHomepage();
        assert(typeof html === 'string', 'the home page must render to text');
        assert(html.includes('<h1'), 'the home page must have a heading');
        assert(html.includes(versionPlaceholder), 'the home page must show the version');
        writeText(join(repositoryDirectory, '.site-shell', 'homepage.html'), html);
    } finally {
        await server.close();
    }
}
