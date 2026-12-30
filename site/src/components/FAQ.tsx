import type { MouseEvent, ReactElement } from 'react';
import { useEffect, useRef, useState } from 'react';
import { faqItems } from '../data/siteContent';

/** The answers open and close in 220 ms, see .faq-answer in styles.css. The rest is margin. */
const COMPENSATION_MS = 320;

/** A smaller movement cannot be seen, and scrolling by it would only add jitter. */
const MOVEMENT_PIXELS_MIN = 0.5;

export function FAQ(): ReactElement {
    const [openItemId, setOpenItemId] = useState<string | null>(null);
    const stopPositionCompensation = useRef<(() => void) | null>(null);

    useEffect(() => () => stopPositionCompensation.current?.(), []);

    function toggleItem(
        event: MouseEvent<HTMLButtonElement>,
        itemId: string,
        isOpen: boolean,
    ): void {
        const button = event.currentTarget;
        const topBefore = button.getBoundingClientRect().top;
        stopPositionCompensation.current?.();

        setOpenItemId(isOpen ? null : itemId);
        stopPositionCompensation.current = preserveViewportPosition(button, topBefore, () => {
            stopPositionCompensation.current = null;
        });
    }

    return (
        <section className="faq-section" id="faq" aria-labelledby="faq-title">
            <div className="feature-heading">
                <p className="section-label">FAQ</p>
                <h2 id="faq-title">Practical details before you install.</h2>
            </div>
            <div className="faq-list">
                {faqItems.map((item) => {
                    const isOpen = openItemId === item.id;
                    const answerId = `${item.id}-answer`;

                    return (
                        <div className={`faq-item${isOpen ? ' active' : ''}`} key={item.id}>
                            <button
                                className="faq-question"
                                type="button"
                                aria-expanded={isOpen}
                                aria-controls={answerId}
                                onClick={(event) => toggleItem(event, item.id, isOpen)}
                            >
                                <span>{item.question}</span>
                                <span className="faq-icon" aria-hidden="true">
                                    <svg viewBox="0 0 24 24">
                                        <path d="m6 9 6 6 6-6" />
                                    </svg>
                                </span>
                            </button>
                            <div className="faq-answer" id={answerId}>
                                <div className="faq-answer-inner">{item.answer}</div>
                            </div>
                        </div>
                    );
                })}
            </div>
        </section>
    );
}

/**
 * Keeps the question that was pressed where it is on the screen while the answer above it closes.
 * Returns a function that stops this early.
 */
function preserveViewportPosition(
    button: HTMLButtonElement,
    topBefore: number,
    onComplete: () => void,
): () => void {
    const startedAtMs = performance.now();
    let animationFrame = 0;
    let isStopped = false;

    const compensate = (): void => {
        if (isStopped || !button.isConnected) {
            stop();
            return;
        }

        const movementPixels = button.getBoundingClientRect().top - topBefore;
        if (Math.abs(movementPixels) >= MOVEMENT_PIXELS_MIN) window.scrollBy(0, movementPixels);

        if (performance.now() - startedAtMs < COMPENSATION_MS) {
            animationFrame = requestAnimationFrame(compensate);
        } else {
            stop();
        }
    };

    function stop(): void {
        if (isStopped) return;
        isStopped = true;
        cancelAnimationFrame(animationFrame);
        onComplete();
    }

    animationFrame = requestAnimationFrame(compensate);
    return stop;
}
