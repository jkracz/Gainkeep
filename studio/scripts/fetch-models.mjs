// Downloads the figures' files into models/. They're too big for git, so they're attached to a GitHub release.
//   npm run models                    from the release in models.json
//   npm run models -- file.tar.gz     from a copy you already have
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const local = process.argv[2] && resolve(process.argv[2]);
const root = fileURLToPath(new URL('..', import.meta.url));
const { url, sha256 } = JSON.parse(readFileSync(`${root}models.json`, 'utf8'));

let archive;
if (local) {
  archive = readFileSync(local);
} else {
  const response = await fetch(url);
  if (!response.ok) {
    console.error(`Couldn't download ${url} (${response.status}).`);
    process.exit(1);
  }
  archive = Buffer.from(await response.arrayBuffer());
}

if (createHash('sha256').update(archive).digest('hex') !== sha256) {
  console.error("This isn't the version of the figures that models.json asks for.");
  process.exit(1);
}

const temporary = `${root}models-download.tar.gz`;
writeFileSync(temporary, archive);
try {
  mkdirSync(`${root}models`, { recursive: true });
  execFileSync('tar', ['-xzf', temporary, '-C', `${root}models`]);
} finally {
  rmSync(temporary);
}
console.log('The figures are in studio/models.');
