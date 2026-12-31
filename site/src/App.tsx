import type { ReactElement } from 'react';
import { DefinitionSection, ResourcesSection } from './components/CrawlableSections';
import { FAQ } from './components/FAQ';
import { Footer } from './components/Footer';
import { Header } from './components/Header';
import { Hero } from './components/Hero';
import { Included } from './components/Included';
import { SharedStore } from './components/SharedStore';
import type { ReleaseInfo } from './data/siteContent';
import { useLatestRelease } from './hooks/useLatestRelease';
import { useTheme } from './hooks/useTheme';

interface HomepageProps {
    readonly release: ReleaseInfo;
    readonly onToggleTheme: () => void;
}

export function Homepage({ release, onToggleTheme }: HomepageProps): ReactElement {
    return (
        <>
            <Header onToggleTheme={onToggleTheme} downloadURL={release.downloadURL} />
            <main id="top">
                <Hero release={release} />
                <SharedStore />
                <Included downloadURL={release.downloadURL} />
                <div className="wrap">
                    <FAQ />
                    <DefinitionSection />
                    <ResourcesSection />
                </div>
            </main>
            <Footer />
        </>
    );
}

export function App(): ReactElement {
    const { toggleTheme } = useTheme();
    const release = useLatestRelease();
    return <Homepage release={release} onToggleTheme={toggleTheme} />;
}
