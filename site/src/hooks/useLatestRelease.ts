import { useEffect, useState } from 'react';
import { fallbackRelease, type ReleaseInfo } from '../data/siteContent';
import { fetchLatestRelease } from '../latestRelease';

/** The release that the page was built with, and then the newest one once GitHub has named it. */
export function useLatestRelease(): ReleaseInfo {
    const [release, setRelease] = useState<ReleaseInfo>(fallbackRelease);

    useEffect(() => {
        const controller = new AbortController();
        void updateRelease(controller.signal, setRelease);
        return () => controller.abort();
    }, []);

    return release;
}

/** Never rejects, because `fetchLatestRelease` turns every failure into null. */
async function updateRelease(
    signal: AbortSignal,
    setRelease: (release: ReleaseInfo) => void,
): Promise<void> {
    const release = await fetchLatestRelease(signal);
    if (release !== null && !signal.aborted) setRelease(release);
}
