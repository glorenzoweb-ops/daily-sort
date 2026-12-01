// Puts the rendered share cards into rough phone mockups of a WhatsApp chat,
// an iMessage chat and an Instagram story, at an iPhone 15's size in points
// (393 x 852), so you can judge them at the size friends really see them.
// The chat chrome is a generic approximation, not a copy of either app.
//
//   node tool/share_previews/mockups.mjs <dir> [label]
//
// <dir> holds story-N.png, caption-N.txt and, once there is one, chat-N.png
// and og.png (from render_test.dart). Writes <dir>/mockup-N.png.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';

// Playwright that comes with the cloud sessions, or `npm i -g playwright`.
const { chromium } = createRequire(import.meta.url)('playwright');

const dir = path.resolve(process.argv[2]);
const label = process.argv[3] ?? '';
const nums = fs
  .readdirSync(dir)
  .map((f) => /^story-(\d+)\.png$/.exec(f)?.[1])
  .filter(Boolean);

const url = (f) => 'data:image/png;base64,' + fs.readFileSync(path.join(dir, f)).toString('base64');
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/\n/g, '<br>');

function page(n) {
  const story = url(`story-${n}.png`);
  const hasChat = fs.existsSync(path.join(dir, `chat-${n}.png`));
  const chat = hasChat ? url(`chat-${n}.png`) : story;
  const ratio = hasChat ? 1350 / 1080 : 1920 / 1080;
  const caption = esc(fs.readFileSync(path.join(dir, `caption-${n}.txt`), 'utf8'));
  const og = fs.existsSync(path.join(dir, 'og.png')) ? url('og.png') : null;
  const waW = 268,
    imW = 236;
  // WhatsApp shows portrait pictures up to about 4:5 in the chat and crops
  // the middle of taller ones (approximation).
  const waH = Math.min(waW * ratio, waW * 1.25);
  const imH = imW * ratio;
  return `<!doctype html><html><head><meta charset="utf-8"><style>
  *{box-sizing:border-box;margin:0;padding:0}
  body{background:#e9e9ee;font-family:Inter,'Noto Color Emoji',sans-serif;padding:28px;display:flex;flex-direction:column;gap:18px;width:max-content}
  h1{font:700 22px Inter;color:#222}
  .row{display:flex;gap:28px}
  .col{display:flex;flex-direction:column;gap:10px;align-items:center}
  .col span{font:600 15px Inter;color:#555}
  .phone{width:393px;height:852px;border-radius:48px;overflow:hidden;position:relative;box-shadow:0 0 0 10px #111,0 10px 40px rgba(0,0,0,.3);background:#fff}
  .status{height:54px;display:flex;justify-content:space-between;align-items:flex-end;padding:0 32px 8px;font:600 16px Inter}
  .bar{height:56px;display:flex;align-items:center;gap:10px;padding:0 14px;border-bottom:1px solid rgba(0,0,0,.08)}
  .av{width:36px;height:36px;border-radius:50%;background:#b9c3cf}
  .name{font:600 16px Inter}
  .msgs{position:absolute;left:0;right:0;bottom:84px;display:flex;flex-direction:column;align-items:flex-end;gap:6px;padding:0 10px}
  .input{position:absolute;left:0;right:0;bottom:0;height:84px;padding:10px 14px;border-top:1px solid rgba(0,0,0,.06)}
  .input div{height:36px;border-radius:18px;border:1px solid rgba(0,0,0,.15);background:#fff}
  /* WhatsApp-like */
  .wa{background:#efe7de}
  .wa .status,.wa .bar{background:#f6f6f6}
  .wa .in{align-self:flex-start;background:#fff;border-radius:8px;padding:7px 10px;font-size:15px}
  .wa .out{background:#d9fdd3;border-radius:8px;padding:3px;max-width:${waW + 6}px;font-size:15px;line-height:1.3}
  .wa .out .pic{width:${waW}px;height:${waH}px;border-radius:6px;background-size:cover;background-position:center}
  .wa .out p{padding:5px 6px 2px;word-break:break-all}
  .wa .out small{display:block;text-align:right;font-size:11px;color:#667;padding:0 6px 2px}
  .wa .input{background:#f6f6f6}
  /* iMessage-like */
  .im .bar{justify-content:center;flex-direction:column;height:80px;gap:2px}
  .im .msgs{gap:4px}
  .im .in{align-self:flex-start;background:#e9e9eb;border-radius:18px;padding:8px 12px;font-size:16px}
  .im .pic{width:${imW}px;height:${imH}px;border-radius:18px;background-size:cover;background-position:center;border:1px solid rgba(0,0,0,.06)}
  .im .blue{background:#0a84ff;color:#fff;border-radius:18px;padding:8px 12px;max-width:270px;font-size:16px;line-height:1.3;word-break:break-all}
  .im .delivered{font:500 11px Inter;color:#8e8e93;padding-right:4px}
  /* Instagram-like story */
  .ig{background:#000}
  .ig .story{position:absolute;top:54px;left:0;width:393px;height:699px;border-radius:10px;background-size:cover;background-position:center}
  .ig .prog{position:absolute;top:62px;left:8px;right:8px;height:2.5px;border-radius:2px;background:rgba(255,255,255,.9)}
  .ig .who{position:absolute;top:74px;left:12px;display:flex;align-items:center;gap:8px;color:#fff;font:600 14px Inter;text-shadow:0 1px 3px rgba(0,0,0,.4)}
  .ig .who .av{width:32px;height:32px;border:2px solid #fff}
  .ig .reply{position:absolute;left:12px;right:12px;bottom:40px;display:flex;gap:14px;align-items:center}
  .ig .reply div{flex:1;height:44px;border-radius:22px;border:1.5px solid rgba(255,255,255,.85);color:#fff;font:500 15px Inter;display:flex;align-items:center;padding:0 16px}
  .ig .reply i{width:26px;height:26px;border:2px solid #fff;border-radius:50%}
  .og{background:#fff;border-radius:8px;overflow:hidden;width:${waW}px;margin:-1px}
  .og img{width:100%;display:block}
  .og b{display:block;font:600 14px Inter;padding:6px 8px 0}
  .og em{display:block;font:400 12px Inter;color:#667;padding:2px 8px 6px;font-style:normal}
  </style></head><body>
  <h1>Daily Sort #${n} share${label ? ' · ' + label : ''}</h1>
  <div class="row">
   <div class="col"><div class="phone wa"><div class="status"><span>9:41</span><span>●●●</span></div>
    <div class="bar"><span>‹</span><div class="av"></div><div class="name">Marco</div></div>
    <div class="msgs"><div class="in">did you do today's one?</div>
     <div class="out"><div class="pic" style="background-image:url(${chat})"></div><p>${caption}</p><small>16:41 ✓✓</small></div></div>
    <div class="input"><div></div></div></div><span>WhatsApp chat (picture + caption)</span></div>
   <div class="col"><div class="phone im"><div class="status"><span>9:41</span><span>●●●</span></div>
    <div class="bar"><div class="av"></div><div class="name" style="font-size:12px">Marco ›</div></div>
    <div class="msgs"><div class="in">did you do today's one?</div>
     <div class="pic" style="background-image:url(${chat})"></div><div class="blue">${caption}</div><div class="delivered">Delivered</div></div>
    <div class="input"><div></div></div></div><span>iMessage (picture, then the text)</span></div>
   <div class="col"><div class="phone ig"><div class="story" style="background-image:url(${story})"></div>
    <div class="prog"></div><div class="who"><div class="av"></div>sam.sorts · 2m</div>
    <div class="reply"><div>Send message</div><i></i><i></i></div></div><span>Instagram story (9:16, with the app's overlays)</span></div>
   ${
     og
       ? `<div class="col"><div class="phone wa"><div class="status"><span>9:41</span><span>●●●</span></div>
    <div class="bar"><span>‹</span><div class="av"></div><div class="name">Marco</div></div>
    <div class="msgs"><div class="out"><div class="og"><img src="${og}"><b>Daily Sort: can you beat me?</b><em>One color puzzle a day, the same for everyone.</em></div><p>Can you beat me? https://glorenzoweb-ops.github.io/daily-sort/?r=…</p><small>16:41 ✓✓</small></div></div>
    <div class="input"><div></div></div></div><span>Link preview (text-only share)</span></div>`
       : ''
   }
  </div></body></html>`;
}

const browser = await chromium.launch();
const p = await browser.newPage({ deviceScaleFactor: 2, viewport: { width: 1800, height: 1000 } });
for (const n of nums) {
  await p.setContent(page(n));
  await p.waitForTimeout(300);
  await p.screenshot({ path: path.join(dir, `mockup-${n}.png`), fullPage: true });
}
await browser.close();
