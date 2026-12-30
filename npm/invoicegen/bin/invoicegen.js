#!/usr/bin/env node
/**
 * Starts the native InvoiceGen binary that npm installed for this machine.
 *
 * The launcher adds nothing of its own: the arguments, the terminal, the exit code and the signals
 * are those of the binary, so a script cannot tell the two apart. It has no dependencies and stays
 * with syntax that old versions of Node read, because it runs on whatever Node a person has.
 */

'use strict';

const { spawn } = require('node:child_process');
const { existsSync } = require('node:fs');
const { constants } = require('node:os');
const { resolve } = require('node:path');

const binaryName = 'invoicegen-rs';
const platformsSupported = ['darwin-arm64', 'darwin-x64', 'linux-arm64', 'linux-x64'];
const signalsForwarded = ['SIGHUP', 'SIGINT', 'SIGTERM'];

main();

function main() {
    let binaryPath;
    try {
        binaryPath = findBinary();
    } catch (error) {
        stop(error.message);
        return;
    }

    const child = spawn(binaryPath, process.argv.slice(2), { stdio: 'inherit', shell: false });
    // Without this, stopping the launcher would leave the binary running on its own.
    for (const signal of signalsForwarded) process.on(signal, () => child.kill(signal));
    child.on('error', (error) => stop(`Could not run ${binaryPath}: ${error.message}`));
    child.on('exit', finish);
}

/** Ends the way the binary ended: with its exit code, or by the signal that stopped it. */
function finish(exitCode, signal) {
    if (signal === null) {
        process.exit(exitCode);
    } else {
        // Node ignores some signals, so this is the code that a shell gives for the same end.
        process.exitCode = 128 + constants.signals[signal];
        for (const signalForwarded of signalsForwarded) process.removeAllListeners(signalForwarded);
        process.kill(process.pid, signal);
    }
}

function findBinary() {
    if (process.env.INVOICEGEN_RS_BINARY) return process.env.INVOICEGEN_RS_BINARY;

    const platform = `${process.platform}-${process.arch}`;
    if (!platformsSupported.includes(platform)) {
        throw new Error(
            `Unsupported platform ${platform}. ` +
                'Build from source with cargo install --path . or set INVOICEGEN_RS_BINARY.',
        );
    }

    const packageName = `@megabyte0x/invoicegen-${platform}`;
    try {
        return require.resolve(`${packageName}/bin/${binaryName}`);
    } catch (error) {
        if (error.code !== 'MODULE_NOT_FOUND') throw error;
    }

    // In the repository there is no platform package, and the binary is where Cargo puts it.
    const developmentPath = resolve(__dirname, '../../../target/release', binaryName);
    if (existsSync(developmentPath)) return developmentPath;
    throw new Error(
        `Could not find native InvoiceGen binary package ${packageName}. ` +
            'Reinstall @megabyte0x/invoicegen or set INVOICEGEN_RS_BINARY.',
    );
}

function stop(message) {
    console.error(message);
    process.exitCode = 1;
}
