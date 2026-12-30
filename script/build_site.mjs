/**
 * Builds the website into dist/site: renders the home page, runs Vite, and fills in the version
 * and the date on the pages that Vite copies without looking at them.
 */

import { copyFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { readSiteVersion } from './release_metadata.mjs';
import {
    TIMEOUT_BUILD_MS,
    assert,
    listFiles,
    readText,
    repositoryDirectory,
    runCommand,
    runMain,
    writeText,
} from './shared.mjs';
import { fillPlaceholders, hasPlaceholder, readDateModified } from './site_placeholders.mjs';

const outputDirectory = join(repositoryDirectory, 'dist', 'site');
const vitePath = join(repositoryDirectory, 'node_modules', 'vite', 'bin', 'vite.js');

await runMain(main);

function main() {
    if (!existsSync(vitePath)) {
        throw new Error('Vite is not installed. Run `pnpm install` before building the site.');
    }
    const version = readSiteVersion();
    const dateModified = readDateModified();

    const rendererPath = join(repositoryDirectory, 'script', 'render_site_shell.mjs');
    runCommand(process.execPath, [rendererPath], { timeoutMs: TIMEOUT_BUILD_MS });
    runCommand(process.execPath, [vitePath, 'build'], { timeoutMs: TIMEOUT_BUILD_MS });

    copyFileSync(join(repositoryDirectory, 'SKILL.md'), join(outputDirectory, 'SKILL.md'));
    const paths = listFiles(outputDirectory).filter((path) => /\.(html|xml|txt|md)$/.test(path));
    assert(paths.length > 0, 'the build must produce pages');
    for (const path of paths) {
        const text = readText(path);
        if (hasPlaceholder(text))
            writeText(path, fillPlaceholders(text, { version, dateModified }));
    }
    console.log(`Built Vite site at ${outputDirectory}`);
}
