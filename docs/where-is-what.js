// Draws where-is-what.svg, the map in README.md. After a change: node docs/where-is-what.js
// Its list of topics has to be the one of TOPICS in Panel.lua.
const fs = require('fs'), path = require('path');
const A = '#b048f8', GOLD = '#ffd100', TEXT = '#ececf2', DIM = '#a2a2b0', LINE = '#3b3b47', GREEN = '#40ff40', RED = '#ff6060';
const out = [];
const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;');
const rect = (x, y, w, h, fill, stroke, r = 3, more = '') =>
  out.push(`<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${fill}"${stroke ? ` stroke="${stroke}"` : ''} ${more}/>`);
const text = (x, y, s, size = 14, fill = TEXT, anchor = 'start', weight = 400) =>
  out.push(`<text x="${x}" y="${y}" font-size="${size}" fill="${fill}" text-anchor="${anchor}" font-weight="${weight}">${esc(s)}</text>`);
const button = (x, y, w, s, on, h = 20) => {
  rect(x, y, w, h, on ? '#3a1c55' : '#25252d', on ? A : LINE);
  text(x + w / 2, y + h / 2 + 4.5, s, 13, on ? '#fff' : TEXT, 'middle');
};
const panel = (x, y, w, h, title, ours = true) => {
  rect(x, y, w, h, ours ? '#141419' : '#241c14', ours ? '#4a4a58' : '#6b5534', 4);
  rect(x + 1, y + 1, w - 2, 26, ours ? '#1e1e26' : '#33271a', null, 3);
  if (ours) rect(x + 1, y + 27, w - 2, 1.5, A, null, 0);
  text(x + 10, y + 19, title, 14.5, ours ? '#d9a8ff' : '#f0d9a8', 'start', 600);
  text(x + w - 14, y + 19, '✕', 13, DIM, 'middle');
};
const icon = (x, y, s = 16) => { rect(x, y, s, s, '#2a1240', A, 3); text(x + s / 2, y + s * 0.77, 'B', s * 0.75, '#e3bcff', 'middle', 700); };
const marks = [];
const mark = (x, y, n) => marks.push(`<circle cx="${x}" cy="${y}" r="15" fill="${A}" stroke="#fff" stroke-width="2"/>`
  + `<text x="${x}" y="${y + 6}" font-size="17" font-weight="700" fill="#fff" text-anchor="middle">${n}</text>`);
const check = (x, y, on) => { rect(x, y, 14, 14, '#0c0c10', '#6a6a78', 2); if (on) out.push(`<path d="M${x + 3} ${y + 7}l3 4 6-8" fill="none" stroke="${GOLD}" stroke-width="2.2"/>`); };

// the world behind it
rect(0, 0, 1200, 800, 'url(#sky)', null, 10);
out.push('<path d="M0 560 L150 430 L260 520 L420 360 L560 500 L720 380 L880 520 L1010 420 L1200 560 V800 H0Z" fill="#1b1a2b"/>');
out.push('<path d="M0 660 L210 560 L400 640 L640 540 L860 650 L1200 570 V800 H0Z" fill="#141322"/>');

// 1: info bar
rect(0, 0, 1200, 30, '#0d0d12', LINE, 0);
['#6fa8ff', '#e0b050', '#c98a55', '#ffd100', '#d0d0d8', '#b048f8', '#7fd6a0', '#ff8b6b'].forEach((c, i) => {
  rect(10 + i * 25, 6, 18, 18, '#1c1c24', LINE, 3);
  out.push(`<circle cx="${19 + i * 25}" cy="15" r="5" fill="${c}"/>`);
});
let x = 226;
[['FPS', '120'], ['MS', '38'], ['Run Ashes', '12.4k'], ['Free Ashes', '86k'], ['Orbs', '14'], ['Quests', '18 / 25'], ['Dungeons', '3 / 10'], ['Free Raids', '9 / 11'], ['Session', '1:24']]
  .forEach(([k, v]) => {
    out.push(`<text x="${x}" y="20" font-size="14" fill="${DIM}">${k} <tspan fill="${TEXT}">${v}</tspan></text>`);
    x += (k.length + v.length) * 7.1 + 26;
  });
mark(1166, 34, 1);

// 2: minimap
out.push('<circle cx="1090" cy="128" r="66" fill="#23331f" stroke="#8a7440" stroke-width="5"/>');
out.push('<path d="M1040 110q30 26 54 8t48 22" fill="none" stroke="#3f7fa8" stroke-width="9" opacity=".8"/>');
out.push('<path d="M1090 118l7 18-7-5-7 5z" fill="#ffe9a0"/>');
out.push(`<circle cx="1033" cy="167" r="17" fill="#141419" stroke="#8a7440" stroke-width="3"/>`);
text(1033, 173, 'B', 17, '#d9a8ff', 'middle', 700);
mark(1002, 190, 2);

// 3: small bars
const bx = 432, bw = 340;
rect(bx, 44, bw, 26, '#141419', '#4a4a58'); text(bx + 10, 62, '3 of 10 dungeons this hour', 13.5); text(bx + bw - 72, 62, '+1 in 12 min', 12.5, DIM, 'end'); button(bx + bw - 62, 47, 54, 'Reset');
rect(bx, 76, bw, 52, '#141419', '#4a4a58'); text(bx + 10, 94, 'Contract: Maraudon', 13.5, GOLD);
button(bx + 10, 102, 84, 'Search', true); button(bx + 100, 102, 58, 'Auto'); button(bx + 164, 102, 130, 'Tier: Torment 4');
rect(bx, 134, bw, 42, '#141419', '#4a4a58');
out.push(`<path d="M${bx + 24} 142l9 25-9-7-9 7z" fill="${GREEN}"/>`);
text(bx + 46, 152, 'Demonic Portal, 412 yards', 13.5); text(bx + 46, 169, 'Borean Tundra', 12.5, DIM); button(bx + bw - 78, 145, 70, 'Travel', true);
mark(bx - 22, 57, 3);

// 4: side window
const sx = 16, sy = 206, sw = 304;
panel(sx, sy, sw, 236, 'Twink helper');
let tx = sx + 6;
['Twink', 'Waystones', 'Raids', 'Setups', 'Messages'].forEach((s, i) => { const w = s.length * 6.3 + 12; button(tx, sy + 34, w, s, i === 0, 21); tx += w + 3; });
[['Talents', '3 points free', 'Put in 3'], ['Echoes', '41 of 60 fit', 'Match run'], ['Ban echoes', '2 banishes left', 'Auto: off'], ['Affixes', '2 to engrave', 'Engrave 2'], ['Action bars', 'up to date', 'Load']]
  .forEach(([a, b, c], i) => {
    const y = sy + 64 + i * 33;
    rect(sx + 6, y, sw - 12, 30, i % 2 ? '#17171d' : '#1b1b22', null);
    text(sx + 14, y + 20, a, 13.5); text(sx + 100, y + 20, b, 12.5, DIM); button(sx + sw - 92, y + 5, 80, c, i !== 4 && i !== 2);
  });
mark(sx + 12, sy - 9, 4);

// 5: the window
const wx = 342, wy = 206, ww = 500, wh = 584, nav = 178;
panel(wx, wy, ww, wh, 'BetterEbon');
rect(wx + 1, wy + 29, nav, wh - 30, '#101015', null, 0); rect(wx + nav, wy + 29, 1, wh - 30, LINE, null, 0);
const groups = [['Quests', ['Quest Summary', 'AutoHeroBoard', 'Mass Abandon']],
  ['Character', ['Twink Helper', 'Talents', 'Echoes', 'Affixes', 'Action Bars', 'Clean Up Bags', 'Waystones']],
  ['Account', ['Characters', 'Statistics', 'Friends', 'Node Ranks', 'Messages & Notes']],
  ['BetterEbon', ['Options', 'Info Bar', 'Export / Import']]];
let y = wy + 48;
for (const [name, list] of groups) {
  text(wx + 10, y, name, 12.5, GOLD, 'start', 600); y += 6;
  for (const t of list) {
    const on = t === 'Clean Up Bags';
    if (on) { rect(wx + 4, y, nav - 8, 24, '#3a1c55', A); }
    rect(wx + 12, y + 5, 14, 14, on ? A : '#2c2c36', LINE, 2);
    text(wx + 34, y + 17, t, 14, on ? '#fff' : TEXT);
    y += 24.6;
  }
  y += 19;
}
const px = wx + nav + 14, pw = ww - nav - 26;
text(px, wy + 52, 'Clean Up Bags', 17, GOLD, 'start', 600);
text(px, wy + 70, 'Mark what you do not need.', 13, DIM);
button(px, wy + 80, 70, 'Sell', true, 22); button(px + 76, wy + 80, 76, 'Destroy', false, 22);
rect(px, wy + 112, 142, 22, '#0c0c10', LINE); text(px + 8, wy + 128, 'Search name', 12.5, '#77778a');
button(px + 150, wy + 112, pw - 150, 'Sell marked (3)', true, 22);
rect(px, wy + 144, pw, wh - 180, '#0c0c10', LINE);
[['Cracked Claw', 'x12', '1s 80c', true, '#9d9d9d'], ['Worn Leather Belt', '', '45c', true, '#9d9d9d'], ['Bent Dagger', '', '2s 10c', true, '#9d9d9d'],
  ['Melted Ice Shard', 'x20', '6s', false, '#fff'], ['Plain Iron Ring', '', '24s', false, '#1eff00'], ['Heavy Trail Boots', '', '1g 12s', false, '#1eff00']]
  .forEach(([n, c, p, on, col], i) => {
    const ry = wy + 148 + i * 42;
    if (i % 2) rect(px + 2, ry, pw - 4, 40, '#15151b', null, 0);
    rect(px + 8, ry + 7, 26, 26, '#2c2c36', LINE); text(px + 42, ry + 25, n + (c ? ' ' + c : ''), 13.5, col);
    text(px + pw - 32, ry + 25, p, 13, TEXT, 'end'); check(px + pw - 22, ry + 13, on);
  });
text(px + 8, wy + 148 + 6 * 42 + 20, 'Protected', 13.5, GOLD);
[['Relic of a Quest', 'it belongs to a quest'], ['Blade of an Affix', 'its affix is not learned']].forEach(([n, w], i) => {
  const ry = wy + 148 + 6 * 42 + 30 + i * 42;
  rect(px + 8, ry + 7, 26, 26, '#2c2c36', LINE); text(px + 42, ry + 17, n, 13.5, '#0b8cff'); text(px + 42, ry + 33, w, 12, DIM);
});
mark(wx + 12, wy - 9, 5);

// 6: a window of the game, and what we add to it
const gx = 862, gy = 230;
panel(gx, gy, 150, 300, 'Merchant', false); icon(gx + 108, gy + 6);
for (let r = 0; r < 5; r++) for (let c = 0; c < 2; c++) { rect(gx + 12 + c * 66, gy + 38 + r * 44, 60, 38, '#2f2417', '#54422a'); rect(gx + 17 + c * 66, gy + 43 + r * 44, 27, 27, '#453522', '#6b5534'); }
button(gx + 12, gy + 268, 126, 'Sell marked (3)', true, 22);
panel(gx + 154, gy, 172, 210, 'Shopping list');
[['Coarse Thread', 'x4', '40c'], ['Strong Flux', 'x10', '2s'], ['Empty Vial', 'x20', '1s'], ['Simple Wood', 'x2', '76c']].forEach(([n, c, p], i) => {
  const ry = gy + 34 + i * 43;
  rect(gx + 160, ry, 160, 40, i % 2 ? '#17171d' : '#1b1b22', null);
  text(gx + 168, ry + 17, n, 13.5); text(gx + 168, ry + 33, 'you miss ' + c, 12, DIM); text(gx + 314, ry + 33, p, 12.5, TEXT, 'end');
});
mark(gx + 12, gy - 9, 6);

// 7: tooltip
rect(880, 600, 290, 112, '#0a0a16', '#8c8ca0', 5, 'opacity=".97"');
text(894, 624, 'Bolt of Fine Cloth', 15.5, '#fff', 'start', 600); text(894, 645, 'Trade Goods', 13.5);
text(894, 672, 'Auction house', 13.5, GOLD); text(1156, 672, '1g 20s each', 13.5, TEXT, 'end');
text(894, 694, 'Seen 2 hours ago', 13, DIM);
out.push('<path d="M866 586l4 22 5-7 9 1z" fill="#e9d9a0" stroke="#5a4a20"/>');
mark(1170, 600, 7);

const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 800" role="img" aria-label="Where BetterEbon puts things on the screen" font-family="'Segoe UI', Helvetica, Arial, sans-serif">
<title>Where BetterEbon puts things on the screen</title>
<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2a2145"/><stop offset="1" stop-color="#15131f"/></linearGradient></defs>
${out.join('\n')}
${marks.join('\n')}
</svg>
`;
fs.writeFileSync(path.join(__dirname, 'where-is-what.svg'), svg);
