#!/usr/bin/env node
/**
 * Builds the command line tool and packs it for a release:
 *
 *   dist/cli/<target>/bin/invoicegen-rs
 *   dist/cli/<target>/manifest.json
 *   dist/cli/invoicegen-rs-<version>-<target>.tar.gz, and the same name with .sha256
 *
 * CARGO_BUILD_TARGET chooses the target, which is this machine when it is not set.
 */

import { createHash } from 'node:crypto';
import { join } from 'node:path';
import { binaryName, legalFileNames, readReleaseVersion } from './release_metadata.mjs';
import {
    TIMEOUT_BUILD_MS,
    TIMEOUT_QUERY_MS,
    assert,
    copyExecutable,
    formatJSON,
    queryCommand,
    readBytes,
    removeOutputDirectory,
    repositoryDirectory,
    runCommand,
    runMain,
    writeText,
} from './shared.mjs';

const outputDirectory = join(repositoryDirectory, 'dist', 'cli');

await runMain(main);

function main() {
    const version = readReleaseVersion();
    // An empty value means the same to Cargo as no value.
    const targetRequested = process.env.CARGO_BUILD_TARGET || null;
    const target = targetRequested ?? readHostTarget();
    assertTarget(target);

    const binaryPath = buildBinary(targetRequested);
    const stageDirectory = join(outputDirectory, target);
    const binaryDirectory = join(stageDirectory, 'bin');
    removeOutputDirectory(stageDirectory);
    copyExecutable(binaryPath, join(binaryDirectory, binaryName));

    const archiveName = `${binaryName}-${version}-${target}.tar.gz`;
    const archivePath = join(outputDirectory, archiveName);
    const sha256 = packArchive(archivePath, binaryDirectory);
    writeText(`${archivePath}.sha256`, `${sha256}  ${archiveName}\n`);
    const manifest = { version, target, binaryName, archiveName, sha256 };
    writeText(join(stageDirectory, 'manifest.json'), formatJSON(manifest));
    console.log(`Built ${archivePath}`);
}

/** The target becomes part of file names, so it must not be able to leave the directory. */
function assertTarget(target) {
    if (!/^[a-z0-9_]+(-[a-z0-9_]+)+$/.test(target)) {
        throw new Error(`not a Rust target: ${JSON.stringify(target)}`);
    }
}

function readHostTarget() {
    const result = queryCommand('rustc', ['--version', '--verbose'], {
        timeoutMs: TIMEOUT_QUERY_MS,
    });
    if (result.status !== 0) {
        throw new Error(result.stderr.trim() || 'rustc did not say what this machine is');
    }
    const target = result.stdout.match(/^host: (.+)$/m)?.[1];
    assert(target !== undefined, 'the output of rustc must have a line that starts with host:');
    return target;
}

function buildBinary(targetRequested) {
    const cargoArguments = ['build', '--release', '--locked'];
    const directories = [repositoryDirectory, 'target'];
    if (targetRequested !== null) {
        cargoArguments.push('--target', targetRequested);
        directories.push(targetRequested);
    }
    runCommand('cargo', cargoArguments, { timeoutMs: TIMEOUT_BUILD_MS });
    return join(...directories, 'release', binaryName);
}

function packArchive(archivePath, binaryDirectory) {
    // The tar of macOS has only the short form of these options.
    const tarArguments = ['-czf', archivePath, '-C', binaryDirectory, binaryName];
    tarArguments.push('-C', repositoryDirectory, ...legalFileNames);
    runCommand('tar', tarArguments, { timeoutMs: TIMEOUT_QUERY_MS });
    const archive = readBytes(archivePath);
    assert(archive.length > 0, 'the archive must not be empty');
    const sha256 = createHash('sha256').update(archive).digest('hex');
    assert(sha256.length === 64, 'a SHA-256 checksum has 64 digits');
    return sha256;
}
