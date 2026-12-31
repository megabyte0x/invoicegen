import { Fragment, type ReactElement } from 'react';
import {
    type CommandId,
    invoiceAtStart,
    isCommandDone,
    type SampleCommand,
    sampleCommands,
    type SampleInvoice,
} from '../sampleInvoice';

interface CommandListProps {
    readonly invoice: SampleInvoice;
    readonly onRun: (id: CommandId) => void;
    readonly onRestart: () => void;
}

export function CommandList({ invoice, onRun, onRestart }: CommandListProps): ReactElement {
    const isAtStart = invoice === invoiceAtStart;

    return (
        <div className="terminal" role="group" aria-label="Commands to run on the sample invoice">
            {sampleCommands.map((command) => (
                <Command
                    key={command.id}
                    command={command}
                    isDone={isCommandDone(invoice, command.id)}
                    onRun={onRun}
                />
            ))}
            <div className="terminal-foot">
                <span>Sample data. Nothing is installed or saved.</span>
                <button
                    className="restart"
                    type="button"
                    aria-disabled={isAtStart}
                    onClick={onRestart}
                >
                    Start over
                </button>
            </div>
        </div>
    );
}

interface CommandProps {
    readonly command: SampleCommand;
    readonly isDone: boolean;
    readonly onRun: (id: CommandId) => void;
}

/** It stays focusable when it is done, so that someone on a keyboard does not lose their place. */
function Command({ command, isDone, onRun }: CommandProps): ReactElement {
    return (
        <button
            className="command"
            type="button"
            aria-disabled={isDone}
            onClick={() => onRun(command.id)}
        >
            <span className="command-label">{command.label}</span>
            <span className="command-run">
                {isDone ? 'Done' : 'Run'}
                <svg viewBox="0 0 24 24" aria-hidden="true">
                    <path d={isDone ? 'm5 12 5 5L20 7' : 'M20 5v6a4 4 0 0 1-4 4H5m5-5-5 5 5 5'} />
                </svg>
            </span>
            <code>
                {command.text.split(' ').map((word) => (
                    <Fragment key={word}>
                        <span>{word}</span>{' '}
                    </Fragment>
                ))}
            </code>
            <code className="command-output" aria-hidden={!isDone}>
                {command.output}
            </code>
        </button>
    );
}
