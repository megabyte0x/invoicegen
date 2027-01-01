#!/usr/bin/env node
/**
 * Puts the npm packages together in dist/npm: the files in npm/, the release version, and the
 * binaries that build_cli_release.mjs built.
 *
 * A missing binary stops the script. ALLOW_MISSING_CLI_BINARIES=1 lets a developer check the
 * packages with only the binary of their own machine.
 */

import { existsSync } from 'node:fs';
import { join } from 'node:path';
import {
    binaryName,
    legalFileNames,
    packageDirectoryNames,
    packageManifestWithVersion,
    platforms,
    readReleaseVersion,
} from './release_metadata.mjs';
import {
    assert,
    copyDirectory,
    copyExecutable,
    formatJSON,
    readJSON,
    readText,
    removeOutputDirectory,
    repositoryDirectory,
    runMain,
    writeText,
} from './shared.mjs';

const outputDirectory = join(repositoryDirectory, 'dist', 'npm');

await runMain(main);

function main() {
    const version = readReleaseVersion();
    const allowMissing = process.env.ALLOW_MISSING_CLI_BINARIES === '1';

    removeOutputDirectory(outputDirectory);
    for (const directoryName of packageDirectoryNames()) stagePackage(directoryName, version);
    for (const platform of platforms) {
        for (const name of legalFileNames) {
            const text = readText(join(repositoryDirectory, name));
            writeText(join(outputDirectory, platform.directoryName, name), text);
        }
        const stageDirectory = join(repositoryDirectory, 'dist', 'cli', platform.target);
        const binaryPath = join(stageDirectory, 'bin', binaryName);
        if (existsSync(binaryPath)) {
            verifyBinaryVersion(stageDirectory, version);
            const packageDirectory = join(outputDirectory, platform.directoryName);
            copyExecutable(binaryPath, join(packageDirectory, 'bin', binaryName));
        } else {
            if (!allowMissing) {
                throw new Error(
                    `missing release binary for ${platform.directoryName}: ${binaryPath}`,
                );
            }
        }
    }
    console.log(`Staged npm packages in ${outputDirectory}`);
}

function stagePackage(directoryName, version) {
    const packageDirectory = join(outputDirectory, directoryName);
    copyDirectory(join(repositoryDirectory, 'npm', directoryName), packageDirectory);
    const manifestPath = join(packageDirectory, 'package.json');
    const manifest = packageManifestWithVersion(readJSON(manifestPath), version);
    assert(manifest.version === version, `${directoryName} must be staged as ${version}`);
    writeText(manifestPath, formatJSON(manifest));
}

/**
 * npm never lets a version be published twice, so a binary left over from an earlier build would
 * stay wrong until the next release.
 */
function verifyBinaryVersion(stageDirectory, version) {
    const manifest = readJSON(join(stageDirectory, 'manifest.json'));
    if (manifest.version !== version) {
        throw new Error(
            `${stageDirectory} was built as ${manifest.version}, not ${version}: ` +
                'run build_cli_release.mjs again',
        );
    }
}
