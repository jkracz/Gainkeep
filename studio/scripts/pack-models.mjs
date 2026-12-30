// Packs models/ for a GitHub release and records it in models.json. Run it after changing the figures.
//   npm run models:pack -- 2          makes models-2.tar.gz, for the release studio-models-2
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const version = process.argv[2];
if (!/^\d+$/.test(version ?? '')) {
  console.error('Give the new version number, such as: npm run models:pack -- 2');
  process.exit(1);
}

const root = fileURLToPath(new URL('..', import.meta.url));
const name = `models-${version}.tar.gz`;
const files = readdirSync(`${root}models`).filter((file) => !file.startsWith('.'));
// Without --numeric-owner, the archive would carry your computer's username.
execFileSync('tar', ['--numeric-owner', '-czf', `${root}${name}`, '-C', `${root}models`, ...files], {
  env: { ...process.env, COPYFILE_DISABLE: '1' },
});

const sha256 = createHash('sha256')
  .update(readFileSync(root + name))
  .digest('hex');
const url = `https://github.com/jkracz/Gainkeep/releases/download/studio-models-${version}/${name}`;
writeFileSync(`${root}models.json`, `${JSON.stringify({ url, sha256 }, null, 2)}\n`);
console.log(`Made studio/${name}. Attach it to a release tagged studio-models-${version}.`);
