/**
 * The theme that the visitor chose, kept between visits.
 *
 * A browser that blocks storage throws on every access to it. The choice is then lost when the page
 * closes, and that is all that may go wrong: the page itself must keep working.
 */

export type Theme = 'dark' | 'light';

/** The same key is read by the script in site/index.html and by site/public/assets/theme.js. */
const themeKey = 'theme';

export function storeTheme(theme: Theme): void {
    try {
        window.localStorage.setItem(themeKey, theme);
    } catch {
        // The theme still applies to this page.
    }
}
