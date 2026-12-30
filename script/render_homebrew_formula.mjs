#!/usr/bin/env node
/**
 * Writes the Homebrew formula of a release to dist/homebrew, for the tap repository.
 *
 * Formula/invoicegen.rb is a template. The checksum of a tag's source archive is known only once
 * the tag exists, and by then the archive already contains the template, so the checksum can never
 * be in it. The workflow computes it and passes it in INVOICEGEN_SOURCE_SHA256.
 */

import { join } from 'node:path';
import {
    formulaChecksumPlaceholder,
    formulaPath,
    readReleaseVersion,
} from './release_metadata.mjs';
import { assert, readText, repositoryDirectory, runMain, writeText } from './shared.mjs';

await runMain(main);

function main() {
    const version = readReleaseVersion();
    const sha256 = readSourceChecksum();

    const template = readText(formulaPath);
    assert(
        template.includes(formulaChecksumPlaceholder),
        `the formula template must contain ${formulaChecksumPlaceholder}`,
    );
    const formula = template
        .replaceAll(/v\d+\.\d+\.\d+/g, `v${version}`)
        .replaceAll(formulaChecksumPlaceholder, sha256);
    assert(formula.includes(`/v${version}.tar.gz"`), `the formula must download v${version}`);
    assert(formula.includes(`sha256 "${sha256}"`), 'the formula must contain the checksum');

    const outputPath = join(repositoryDirectory, 'dist', 'homebrew', 'invoicegen.rb');
    writeText(outputPath, formula);
    console.log(`Rendered ${outputPath}`);
}

function readSourceChecksum() {
    const sha256 = process.env.INVOICEGEN_SOURCE_SHA256;
    if (!sha256) throw new Error('INVOICEGEN_SOURCE_SHA256 is required');
    if (!/^[0-9a-f]{64}$/.test(sha256)) {
        throw new Error('INVOICEGEN_SOURCE_SHA256 must be 64 lowercase hexadecimal digits');
    }
    return sha256;
}
