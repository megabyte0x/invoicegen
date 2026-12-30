#!/usr/bin/env node
/**
 * Sets the version of the next release in every file that holds it:
 *
 *   node script/set_version.mjs 1.2.3
 */

import {
    filesWithVersion,
    isVersion,
    readCargoVersion,
    readVersions,
} from './release_metadata.mjs';
import { assert, pathLabel, runMain, writeText } from './shared.mjs';

await runMain(main);

function main() {
    const version = readVersionArgument(process.argv.slice(2));
    const versionBefore = readCargoVersion();

    // Every new text is computed before the first write, so a file that cannot be read or matched
    // stops the script while all files still agree.
    const files = filesWithVersion(version);
    for (const { path, text } of files) writeText(path, text);

    for (const { path, field, version: versionWritten } of readVersions()) {
        assert(versionWritten === version, `${pathLabel(path)} ${field} is ${versionWritten}`);
    }
    console.log(`Set the version from ${versionBefore} to ${version} in:`);
    for (const { path } of files) console.log(`  ${pathLabel(path)}`);
}

function readVersionArgument(commandArguments) {
    const [version] = commandArguments;
    if (commandArguments.length !== 1 || !isVersion(version)) {
        throw new Error('give one version such as 1.2.3: node script/set_version.mjs 1.2.3');
    }
    return version;
}
