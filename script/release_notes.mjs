#!/usr/bin/env node
/**
 * Prints the notes of one version from the changelog, for the text of a GitHub release:
 *
 *   node script/release_notes.mjs 1.2.3 [path of the changelog]
 *
 * A version starts at a heading such as `## 1.2.3 - 2026-01-31` and ends at the next one.
 */

import { join, resolve } from 'node:path';
import { isVersion } from './release_metadata.mjs';
import { assert, readText, repositoryDirectory, runMain } from './shared.mjs';

const headingPattern = /^## (\d+\.\d+\.\d+) - (\d{4}-\d{2}-\d{2})$/;

await runMain(main);

function main() {
    const [version, changelogArgument, ...rest] = process.argv.slice(2);
    if (!isVersion(version) || rest.length > 0) {
        throw new Error('give a version such as 1.2.3: node script/release_notes.mjs 1.2.3');
    }
    const changelogPath = changelogArgument
        ? resolve(changelogArgument)
        : join(repositoryDirectory, 'CHANGELOG.md');
    const notes = findNotes(readText(changelogPath), version);
    assert(notes.length > 0, `the notes of ${version} must not be empty`);
    console.log(notes);
}

function findNotes(changelog, version) {
    const lines = changelog.split(/\r?\n/);
    const headings = findHeadings(lines);
    const matches = headings.filter((heading) => heading.version === version);
    if (matches.length === 0) {
        throw new Error(`the changelog has no heading like "## ${version} - 2026-01-31"`);
    }
    if (matches.length > 1) throw new Error(`the changelog has ${matches.length} of ${version}`);

    const [{ index }] = matches;
    const headingNext = headings.find((heading) => heading.index > index);
    const notes = lines
        .slice(index + 1, headingNext?.index ?? lines.length)
        .join('\n')
        .trim();
    if (notes.length === 0) throw new Error(`the changelog says nothing about ${version}`);
    return notes;
}

/**
 * A heading that starts with a number but is not complete is an error. If it were skipped, the
 * notes of that version would be printed as part of the version above it.
 */
function findHeadings(lines) {
    const headings = [];
    for (const [index, line] of lines.entries()) {
        const version = line.match(headingPattern)?.[1];
        if (version !== undefined) {
            headings.push({ index, version });
        } else if (/^## \[?v?\d/.test(line)) {
            throw new Error(
                `line ${index + 1} of the changelog must look like "## 1.2.3 - 2026-01-31", ` +
                    `got ${JSON.stringify(line)}`,
            );
        }
    }
    return headings;
}
