#!/usr/bin/env node
/**
 * Checks everything that a release takes from the repository, before anything is built: the
 * version in every file, the npm packages, the launcher, the formula and the publish workflow.
 *
 * It runs in the release workflow without any package installed.
 */

import { copyFileSync, mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { isDeepStrictEqual } from 'node:util';
import {
    binaryName,
    formulaChecksumPlaceholder,
    formulaPath,
    legalFileNames,
    packageManifestPath,
    packageScope,
    platforms,
    readCargoVersion,
    readReleaseVersion,
    readVersions,
    wrapperDirectoryName,
} from './release_metadata.mjs';
import {
    TIMEOUT_QUERY_MS,
    assert,
    pathLabel,
    queryCommand,
    readJSON,
    readText,
    repositoryDirectory,
    runMain,
} from './shared.mjs';
import { verifyLauncher } from './verify_npm_launcher.mjs';

await runMain(main);

async function main() {
    const version = readCargoVersion();
    verifyVersionsAgree(version);
    verifyTag(version);
    verifyWrapperPackage();
    for (const platform of platforms) verifyPlatformPackage(platform);
    await verifyLauncher();
    verifyFormula(version);
    verifyNotices();
    verifySiteSources();
    verifySiteVersionFallback(version);
    verifyPublishWorkflow();
    verifyPublishScript();
    console.log('CLI packaging metadata is ready.');
}

/** Lists every file that is wrong at once, so that one run shows all the work that is left. */
function verifyVersionsAgree(version) {
    const disagreements = readVersions()
        .filter((entry) => entry.version !== version)
        .map((entry) => `  ${pathLabel(entry.path)} ${entry.field}: ${entry.version}`);
    if (disagreements.length > 0) {
        throw new Error(
            `Cargo.toml has version ${version}, and these do not:\n${disagreements.join('\n')}\n` +
                'Set all of them with: node script/set_version.mjs <version>',
        );
    }
}

/** A tag that does not match would publish this version's code under another version's name. */
function verifyTag(version) {
    const versionReleased = readReleaseVersion();
    if (versionReleased !== version) {
        throw new Error(`the release is ${versionReleased}, but the repository has ${version}`);
    }
    if (process.env.GITHUB_REF_TYPE !== 'tag') return;
    const tag = process.env.GITHUB_REF_NAME;
    if (tag !== `v${version}`) {
        throw new Error(`the tag is ${tag}, but the version in the repository is ${version}`);
    }
}

function verifyWrapperPackage() {
    const manifest = readJSON(packageManifestPath(wrapperDirectoryName));
    verifyCommonFields(manifest, wrapperDirectoryName);
    assert(manifest.bin?.invoicegen === 'bin/invoicegen.js', 'the wrapper must install invoicegen');
    assert(
        manifest.homepage === 'https://invoicegen.megabyte.sh/cli',
        'the wrapper must link to the page about the command line tool',
    );
    assert(
        manifest.keywords?.includes('invoice') === true,
        'the wrapper should be found by the keyword invoice',
    );
    assertEqual(manifest.files, ['bin/', 'README.md'], 'the files of the wrapper');
    assertEqual(
        Object.keys(manifest.optionalDependencies ?? {}).sort(),
        platforms.map((platform) => `${packageScope}/${platform.directoryName}`).sort(),
        'the platform packages of the wrapper',
    );

    const readme = readText(join(repositoryDirectory, 'npm', wrapperDirectoryName, 'README.md'));
    for (const command of ['npm install -g @megabyte0x/invoicegen', 'invoicegen --help']) {
        assert(readme.includes(command), `the npm README must show: ${command}`);
    }
}

function verifyPlatformPackage({ directoryName, os, cpu }) {
    const manifest = readJSON(packageManifestPath(directoryName));
    verifyCommonFields(manifest, directoryName);
    assertEqual(manifest.os, [os], `the operating system of ${directoryName}`);
    assertEqual(manifest.cpu, [cpu], `the processor of ${directoryName}`);
    const files = [`bin/${binaryName}`, ...legalFileNames];
    assertEqual(manifest.files, files, `the files of ${directoryName}`);
}

function verifyCommonFields(manifest, directoryName) {
    const name = `${packageScope}/${directoryName}`;
    assert(manifest.name === name, `${directoryName} must be named ${name}`);
    assert(manifest.license === 'Apache-2.0', `${name} must have the license Apache-2.0`);
    assert(manifest.publishConfig?.access === 'public', `${name} must be a public package`);
    // npm trusted publishing compares this field with the repository that the workflow runs in.
    assertEqual(
        manifest.repository,
        { type: 'git', url: 'git+ssh://git@github.com/megabyte0x/invoicegen.git' },
        `the repository of ${name}`,
    );
}

function verifyFormula(version) {
    const formula = readText(formulaPath);
    for (const text of [
        'class Invoicegen < Formula',
        'depends_on "rust" => :build',
        'system "cargo", "install"',
        `/archive/refs/tags/v${version}.tar.gz"`,
        // A real checksum here would be of some earlier tag, and rendering would keep it.
        `sha256 "${formulaChecksumPlaceholder}"`,
    ]) {
        assert(formula.includes(text), `the formula must contain: ${text}`);
    }
}

/** The notices are those of one version of pdfc. Another version may have others. */
function verifyNotices() {
    const manifest = readText(join(repositoryDirectory, 'Cargo.toml'));
    const pdfcVersion = manifest.match(/^pdfc = \{ version = "=([^"]+)"/m)?.[1];
    assert(pdfcVersion !== undefined, 'Cargo.toml must name one exact version of pdfc');
    const notices = readText(join(repositoryDirectory, 'THIRD-PARTY-NOTICES'));
    assert(
        notices.includes(`notices of pdfc ${pdfcVersion}:`),
        `THIRD-PARTY-NOTICES must hold the notices of pdfc ${pdfcVersion}`,
    );
}

function verifySiteSources() {
    const page = readText(join(repositoryDirectory, 'site', 'index.html'));
    assert(
        page.includes('__INVOICEGEN_VERSION__'),
        'the site must take its version from the build',
    );
    assert(!/\bv\d+\.\d+\.\d+/.test(page), 'the site must not name a release version itself');
    assert(!/discounts?/i.test(page), 'the site must not promise discounts, which do not exist');
    const configuration = readText(join(repositoryDirectory, 'vite.config.ts'));
    assert(configuration.includes('readSiteVersion()'), 'Vite must read the version of the site');
}

/** Vercel can leave the Rust sources out of a deployment, and the site must still build there. */
function verifySiteVersionFallback(version) {
    const directory = mkdtempSync(join(tmpdir(), 'invoicegen-site-version-'));
    try {
        mkdirSync(join(directory, 'script'));
        for (const path of ['package.json', 'script/shared.mjs', 'script/release_metadata.mjs']) {
            copyFileSync(join(repositoryDirectory, path), join(directory, path));
        }
        const modulePath = join(directory, 'script', 'release_metadata.mjs');
        const program =
            'const { pathToFileURL } = await import("node:url");' +
            'const metadata = await import(pathToFileURL(process.argv[1]));' +
            'process.stdout.write(metadata.readSiteVersion());';
        const { status, stdout, stderr } = queryCommand(
            process.execPath,
            ['--input-type=module', '--eval', program, modulePath],
            { timeoutMs: TIMEOUT_QUERY_MS },
        );
        assert(status === 0, `the site must build without Cargo.toml: ${stderr}`);
        assert(stdout === version, `without Cargo.toml the site shows ${stdout}`);
    } finally {
        rmSync(directory, { recursive: true, force: true });
    }
}

function verifyPublishWorkflow() {
    const path = join(repositoryDirectory, '.github', 'workflows', 'publish.yml');
    const workflow = readText(path);
    for (const [text, reason] of [
        ['id-token: write', 'npm trusted publishing needs an identity token'],
        ['actions/setup-node@v7', 'npm trusted publishing needs a recent npm'],
        ['node-version: "24"', 'npm trusted publishing needs Node 24'],
        ['NPM_CONFIG_PROVENANCE', 'packages are published with provenance'],
        ['HOMEBREW_TAP_TOKEN', 'the workflow updates the Homebrew tap'],
        ['node script/publish_npm_packages.mjs', 'the publish script can be run again safely'],
        ['npm_publish_dry_run', 'a person can start a dry run'],
        ['NPM_PUBLISH_DRY_RUN', 'the publish script must know that it is a dry run'],
    ]) {
        assert(workflow.includes(text), `publish.yml must contain ${text}: ${reason}`);
    }
    // Trusted publishing replaces every long-lived token.
    for (const text of ['NODE_AUTH_TOKEN', 'NPM_TOKEN', '//registry.npmjs.org/:_authToken']) {
        assert(!workflow.includes(text), `publish.yml must not contain ${text}`);
    }
}

function verifyPublishScript() {
    const script = readText(join(repositoryDirectory, 'script', 'publish_npm_packages.mjs'));
    assert(script.includes('npm view'), 'the publish script must skip a published version');
    assert(script.includes('NPM_PUBLISH_DRY_RUN'), 'the publish script must support a dry run');
    assert(!script.includes('_authToken'), 'the publish script must not write a token');
}

function assertEqual(actual, expected, label) {
    const message = `${label} must be ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`;
    assert(isDeepStrictEqual(actual, expected), message);
}
