/**
 * The one place that knows where the version is written down and which platforms are released.
 *
 * The version is in nine files, because Cargo, npm, Homebrew and Vercel each read their own.
 * `set_version.mjs` writes all of them and `verify_cli_packaging.mjs` compares all of them, both
 * through this module, so a new file with a version in it is added here once.
 */

import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { assert, formatJSON, readJSON, readText, repositoryDirectory } from './shared.mjs';

export const binaryName = 'invoicegen-rs';
export const packageScope = '@megabyte0x';
export const wrapperDirectoryName = 'invoicegen';

/** The licenses ask that these go wherever the binary goes. */
export const legalFileNames = ['LICENSE', 'THIRD-PARTY-NOTICES'];

/** The order is the order in which npm packages are published: the wrapper needs these first. */
export const platforms = [
    { suffix: 'darwin-arm64', os: 'darwin', cpu: 'arm64', target: 'aarch64-apple-darwin' },
    { suffix: 'darwin-x64', os: 'darwin', cpu: 'x64', target: 'x86_64-apple-darwin' },
    { suffix: 'linux-arm64', os: 'linux', cpu: 'arm64', target: 'aarch64-unknown-linux-gnu' },
    { suffix: 'linux-x64', os: 'linux', cpu: 'x64', target: 'x86_64-unknown-linux-gnu' },
].map((platform) => ({ ...platform, directoryName: `invoicegen-${platform.suffix}` }));

/** A formula in this repository cannot hold the checksum of a tag that contains the formula. */
export const formulaChecksumPlaceholder = 'REPLACE_WITH_SOURCE_TARBALL_SHA256';

const versionPattern = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/;
const cargoTomlVersionPattern = /(?<=^\[package\]\n(?:(?!\[).*\n)*?version = ")[^"]+(?=")/m;
const cargoLockVersionPattern = /(?<=^name = "invoicegen-rs"\nversion = ")[^"]+(?=")/m;
const formulaVersionPattern = /(?<=^  url ".*\/archive\/refs\/tags\/v)[^"]+(?=\.tar\.gz"$)/m;

const cargoTomlPath = join(repositoryDirectory, 'Cargo.toml');
const packagePath = join(repositoryDirectory, 'package.json');
export const formulaPath = join(repositoryDirectory, 'Formula', 'invoicegen.rb');

export function isVersion(text) {
    return typeof text === 'string' && versionPattern.test(text);
}

/** The version that the command line tool is built with. The other files must agree with it. */
export function readCargoVersion() {
    return readPatternVersion(cargoTomlPath, cargoTomlVersionPattern);
}

/**
 * The version of this release. A workflow names it in INVOICEGEN_VERSION from the tag, and on a
 * developer's machine it comes from Cargo.toml.
 */
export function readReleaseVersion() {
    const versionFromEnvironment = process.env.INVOICEGEN_VERSION;
    if (versionFromEnvironment === undefined) return readCargoVersion();
    if (!isVersion(versionFromEnvironment)) {
        const value = JSON.stringify(versionFromEnvironment);
        throw new Error(`INVOICEGEN_VERSION must look like 1.2.3, got ${value}`);
    }
    return versionFromEnvironment;
}

/**
 * The version that the website shows. Vercel can be set to leave the Rust sources out of a
 * deployment, and package.json is there in any case, so it stands in for Cargo.toml.
 */
export function readSiteVersion() {
    if (existsSync(cargoTomlPath)) return readCargoVersion();
    const { version } = readJSON(packagePath);
    if (!isVersion(version)) {
        throw new Error(
            'package.json does not contain a release version, and Cargo.toml is missing',
        );
    }
    return version;
}

export function packageManifestPath(directoryName) {
    assert(directoryName.length > 0, 'a package needs a directory name');
    return join(repositoryDirectory, 'npm', directoryName, 'package.json');
}

export function packageDirectoryNames() {
    return [...platforms.map((platform) => platform.directoryName), wrapperDirectoryName];
}

/** Sets the version of a package, and of the platform packages when it is the wrapper. */
export function packageManifestWithVersion(manifest, version) {
    assert(isVersion(version), `not a version: ${version}`);
    assert(typeof manifest.version === 'string', 'a package manifest must have a version');
    const manifestNext = { ...manifest, version };
    if (manifest.optionalDependencies) {
        const names = Object.keys(manifest.optionalDependencies);
        manifestNext.optionalDependencies = Object.fromEntries(
            names.map((name) => [name, version]),
        );
    }
    return manifestNext;
}

/** Lists every place that holds the version, with what it says now. */
export function readVersions() {
    const versions = [];
    for (const { path, pattern } of patternFiles()) {
        versions.push({ path, field: 'version', version: readPatternVersion(path, pattern) });
    }
    for (const path of manifestPaths()) {
        const manifest = readJSON(path);
        versions.push({ path, field: 'version', version: manifest.version });
        const dependencies = Object.entries(manifest.optionalDependencies ?? {});
        for (const [name, version] of dependencies) {
            versions.push({ path, field: `optionalDependencies ${name}`, version });
        }
    }
    assert(versions.length === 13, `expected 13 versions in 9 files, got ${versions.length}`);
    return versions;
}

/** Gives the new text of every file that holds the version. It writes nothing. */
export function filesWithVersion(version) {
    assert(isVersion(version), `not a version: ${version}`);
    const files = patternFiles().map(({ path, pattern }) => ({
        path,
        text: readText(path).replace(pattern, version),
    }));
    for (const path of manifestPaths()) {
        const manifest = packageManifestWithVersion(readJSON(path), version);
        files.push({ path, text: formatJSON(manifest) });
    }
    return files;
}

function patternFiles() {
    return [
        { path: cargoTomlPath, pattern: cargoTomlVersionPattern },
        { path: join(repositoryDirectory, 'Cargo.lock'), pattern: cargoLockVersionPattern },
        { path: formulaPath, pattern: formulaVersionPattern },
    ];
}

function manifestPaths() {
    return [packagePath, ...packageDirectoryNames().map(packageManifestPath)];
}

function readPatternVersion(path, pattern) {
    const version = readText(path).match(pattern)?.[0];
    assert(isVersion(version), `${path} does not contain a version such as 1.2.3`);
    return version;
}
