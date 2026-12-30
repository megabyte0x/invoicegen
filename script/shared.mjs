/**
 * What every script here needs: assertions, bounded file access and bounded child processes.
 *
 * It uses only modules that come with Node, because the release workflow runs these scripts
 * without installing any package first.
 */

import { spawnSync } from 'node:child_process';
import {
    chmodSync,
    copyFileSync,
    cpSync,
    existsSync,
    mkdirSync,
    readFileSync,
    readdirSync,
    rmSync,
    statSync,
    writeFileSync,
} from 'node:fs';
import { dirname, isAbsolute, join, relative, resolve } from 'node:path';

const MINUTE_MS = 60 * 1000;

export const TIMEOUT_QUERY_MS = MINUTE_MS;
export const TIMEOUT_BUILD_MS = 30 * MINUTE_MS;

/** The largest text file here is the lock file. The largest file is a release binary. */
const TEXT_BYTES_MAX = 4 * 1024 * 1024;
const FILE_BYTES_MAX = 128 * 1024 * 1024;
const WALK_FILES_COUNT_MAX = 1_000;
const OUTPUT_BYTES_MAX = 4 * 1024 * 1024;

export const repositoryDirectory = resolve(import.meta.dirname, '..');

/**
 * Stops the script when something that must hold does not hold. Every script here is a step of a
 * release, and a step that stops is cheaper than an artifact that is wrong.
 */
export function assert(condition, message) {
    if (typeof message !== 'string' || message.length === 0) {
        throw new Error('assert needs a message that says what must hold');
    }
    if (typeof condition !== 'boolean') {
        throw new Error(`assert needs a true or false condition: ${message}`);
    }
    if (!condition) throw new Error(message);
}

assert(TIMEOUT_QUERY_MS < TIMEOUT_BUILD_MS, 'a query must time out before a build does');
assert(TEXT_BYTES_MAX < FILE_BYTES_MAX, 'a text file must be smaller than the largest file');

/**
 * Runs a script and prints a problem as one readable line. A stack trace hides the sentence that
 * says what to do, so it is shown only when DEBUG is set.
 */
export async function runMain(main) {
    assert(typeof main === 'function', 'runMain needs a function');
    try {
        await main();
    } catch (error) {
        const message = error instanceof Error ? error.message : String(error);
        console.error(`error: ${message}`);
        if (process.env.DEBUG && error instanceof Error) console.error(error.stack);
        process.exitCode = 1;
    }
}

/** Gives the path as a person in the repository would write it. */
export function pathLabel(path) {
    assert(isAbsolute(path), `path must be absolute: ${path}`);
    return relative(repositoryDirectory, path) || '.';
}

export function readText(path) {
    assert(isAbsolute(path), `path must be absolute: ${path}`);
    assert(existsSync(path), `missing file: ${pathLabel(path)}`);
    const bytesCount = statSync(path).size;
    assert(bytesCount <= TEXT_BYTES_MAX, `${pathLabel(path)} is too large: ${bytesCount} bytes`);
    return readFileSync(path, { encoding: 'utf8' });
}

export function readBytes(path) {
    assert(isAbsolute(path), `path must be absolute: ${path}`);
    assert(existsSync(path), `missing file: ${pathLabel(path)}`);
    const bytesCount = statSync(path).size;
    assert(bytesCount <= FILE_BYTES_MAX, `${pathLabel(path)} is too large: ${bytesCount} bytes`);
    return readFileSync(path);
}

export function readJSON(path) {
    const text = readText(path);
    let value;
    try {
        value = JSON.parse(text);
    } catch (error) {
        throw new Error(`${pathLabel(path)} is not valid JSON: ${error.message}`, { cause: error });
    }
    assert(value !== null && typeof value === 'object', `${pathLabel(path)} must hold an object`);
    return value;
}

/** Writes a file and creates the directory that it goes in. */
export function writeText(path, text) {
    assert(isAbsolute(path), `path must be absolute: ${path}`);
    assert(typeof text === 'string', `the text for ${pathLabel(path)} must be a string`);
    assert(text.length > 0, `refusing to write an empty ${pathLabel(path)}`);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, text, { encoding: 'utf8' });
}

/** The format that npm itself writes, so that a file changed by npm and by us looks the same. */
export function formatJSON(value) {
    assert(value !== null && typeof value === 'object', 'formatJSON needs an object');
    return `${JSON.stringify(value, null, 2)}\n`;
}

export function copyExecutable(source, target) {
    assert(existsSync(source), `missing file: ${pathLabel(source)}`);
    assert(source !== target, `cannot copy ${pathLabel(source)} onto itself`);
    mkdirSync(dirname(target), { recursive: true });
    copyFileSync(source, target);
    // An artifact that was uploaded and downloaded in a workflow has lost this permission.
    chmodSync(target, 0o755);
}

export function copyDirectory(source, target) {
    assert(existsSync(source), `missing directory: ${pathLabel(source)}`);
    assert(source !== target, `cannot copy ${pathLabel(source)} onto itself`);
    cpSync(source, target, { recursive: true, force: true, errorOnExist: false });
}

/** Deletes a directory of generated files, so that nothing from an earlier run is left in it. */
export function removeOutputDirectory(path) {
    const outputDirectory = join(repositoryDirectory, 'dist');
    assert(path.startsWith(join(outputDirectory, '/')), `${path} must be inside dist`);
    rmSync(path, { recursive: true, force: true });
    assert(!existsSync(path), `could not remove ${pathLabel(path)}`);
}

/**
 * Lists every file below a directory, sorted. The directories still to visit are kept in a list
 * in place of recursion, and the walk stops at a fixed number of files.
 */
export function listFiles(directory) {
    assert(isAbsolute(directory), `path must be absolute: ${directory}`);
    assert(existsSync(directory), `missing directory: ${pathLabel(directory)}`);
    const directoriesPending = [directory];
    const files = [];
    while (directoriesPending.length > 0) {
        const directoryCurrent = directoriesPending.pop();
        for (const entry of readdirSync(directoryCurrent, { withFileTypes: true })) {
            const path = join(directoryCurrent, entry.name);
            if (entry.isDirectory()) {
                directoriesPending.push(path);
            } else {
                files.push(path);
            }
        }
        const pathsCount = files.length + directoriesPending.length;
        assert(pathsCount <= WALK_FILES_COUNT_MAX, `too many files in ${pathLabel(directory)}`);
    }
    return files.sort();
}

/** Runs a command that shows its own output, and stops the script when the command fails. */
export function runCommand(command, commandArguments, { timeoutMs }) {
    const result = spawnCommand(command, commandArguments, {
        timeoutMs,
        environment: {},
        stdio: 'inherit',
    });
    if (result.status !== 0) {
        const reason = result.status ?? result.signal ?? 'an unknown status';
        throw new Error(`${command} ${commandArguments.join(' ')} failed with ${reason}`);
    }
}

/**
 * Runs a command and returns how it ended and what it printed. The caller decides what a failure
 * means. The command sees this script's environment with the changes in `environment`, where
 * undefined removes a variable.
 */
export function queryCommand(command, commandArguments, { timeoutMs, environment = {} }) {
    const { status, signal, stdout, stderr } = spawnCommand(command, commandArguments, {
        timeoutMs,
        environment,
        stdio: ['ignore', 'pipe', 'pipe'],
    });
    assert(typeof stdout === 'string', `${command} must give text on standard output`);
    assert(typeof stderr === 'string', `${command} must give text on standard error`);
    return { status, signal, stdout, stderr };
}

function spawnCommand(command, commandArguments, { timeoutMs, environment, stdio }) {
    assert(command.length > 0, 'a command needs a name');
    assert(Array.isArray(commandArguments), 'command arguments must be a list');
    assert(timeoutMs > 0, 'a command needs a time limit');
    const result = spawnSync(command, commandArguments, {
        cwd: repositoryDirectory,
        encoding: 'utf8',
        env: { ...process.env, ...environment },
        maxBuffer: OUTPUT_BYTES_MAX,
        shell: false,
        stdio,
        timeout: timeoutMs,
    });
    if (result.error?.code === 'ETIMEDOUT') {
        throw new Error(`${command} did not finish within ${timeoutMs / 1000} seconds`);
    }
    if (result.error) {
        throw new Error(`could not run ${command}: ${result.error.message}`, {
            cause: result.error,
        });
    }
    return result;
}
