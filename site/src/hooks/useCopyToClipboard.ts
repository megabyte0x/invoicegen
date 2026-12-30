import { useCallback, useEffect, useRef, useState } from 'react';

/** How long a button says that the text was copied. */
const COPIED_SHOWN_MS = 1_400;

interface CopyToClipboard {
    /** The text that was just copied, or null. */
    readonly copiedId: string | null;
    readonly copy: (id: string, text: string) => Promise<void>;
}

export function useCopyToClipboard(): CopyToClipboard {
    const [copiedId, setCopiedId] = useState<string | null>(null);
    const resetTimer = useRef<number | null>(null);

    const stopResetTimer = useCallback((): void => {
        if (resetTimer.current !== null) window.clearTimeout(resetTimer.current);
        resetTimer.current = null;
    }, []);

    useEffect(() => stopResetTimer, [stopResetTimer]);

    const copy = useCallback(
        async (id: string, text: string): Promise<void> => {
            const isCopied = await copyText(text);
            stopResetTimer();
            setCopiedId(isCopied ? id : null);
            if (isCopied) {
                resetTimer.current = window.setTimeout(() => setCopiedId(null), COPIED_SHOWN_MS);
            }
        },
        [stopResetTimer],
    );

    return { copiedId, copy };
}

/** Returns whether the text is on the clipboard. It never rejects. */
async function copyText(text: string): Promise<boolean> {
    // The browser offers this only on a secure page, whatever the type says.
    if (window.isSecureContext && 'clipboard' in navigator) {
        try {
            await navigator.clipboard.writeText(text);
            return true;
        } catch {
            // The visitor or the browser refused it. The older way below may still be allowed.
        }
    }
    return copyTextBySelection(text);
}

function copyTextBySelection(text: string): boolean {
    const textarea = document.createElement('textarea');
    textarea.value = text;
    textarea.setAttribute('readonly', '');
    textarea.style.position = 'fixed';
    textarea.style.left = '-9999px';
    document.body.appendChild(textarea);
    textarea.select();
    try {
        return document.execCommand('copy');
    } catch {
        return false;
    } finally {
        textarea.remove();
    }
}
