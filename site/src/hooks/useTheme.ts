import { useCallback, useEffect, useState } from 'react';
import { storeTheme, type Theme } from '../storage';

export function useTheme(): { readonly toggleTheme: () => void } {
    const [theme, setTheme] = useState<Theme>(readThemeShown);

    useEffect(() => {
        document.documentElement.classList.toggle('dark', theme === 'dark');
        storeTheme(theme);
    }, [theme]);

    const toggleTheme = useCallback(() => {
        setTheme((themeCurrent) => (themeCurrent === 'dark' ? 'light' : 'dark'));
    }, []);

    return { toggleTheme };
}

/** The script in the head of the page has set the theme by the time that React starts. */
function readThemeShown(): Theme {
    if (typeof document === 'undefined') return 'light';
    return document.documentElement.classList.contains('dark') ? 'dark' : 'light';
}
