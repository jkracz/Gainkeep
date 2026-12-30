// Renders exercises to video, plus a strip of frames to look over.
//   npm run render -- hammer-curl            both figures
//   npm run render -- hammer-curl woman      one figure
//   npm run render -- all                    every exercise
//   npm run render -- hammer-curl man 0.75   one picture, three quarters of the way through the lift
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { existsSync } from 'node:fs';
import { mkdir, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import puppeteer from 'puppeteer-core';
import { createServer } from 'vite';

const FPS = 30;
const STRIP_FRAMES = 6;
const root = fileURLToPath(new URL('..', import.meta.url));
const out = `${root}out`;
const [id, who, lift] = process.argv.slice(2);

function stop(message) {
  console.error(message);
  process.exit(1);
}

if (!id) stop('Say which exercise to render, such as: npm run render -- hammer-curl');
if (who && !['man', 'woman'].includes(who)) stop(`There's no figure called ${who}. Use man or woman.`);
if (lift && !(lift >= 0 && lift <= 1)) stop('The point in the lift is a number from 0 to 1.');
if (!existsSync(`${root}models/man.bin`)) stop('The figures are missing. Run "npm run models" first.');

async function ffmpeg(args, frames) {
  const child = spawn('ffmpeg', ['-loglevel', 'error', '-y', ...args], {
    stdio: ['pipe', 'inherit', 'inherit'],
  });
  child.on('error', () => stop('ffmpeg is needed to make videos. On a Mac: brew install ffmpeg'));
  const closed = once(child, 'close');
  for await (const frame of frames) if (!child.stdin.write(frame)) await once(child.stdin, 'drain');
  child.stdin.end();
  const [code] = await closed;
  if (code !== 0) throw new Error(`ffmpeg stopped with code ${code}`);
}

const pngs = ['-f', 'image2pipe', '-c:v', 'png'];

async function renderVideo(page, name, seconds) {
  const count = Math.round(seconds * FPS);
  const frames = [];
  for (let i = 0; i < count; i++) {
    frames.push(Buffer.from(await page.evaluate((s) => window.studio.atSecond(s), i / FPS), 'base64'));
  }
  const video = ['-pix_fmt', 'yuv420p', '-c:v', 'libx264', '-crf', '17', '-movflags', '+faststart'];
  await ffmpeg([...pngs, '-framerate', `${FPS}`, '-i', '-', ...video, `${out}/${name}.mp4`], frames);
  const strip = Array.from(
    { length: STRIP_FRAMES },
    (_, i) => frames[Math.floor((i * count) / STRIP_FRAMES)],
  );
  const tile = `scale=480:-1,tile=${STRIP_FRAMES}x1`;
  await ffmpeg([...pngs, '-i', '-', '-vf', tile, '-frames:v', '1', `${out}/${name}-frames.png`], strip);
  console.log(`out/${name}.mp4 and out/${name}-frames.png`);
}

const server = await createServer({
  root,
  logLevel: 'warn',
  server: { host: '127.0.0.1', port: 0, hmr: false },
});
await server.listen();
let browser;
try {
  browser = await puppeteer.launch({ channel: 'chrome', args: ['--enable-gpu'] });
  const page = await browser.newPage();
  page.on('console', (message) => {
    if (['error', 'warn'].includes(message.type())) console.error(message.text().slice(0, 1500));
  });
  page.on('pageerror', (error) => console.error(error.message));
  await page.goto(`http://127.0.0.1:${server.httpServer.address().port}/`);
  await page.waitForFunction(() => window.studio, { timeout: 30_000 });

  const known = await page.evaluate(() => window.studio.exercises);
  if (id !== 'all' && !known.includes(id))
    throw new Error(`No exercise called ${id}. There are: ${known.join(', ')}`);
  await mkdir(out, { recursive: true });

  for (const exercise of id === 'all' ? known : [id]) {
    for (const figure of who ? [who] : ['man', 'woman']) {
      const name = `${exercise}-${figure}`;
      const { seconds } = await page.evaluate((e, f) => window.studio.load(e, f), exercise, figure);
      if (lift === undefined) {
        await renderVideo(page, name, seconds);
      } else {
        const picture = await page.evaluate((t) => window.studio.atLift(t), Number(lift));
        await writeFile(`${out}/${name}.png`, picture, 'base64');
        console.log(`out/${name}.png`);
      }
    }
  }
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
} finally {
  await browser?.close();
  await server.close();
}
