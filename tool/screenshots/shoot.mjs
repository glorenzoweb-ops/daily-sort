// Screenshots of every screen, on a small and a large iPhone, in light,
// dark and true black, so cut-off text and overlaps show up before review.
//
//   flutter build web --release --no-web-resources-cdn --dart-define=FAKE_STORE=true -o build/screens-web
//   node tool/screenshots/shoot.mjs            (serves build/screens-web itself)
//
// Pictures land in build/screenshots/<size>-<mode>/<screen>.png. Uses the
// Playwright that comes with the cloud sessions, or `npm i playwright`.
import { createServer } from 'node:http';
import { readFile, mkdir } from 'node:fs/promises';
import { extname, join, resolve } from 'node:path';
import { createRequire } from 'node:module';
import { parseTubes, solve } from './solver.mjs';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const root = resolve(process.argv[2] ?? 'build/screens-web');
const out = resolve(process.argv[3] ?? 'build/screenshots');
const scale = Number(process.env.SCALE ?? 1);

const sizes = { se: { width: 375, height: 667 }, max: { width: 430, height: 932 } };
const modes = {
  light: { theme: 'light', trueBlack: false },
  dark: { theme: 'dark', trueBlack: false },
  black: { theme: 'dark', trueBlack: true },
};

const tap = (name) => async (p) => {
  await p.getByRole('button', { name }).first().click();
  await p.waitForTimeout(1500);
};
const play = tap(/^Play$/);

/** Solves today's daily through the screen reader labels, tube by tube. */
async function solveDaily(p) {
  await play(p);
  const labels = await p.evaluate(() =>
    [...document.querySelectorAll('flt-semantics[role=button]')].map((e) => e.getAttribute('aria-label') ?? e.textContent),
  );
  const { tubes, picky } = parseTubes(labels);
  const capacity = Math.max(...tubes.map((t) => t.length));
  const path = solve(tubes, capacity, picky);
  if (!path) throw new Error('no solution found');
  for (const [from, to] of path) {
    for (const t of [from, to]) {
      await p.getByRole('button', { name: new RegExp(`^Tube ${t + 1} of`) }).click();
      await p.waitForTimeout(t === to ? 650 : 150);
    }
  }
  await p.waitForTimeout(3500);
}

const screens = {
  home: async () => {},
  daily: play,
  result: solveDaily,
  unwind: tap(/^Unwind/),
  settings: tap(/^Settings$/),
  extras: tap(/^Extras$/),
  plus: async (p) => {
    await tap(/^Extras$/)(p);
    await tap(/Daily Sort\+/)(p);
  },
  stats: tap(/^Stats$/),
  howto: tap(/^How to$/),
  puzzles: tap(/^My puzzles$/),
  // New players see no flame on Home, so solve first, close the result and
  // tap the flame on the board.
  streak: async (p) => {
    await solveDaily(p);
    await p.keyboard.press('Escape');
    await p.waitForTimeout(1200);
    await tap(/streak/i)(p);
  },
  friends: async (p) => {
    await play(p);
    await tap(/^Friends$/)(p);
  },
};

function serve() {
  const types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json', '.png': 'image/png', '.otf': 'font/otf', '.ttf': 'font/ttf' };
  const server = createServer(async (req, res) => {
    let path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    if (path.endsWith('/')) path += 'index.html';
    try {
      const body = await readFile(join(root, path));
      res.writeHead(200, { 'content-type': types[extname(path)] ?? 'application/octet-stream' });
      res.end(body);
    } catch {
      res.writeHead(404).end();
    }
  });
  return new Promise((ok) => server.listen(0, () => ok(server)));
}

const server = await serve();
const url = `http://localhost:${server.address().port}/`;
const browser = await chromium.launch();
const only = process.env.ONLY?.split(',');
const jobs = [];
for (const [size, viewport] of Object.entries(sizes)) {
  for (const [mode, look] of Object.entries(modes)) {
    for (const [name, go] of Object.entries(screens)) {
      if (only && !only.includes(name)) continue;
      jobs.push({ size, viewport, mode, look, name, go });
    }
  }
}

const failed = [];
async function run(job) {
  const ctx = await browser.newContext({ viewport: job.viewport, deviceScaleFactor: scale });
  const p = await ctx.newPage();
  await p.addInitScript((look) => {
    localStorage.setItem('flutter.seenHowTo', 'true');
    localStorage.setItem('flutter.askedName', 'true');
    localStorage.setItem('flutter.offeredReminder', 'true');
    localStorage.setItem('flutter.theme', JSON.stringify(look.theme));
    localStorage.setItem('flutter.trueBlack', String(look.trueBlack));
  }, job.look);
  try {
    await p.goto(url);
    await p.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 });
    await p.waitForTimeout(2500);
    await p.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
    await p.waitForTimeout(800);
    await job.go(p);
    const dir = join(out, `${job.size}-${job.mode}`);
    await mkdir(dir, { recursive: true });
    await p.screenshot({ path: join(dir, `${job.name}.png`) });
  } catch (e) {
    failed.push(`${job.size}-${job.mode}/${job.name}: ${e.message.split('\n')[0]}`);
  } finally {
    await ctx.close();
  }
}

const parallel = Number(process.env.PARALLEL ?? 4);
for (let i = 0; i < jobs.length; i += parallel) {
  await Promise.all(jobs.slice(i, i + parallel).map(run));
}
await browser.close();
server.close();
console.log(`${jobs.length - failed.length} of ${jobs.length} screenshots in ${out}`);
if (failed.length) {
  console.log(failed.join('\n'));
  process.exitCode = 1;
}
