import type { ReactElement } from 'react';
import {
    addedItem,
    balanceMinorUnits,
    formatAmount,
    invoiceAtStart,
    invoiceNumber,
    itemTotalMinorUnits,
    sampleItems,
    type SampleInvoice,
    type SampleItem,
    totalMinorUnits,
} from '../sampleInvoice';

interface InvoiceSheetProps {
    readonly invoice: SampleInvoice;
}

/** Drawn after the app's own page, see Sources/InvoiceGenApp/Views/InvoiceDocumentPageView.swift. */
export function InvoiceSheet({ invoice }: InvoiceSheetProps): ReactElement {
    const addedClassName = invoice.hasAddedItem ? 'sheet-added is-shown' : 'sheet-added';

    return (
        <div className="sheet" role="group" aria-label="Sample invoice">
            <SheetTop />
            <div className="sheet-billing">
                <div>
                    <p className="sheet-label">BILL TO</p>
                    <strong>Northstar Studio</strong>
                    <p className="sheet-detail">Northstar Studio LLC</p>
                    <p className="sheet-detail">12 Market Street, San Francisco, CA</p>
                </div>
                <div className="sheet-dates">
                    <p className="sheet-detail">Issue Date: Dec 31, 2026</p>
                    <strong>
                        Due Date:{' '}
                        <Changing text={dueDate(invoice)} textAtStart={dueDate(invoiceAtStart)} />
                    </strong>
                </div>
            </div>
            <div role="table" aria-label="Line items">
                <div className="sheet-row sheet-head" role="row">
                    <span role="columnheader">Description</span>
                    <span role="columnheader">Qty</span>
                    <span className="sheet-price" role="columnheader">
                        Unit Price
                    </span>
                    <span role="columnheader">Total</span>
                </div>
                {sampleItems.map((item) => (
                    <ItemRow key={item.title} item={item} />
                ))}
                <div className={addedClassName} role="presentation">
                    <div role="presentation">
                        <ItemRow item={addedItem} isNew={invoice.hasAddedItem} />
                    </div>
                </div>
            </div>
            <SheetTotals invoice={invoice} />
        </div>
    );
}

function SheetTop(): ReactElement {
    return (
        <div className="sheet-top">
            <div>
                <p className="sheet-business">Harbor Creative Works</p>
                <p className="sheet-detail">hello@harborcreative.example</p>
                <p className="sheet-detail">48 Lantern Quay, Port Meridian, CA</p>
            </div>
            <div>
                <p className="sheet-title">INVOICE</p>
                <p className="sheet-number">{invoiceNumber}</p>
            </div>
        </div>
    );
}

interface ItemRowProps {
    readonly item: SampleItem;
    readonly isNew?: boolean;
}

function ItemRow({ item, isNew = false }: ItemRowProps): ReactElement {
    return (
        <div className="sheet-row sheet-item" role="row">
            <span role="cell">
                <strong className={isNew ? 'is-changed' : undefined}>{item.title}</strong>
                {item.details !== '' && <p className="sheet-detail">{item.details}</p>}
            </span>
            <span role="cell">{item.quantity}</span>
            <span className="sheet-price" role="cell">
                {formatAmount(item.unitPriceMinorUnits)}
            </span>
            <strong role="cell">{formatAmount(itemTotalMinorUnits(item))}</strong>
        </div>
    );
}

function SheetTotals({ invoice }: InvoiceSheetProps): ReactElement {
    return (
        <dl className="sheet-totals">
            <div>
                <dt>Subtotal</dt>
                <dd>
                    <ChangingAmount invoice={invoice} amount={totalMinorUnits} />
                </dd>
            </div>
            <div>
                <dt>Amount Paid</dt>
                <dd>
                    <ChangingAmount invoice={invoice} amount={(shown) => shown.paidMinorUnits} />
                </dd>
            </div>
            <div className="sheet-balance" aria-live="polite">
                <dt>Balance Due</dt>
                <dd>
                    USD <ChangingAmount invoice={invoice} amount={balanceMinorUnits} />
                </dd>
            </div>
        </dl>
    );
}

interface ChangingAmountProps {
    readonly invoice: SampleInvoice;
    readonly amount: (invoice: SampleInvoice) => number;
}

function ChangingAmount({ invoice, amount }: ChangingAmountProps): ReactElement {
    return (
        <Changing
            text={formatAmount(amount(invoice))}
            textAtStart={formatAmount(amount(invoiceAtStart))}
        />
    );
}

interface ChangingProps {
    readonly text: string;
    /** Nothing is marked on a page that just opened, or after starting over. */
    readonly textAtStart: string;
}

/** A value that a command can change. A new key marks it again each time that it does. */
function Changing({ text, textAtStart }: ChangingProps): ReactElement {
    return (
        <span key={text} className={text === textAtStart ? undefined : 'is-changed'}>
            {text}
        </span>
    );
}

function dueDate(invoice: SampleInvoice): string {
    return invoice.isDueLater ? 'Jan 31, 2027' : 'Jan 14, 2027';
}
