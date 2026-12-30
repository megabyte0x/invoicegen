/**
 * The theme of the static pages. It runs in the head, before the page is shown, so that a page
 * never appears in the wrong theme first. The home page keeps its choice under the same key.
 */
(function () {
    'use strict';

    const themeKey = 'theme';
    const root = document.documentElement;
    const darkPreference = window.matchMedia('(prefers-color-scheme: dark)');

    showTheme(readTheme());
    document.addEventListener('DOMContentLoaded', function () {
        showTheme(readTheme());
        for (const button of document.querySelectorAll('[data-theme-toggle]')) {
            button.addEventListener('click', toggleTheme);
        }
    });

    function toggleTheme() {
        const theme = root.classList.contains('dark') ? 'light' : 'dark';
        showTheme(theme);
        try {
            localStorage.setItem(themeKey, theme);
        } catch {
            // The selected theme still applies when storage is unavailable.
        }
    }

    function readTheme() {
        let theme = null;
        try {
            theme = localStorage.getItem(themeKey);
        } catch {
            // Without storage there is no earlier choice, so the system's theme is used.
        }
        if (theme === 'dark' || theme === 'light') return theme;
        return darkPreference.matches ? 'dark' : 'light';
    }

    function showTheme(theme) {
        root.classList.toggle('dark', theme === 'dark');
        root.style.colorScheme = theme;
        for (const label of document.querySelectorAll('[data-theme-label]')) {
            label.textContent = theme === 'dark' ? 'Light theme' : 'Dark theme';
        }
    }
})();
