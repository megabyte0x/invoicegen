#!/usr/bin/env node
/**
 * Adds files to the GitHub release of a tag, and creates the release when it is not there yet:
 *
 *   node script/publish_release_assets.mjs v1.2.3 dist/release/InvoiceGen-1.2.3.dmg
 *
 * Two workflows start from the same tag and either can be first. Both run this script, so the
 * release has the same title and notes whichever wins. Running it again replaces the files.
 */

import { statSync } from 'node:fs';
import { resolve } from 'node:path';
import { isVersion } from './release_metadata.mjs';
import {
    TIMEOUT_BUILD_MS,
    TIMEOUT_QUERY_MS,
    assert,
    queryCommand,
    repositoryDirectory,
    runCommand,
    runMain,
} from './shared.mjs';

await runMain(main);

function main() {
    const [tag, ...paths] = process.argv.slice(2);
    if (!tag?.startsWith('v') || !isVersion(tag.slice(1)) || paths.length === 0) {
        throw new Error('give a tag and files: node script/publish_release_assets.mjs v1.2.3 FILE');
    }
    for (const path of paths) verifyAsset(path);
    ensureRelease(tag);
    runCommand('gh', ['release', 'upload', tag, ...paths, '--clobber'], {
        timeoutMs: TIMEOUT_BUILD_MS,
    });
}

function verifyAsset(path) {
    const status = statSync(resolve(repositoryDirectory, path), { throwIfNoEntry: false });
    if (!status?.isFile()) throw new Error(`there is no file to publish at ${path}`);
    if (status.size === 0) throw new Error(`the file to publish at ${path} is empty`);
}

/** The other workflow can create the release after the first look, so a failure is looked into. */
function ensureRelease(tag) {
    if (releaseExists(tag)) return;
    const version = tag.slice(1);
    const notes = queryCommand(process.execPath, ['script/release_notes.mjs', version], {
        timeoutMs: TIMEOUT_QUERY_MS,
    });
    if (notes.status !== 0) throw new Error(`no release notes: ${notes.stderr.trim()}`);
    assert(notes.stdout.trim().length > 0, 'the release notes must not be empty');

    const created = queryCommand(
        'gh',
        // --verify-tag, because without it a mistyped tag would be created from the main branch.
        ['release', 'create', tag, '--verify-tag']
            .concat(['--title', `InvoiceGen ${version}`])
            .concat(['--notes', notes.stdout.trim()]),
        { timeoutMs: TIMEOUT_QUERY_MS },
    );
    if (created.status !== 0 && !releaseExists(tag)) {
        throw new Error(`could not create the release ${tag}: ${created.stderr.trim()}`);
    }
}

function releaseExists(tag) {
    const { status } = queryCommand('gh', ['release', 'view', tag], {
        timeoutMs: TIMEOUT_QUERY_MS,
    });
    return status === 0;
}
