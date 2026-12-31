import type { ReactElement } from 'react';
import { includedItems } from '../data/siteContent';

interface IncludedProps {
    readonly downloadURL: string;
}

/** The features and the price in one: an invoice for the app itself, which comes to nothing. */
export function Included({ downloadURL }: IncludedProps): ReactElement {
    return (
        <section className="included section" id="features" aria-labelledby="features-title">
            <div className="wrap">
                <h2 id="features-title">What you get, itemized.</h2>
                <table>
                    <thead>
                        <tr>
                            <th scope="col">Item</th>
                            <th scope="col">Details</th>
                            <th className="amount" scope="col">
                                Amount
                            </th>
                        </tr>
                    </thead>
                    <tbody>
                        {includedItems.map((item) => (
                            <tr key={item.id}>
                                <th scope="row">{item.name}</th>
                                <td className="details">{item.details}</td>
                                <td className="amount">0.00</td>
                            </tr>
                        ))}
                    </tbody>
                </table>
                <div className="included-total">
                    <div>
                        <p>Balance due: USD 0.00</p>
                        <p>Free to use, with the source open under Apache 2.0.</p>
                    </div>
                    <a className="button" href={downloadURL}>
                        Download for macOS
                    </a>
                </div>
            </div>
        </section>
    );
}
