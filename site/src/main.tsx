import { Analytics } from '@vercel/analytics/react';
import { StrictMode } from 'react';
import { createRoot, hydrateRoot } from 'react-dom/client';
import { App } from './App';
import './styles.css';

// The build has already rendered the page into this element.
hydrateRoot(
    findElement('root'),
    <StrictMode>
        <App />
    </StrictMode>,
);

// Counting visits is apart from the page, so that a problem with it cannot take the page down.
createRoot(findElement('analytics-root')).render(<Analytics />);

/** Both elements are in site/index.html, so a missing one is a mistake in that file. */
function findElement(id: string): HTMLElement {
    const element = document.getElementById(id);
    if (element === null) throw new Error(`site/index.html must have an element with id ${id}`);
    return element;
}
