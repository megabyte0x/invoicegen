/**
 * Resizes the preview picture in site/source-assets to every width that the home page offers.
 * Someone runs this by hand after changing the picture and commits the result.
 */

import { existsSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import sharp from 'sharp';
import { assert, pathLabel, repositoryDirectory, runMain } from './shared.mjs';

/** The picture is this wide, and the file at this width has no width in its name. */
const WIDTH_PIXELS_MAX = 1536;
const widthsPixels = [640, 960, 1280, WIDTH_PIXELS_MAX];

const sourcePath = join(repositoryDirectory, 'site', 'source-assets', 'invoicegen-preview.png');
const outputDirectory = join(repositoryDirectory, 'site', 'public', 'assets');

await runMain(main);

async function main() {
    assert(existsSync(sourcePath), `missing file: ${pathLabel(sourcePath)}`);
    mkdirSync(outputDirectory, { recursive: true });
    for (const width of widthsPixels) {
        assert(width <= WIDTH_PIXELS_MAX, `${width} is wider than the picture`);
        const suffix = width === WIDTH_PIXELS_MAX ? '' : `-${width}`;
        const outputPath = join(outputDirectory, `invoicegen-preview${suffix}`);
        const picture = sharp(sourcePath).resize({ width, withoutEnlargement: true });
        await picture.clone().png({ compressionLevel: 9 }).toFile(`${outputPath}.png`);
        await picture.clone().webp({ quality: 82 }).toFile(`${outputPath}.webp`);
        console.log(`Wrote ${pathLabel(outputPath)}.png and .webp`);
    }
}
