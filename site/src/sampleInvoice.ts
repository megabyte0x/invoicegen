/**
 * The invoice that the demonstration on the home page changes. It is the first one that
 * `invoicegen seed-sample` writes, and the commands and answers are those of the command line tool.
 * Only the business has another name here, because the sample's is an earlier name of InvoiceGen.
 *
 * As in the app, money is a whole number of cents.
 */

export type CommandId = 'due-date' | 'add-item' | 'mark-paid';

export interface SampleInvoice {
    readonly isDueLater: boolean;
    readonly hasAddedItem: boolean;
    readonly paidMinorUnits: number;
}

export interface SampleCommand {
    readonly id: CommandId;
    readonly label: string;
    readonly text: string;
    readonly output: string;
}

export interface SampleItem {
    readonly title: string;
    readonly details: string;
    readonly quantity: number;
    readonly unitPriceMinorUnits: number;
}

export const invoiceNumber = 'INV-2026-0001';

export const sampleItems: readonly SampleItem[] = [
    {
        title: 'Discovery workshop',
        details: 'Stakeholder interviews and synthesis',
        quantity: 1,
        unitPriceMinorUnits: 150_000,
    },
    {
        title: 'Design direction',
        details: 'Visual territory and component starter kit',
        quantity: 1,
        unitPriceMinorUnits: 280_000,
    },
];

export const addedItem: SampleItem = {
    title: 'Launch assets',
    details: '',
    quantity: 2,
    unitPriceMinorUnits: 12_500,
};

export const sampleCommands: readonly SampleCommand[] = [
    {
        id: 'add-item',
        label: 'Add an item',
        text:
            `invoicegen invoice add-item ${invoiceNumber} ` +
            '--title "Launch assets" --quantity 2 --unit-price 125.00',
        output: 'Created line item e5a2a5ab-96c1-46c0-8675-53b3baef092b',
    },
    {
        id: 'due-date',
        label: 'Move the due date',
        text: `invoicegen invoice update ${invoiceNumber} --due-date 2027-01-31`,
        output: `Updated invoice ${invoiceNumber}`,
    },
    {
        id: 'mark-paid',
        label: 'Mark it paid',
        text: `invoicegen invoice mark-paid ${invoiceNumber}`,
        output: `Marked invoice ${invoiceNumber} paid`,
    },
];

export const invoiceAtStart: SampleInvoice = {
    isDueLater: false,
    hasAddedItem: false,
    paidMinorUnits: 0,
};

export function totalMinorUnits(invoice: SampleInvoice): number {
    const items = invoice.hasAddedItem ? [...sampleItems, addedItem] : sampleItems;
    return items.reduce((total, item) => total + itemTotalMinorUnits(item), 0);
}

export function itemTotalMinorUnits(item: SampleItem): number {
    return item.quantity * item.unitPriceMinorUnits;
}

export function balanceMinorUnits(invoice: SampleInvoice): number {
    return totalMinorUnits(invoice) - invoice.paidMinorUnits;
}

/** A command that has nothing left to do cannot be run again. */
export function isCommandDone(invoice: SampleInvoice, id: CommandId): boolean {
    switch (id) {
        case 'due-date':
            return invoice.isDueLater;
        case 'add-item':
            return invoice.hasAddedItem;
        case 'mark-paid':
            return balanceMinorUnits(invoice) === 0;
    }
}

export function runCommand(invoice: SampleInvoice, id: CommandId): SampleInvoice {
    switch (id) {
        case 'due-date':
            return { ...invoice, isDueLater: true };
        case 'add-item':
            return { ...invoice, hasAddedItem: true };
        case 'mark-paid':
            return { ...invoice, paidMinorUnits: totalMinorUnits(invoice) };
    }
}

/** 430000 becomes 4300.00, as on an exported invoice. */
export function formatAmount(minorUnits: number): string {
    return (minorUnits / 100).toFixed(2);
}
