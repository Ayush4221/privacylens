import { copyFile, mkdir, readdir, stat } from 'node:fs/promises';

const packages = new URL('./node_modules/', import.meta.url);
const output = new URL('../web/vendor/ocr/', import.meta.url);
const core = new URL('tesseract.js-core/', packages);
const coreFiles = (await readdir(core)).filter(name => /^tesseract-core.*\.(js|wasm)$/.test(name));
if (!coreFiles.length) throw new Error('Tesseract core files are missing');
const assets = [
  ['tesseract.min.js', new URL('tesseract.js/dist/tesseract.min.js', packages)],
  ['worker.min.js', new URL('tesseract.js/dist/worker.min.js', packages)],
  ['eng.traineddata.gz', new URL('@tesseract.js-data/eng/4.0.0_best_int/eng.traineddata.gz', packages)],
  ...coreFiles.map(name => [name, new URL(name, core)]),
];
for (const [, source] of assets) {
  if ((await stat(source)).size === 0) throw new Error('An OCR asset is empty');
}
await mkdir(output, { recursive: true });
for (const [name, source] of assets) await copyFile(source, new URL(name, output));
