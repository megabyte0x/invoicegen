/**
 * The two placeholders that stand in the website's sources. The Vite plugin fills them in on the
 * home page, the build on every other page, and the site check looks for any that are left.
 */

import { isVersion } from './release_metadata.mjs';
import { assert } from './shared.mjs';

export const versionPlaceholder = '__INVOICEGEN_VERSION__';
export const dateModifiedPlaceholder = '__INVOICEGEN_DATE_MODIFIED__';

/** Today in UTC, such as 2026-01-31, so that the date does not depend on who builds the site. */
export function readDateModified() {
    return new Date().toISOString().slice(0, 10);
}

export function hasPlaceholder(text) {
    return text.includes(versionPlaceholder) || text.includes(dateModifiedPlaceholder);
}

export function fillPlaceholders(text, { version, dateModified }) {
    assert(isVersion(version), `not a version: ${version}`);
    assert(/^\d{4}-\d{2}-\d{2}$/.test(dateModified), `not a date: ${dateModified}`);
    const filled = text
        .replaceAll(versionPlaceholder, version)
        .replaceAll(dateModifiedPlaceholder, dateModified);
    assert(!hasPlaceholder(filled), 'no placeholder may be left');
    return filled;
}
