import type { ReactElement } from 'react';
import { useEffect, useRef, useState } from 'react';
import { agentPrompt } from '../data/siteContent';
import {
    type CommandId,
    invoiceAtStart,
    isCommandDone,
    runCommand,
    type SampleInvoice,
} from '../sampleInvoice';
import { CommandList } from './CommandList';
import { CopyCommand } from './CopyCommand';
import { InvoiceSheet } from './InvoiceSheet';

/** The change reaches the invoice when it has gone along the line, see .wire in styles.css. */
const WRITE_MS = 380;

/** Runs real commands on a sample invoice, to show that the app and the tool share one file. */
export function SharedStore(): ReactElement {
    const { invoice, invoiceShown, writesCount, run, restart } = useSampleInvoice();

    return (
        <section className="shared section" id="overview" aria-labelledby="overview-title">
            <div className="wrap">
                <h2 id="overview-title">The app and the command line share one file.</h2>
                <p className="section-lede">
                    Run a command and watch the invoice change. What you do in one shows up in the
                    other.
                </p>
                <div className="bench">
                    <CommandList invoice={invoice} onRun={run} onRestart={restart} />
                    <Wires writesCount={writesCount} />
                    <InvoiceSheet invoice={invoiceShown} />
                </div>
                <div className="agent">
                    <div>
                        <h3>Or let an agent do it</h3>
                        <p>Give this to your coding agent. It installs the skill and starts.</p>
                    </div>
                    <CopyCommand text={agentPrompt} label="the prompt for your agent" />
                </div>
            </div>
        </section>
    );
}

interface SampleInvoiceState {
    /** The invoice after every command so far. */
    readonly invoice: SampleInvoice;
    /** The same, once the last change has reached the sheet. */
    readonly invoiceShown: SampleInvoice;
    readonly writesCount: number;
    readonly run: (id: CommandId) => void;
    readonly restart: () => void;
}

function useSampleInvoice(): SampleInvoiceState {
    const [invoice, setInvoice] = useState(invoiceAtStart);
    const [invoiceShown, setInvoiceShown] = useState(invoiceAtStart);
    const [writesCount, setWritesCount] = useState(0);
    const writeTimer = useRef<number | undefined>(undefined);

    useEffect(() => () => window.clearTimeout(writeTimer.current), []);

    function run(id: CommandId): void {
        if (isCommandDone(invoice, id)) return;
        const invoiceNext = runCommand(invoice, id);
        const isStill = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        setInvoice(invoiceNext);
        setWritesCount((count) => count + 1);
        // A second command before the first has arrived takes the first one's change with it.
        window.clearTimeout(writeTimer.current);
        writeTimer.current = window.setTimeout(
            () => setInvoiceShown(invoiceNext),
            isStill ? 0 : WRITE_MS,
        );
    }

    function restart(): void {
        window.clearTimeout(writeTimer.current);
        setInvoice(invoiceAtStart);
        setInvoiceShown(invoiceAtStart);
        setWritesCount(0);
    }

    return { invoice, invoiceShown, writesCount, run, restart };
}

/** The line that is under the app icon. A new key starts its animation again. */
function Wires({ writesCount }: { readonly writesCount: number }): ReactElement {
    const className = writesCount > 0 ? 'wires is-writing' : 'wires';
    return (
        <div className={className} key={writesCount}>
            <span className="wire wire-in" aria-hidden="true" />
            <span className="file-name">~/Documents/InvoiceGen/store.json</span>
            <span className="wire wire-out" aria-hidden="true" />
        </div>
    );
}
