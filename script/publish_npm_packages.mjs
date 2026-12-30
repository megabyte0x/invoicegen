#!/usr/bin/env node
/**
 * Publishes the packages in dist/npm. Running it again after a failure is safe, because a version
 * that npm already has is skipped.
 *
 * NPM_PUBLISH_DRY_RUN=1 has npm check and pack each package without publishing it.
 */

import { join } from 'node:path';
import { isVersion, packageDirectoryNames, packageScope } from './release_metadata.mjs';
import {
    TIMEOUT_BUILD_MS,
    TIMEOUT_QUERY_MS,
    assert,
    queryCommand,
    readJSON,
    repositoryDirectory,
    runCommand,
    runMain,
} from './shared.mjs';

await runMain(main);

function main() {
    const isDryRun = process.env.NPM_PUBLISH_DRY_RUN === '1';
    // The wrapper is last. If it came first, an install in between would find no binary.
    for (const directoryName of packageDirectoryNames()) {
        const packageDirectory = join(repositoryDirectory, 'dist', 'npm', directoryName);
        const { name, version } = readJSON(join(packageDirectory, 'package.json'));
        assert(name === `${packageScope}/${directoryName}`, `unexpected package name: ${name}`);
        assert(isVersion(version), `${name} must have a version such as 1.2.3`);

        if (!isDryRun && isPublished(name, version)) {
            console.log(`Skipping ${name}@${version}; already published.`);
        } else {
            publish(packageDirectory, isDryRun);
        }
    }
}

function publish(packageDirectory, isDryRun) {
    const npmArguments = ['publish', packageDirectory, '--access', 'public'];
    if (isDryRun) npmArguments.push('--dry-run');
    runCommand('npm', npmArguments, { timeoutMs: TIMEOUT_BUILD_MS });
}

/**
 * Only the answer "not found" means that a version is free. Any other failure, such as a registry
 * that cannot be reached, stops the script, because it says nothing about the version.
 */
function isPublished(name, version) {
    console.log(`Checking npm view ${name}@${version}`);
    const result = queryCommand('npm', ['view', `${name}@${version}`, 'version'], {
        timeoutMs: TIMEOUT_QUERY_MS,
    });
    if (result.status === 0) return result.stdout.trim() === version;
    if (/\bE404\b/.test(result.stderr)) return false;
    throw new Error(`npm view ${name}@${version} failed: ${result.stderr.trim()}`);
}
