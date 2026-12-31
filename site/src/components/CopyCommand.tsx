import type { ReactElement } from 'react';
import { useCopyToClipboard } from '../hooks/useCopyToClipboard';

interface CopyCommandProps {
    readonly text: string;
    /** What the button copies, for people who hear the page. */
    readonly label: string;
}

/** A text that someone will paste elsewhere. All of it is the button that copies it. */
export function CopyCommand({ text, label }: CopyCommandProps): ReactElement {
    const { copiedId, copy } = useCopyToClipboard();
    const isCopied = copiedId === text;

    return (
        <button
            className="copy-command"
            type="button"
            onClick={() => void copy(text, text)}
            aria-label={isCopied ? 'Copied' : `Copy ${label}: ${text}`}
        >
            <span>{text}</span>
            <span className="copy-state" aria-hidden="true">
                <svg className={isCopied ? 'is-hidden' : undefined} viewBox="0 0 24 24">
                    <path d="M8 8h12v12H8z" />
                    <path d="M4 16V4h12" />
                </svg>
                <svg className={isCopied ? 'copy-done' : 'is-hidden'} viewBox="0 0 24 24">
                    <path d="m5 12 5 5L20 7" />
                </svg>
            </span>
        </button>
    );
}
