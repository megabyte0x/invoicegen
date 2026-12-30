/**
 * Runs the npm launcher the way npm runs it, and checks that a script cannot tell it from the
 * binary itself. Node stands in for the binary, because it is on every machine that can run this
 * and can be told how to end.
 */

import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { copyFileSync, mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import {
    TIMEOUT_QUERY_MS,
    assert,
    queryCommand,
    readText,
    repositoryDirectory,
} from './shared.mjs';

const launcherPath = join(repositoryDirectory, 'npm', 'invoicegen', 'bin', 'invoicegen.js');

export async function verifyLauncher() {
    const source = readText(launcherPath);
    assert(source.startsWith('#!/usr/bin/env node\n'), 'npm must be able to run the launcher');

    const output = runLauncher(['--print', 'process.argv.slice(1).join("|")', 'a b', '$HOME', '']);
    assert(output.status === 0, `the launcher must succeed with the binary: ${output.stderr}`);
    assert(output.stdout === 'a b|$HOME|\n', `arguments must arrive unchanged: ${output.stdout}`);

    const failure = runLauncher(['--eval', 'process.exit(7)']);
    assert(failure.status === 7, `the exit code must be passed on, got ${failure.status}`);

    const interrupted = runLauncher(['--eval', 'process.kill(process.pid, "SIGTERM")']);
    assert(interrupted.signal === 'SIGTERM', 'the launcher must end by the signal of the binary');

    await verifySignalReachesBinary();
    verifyMissingBinary();
    verifyMissingPackage();
}

function runLauncher(launcherArguments) {
    return queryCommand(process.execPath, [launcherPath, ...launcherArguments], {
        timeoutMs: TIMEOUT_QUERY_MS,
        environment: { INVOICEGEN_RS_BINARY: process.execPath },
    });
}

/** The binary here handles the signal, so its exit code shows that it got it. */
async function verifySignalReachesBinary() {
    const program =
        'process.on("SIGTERM", () => process.exit(9));' +
        `setTimeout(() => process.exit(1), ${TIMEOUT_QUERY_MS});` +
        'console.log("ready");';
    const launcher = spawn(process.execPath, [launcherPath, '--eval', program], {
        env: { ...process.env, INVOICEGEN_RS_BINARY: process.execPath },
        stdio: ['ignore', 'pipe', 'inherit'],
        timeout: TIMEOUT_QUERY_MS,
        killSignal: 'SIGKILL',
    });
    const exited = once(launcher, 'exit');
    await Promise.race([once(launcher.stdout, 'data'), exited]);
    launcher.kill('SIGTERM');
    const [status] = await exited;
    assert(status === 9, `a signal to the launcher must reach the binary, got ${status}`);
}

function verifyMissingBinary() {
    const { status, stderr } = queryCommand(process.execPath, [launcherPath], {
        timeoutMs: TIMEOUT_QUERY_MS,
        environment: { INVOICEGEN_RS_BINARY: join(repositoryDirectory, 'no-such-binary') },
    });
    assert(status === 1, `a binary that cannot run must give exit code 1, got ${status}`);
    assert(stderr.startsWith('Could not run '), `the message must say what is wrong: ${stderr}`);
}

/** A copy outside the repository finds neither a platform package nor Cargo's own output. */
function verifyMissingPackage() {
    const directory = mkdtempSync(join(tmpdir(), 'invoicegen-launcher-'));
    try {
        const binaryDirectory = join(directory, 'npm', 'invoicegen', 'bin');
        mkdirSync(binaryDirectory, { recursive: true });
        const copyPath = join(binaryDirectory, 'invoicegen.js');
        copyFileSync(launcherPath, copyPath);
        const { status, stderr } = queryCommand(process.execPath, [copyPath], {
            timeoutMs: TIMEOUT_QUERY_MS,
            environment: { INVOICEGEN_RS_BINARY: undefined },
        });
        assert(status === 1, `a missing package must give exit code 1, got ${status}`);
        assert(
            /INVOICEGEN_RS_BINARY\.\n$/.test(stderr),
            `the message must say what to do: ${stderr}`,
        );
        assert(!stderr.includes('    at '), 'a missing package must not print a stack trace');
    } finally {
        rmSync(directory, { recursive: true, force: true });
    }
}
