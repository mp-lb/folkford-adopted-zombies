// Paints the cars' colour sheet. The result is kept in sheet/, so this is only needed after changing a colour or a sign.
// Run: npm install --prefix art/scripts/carkit --no-save --no-package-lock sharp && node art/scripts/carkit/sheet.mjs
import { mkdirSync, writeFileSync } from 'node:fs';
import sharp from 'sharp';

const SIZE = 512;
const text = (x, y, size, s, fill, more = '') => `<text x="${x}" y="${y}" font-family="Helvetica Neue, Arial" font-weight="700" font-size="${size}" text-anchor="middle" fill="${fill}" ${more}>${s}</text>`;

/**
 * Paint the one texture that most of a model's parts share, into sheet/: color.png, surface.png (roughness and metalness),
 * glow.png, and atlas.json to say where everything is.
 * swatches: { name: [colour, metalness, roughness, glow] }, 32 px squares from the top left, 16 to a row.
 * signs: { name: [x, y, width, height, svg] }, anywhere below them.
 */
async function atlas(swatches, signs, { glowing = [], glossy = [] } = {}) {
  const out = new URL('./sheet/', import.meta.url).pathname;
  const at = (i) => [(i % 16) * 32, (i / 16 | 0) * 32];
  const hex = (n) => Math.round(n * 255).toString(16).padStart(2, '0');
  const sheet = (back, swatch, sign) => `<svg xmlns="http://www.w3.org/2000/svg" width="${SIZE}" height="${SIZE}"><rect width="100%" height="100%" fill="${back}"/>`
    + Object.values(swatches).map((s, i) => `<rect x="${at(i)[0]}" y="${at(i)[1]}" width="32" height="32" fill="${swatch(s)}"/>`).join('')
    + Object.entries(signs).map(([key, s]) => `<g transform="translate(${s[0]} ${s[1]})">${sign(key, s)}</g>`).join('') + '</svg>';
  mkdirSync(out, { recursive: true });
  const save = (file, svg) => sharp(Buffer.from(svg)).removeAlpha().png().toFile(`${out}${file}.png`);
  await save('color', sheet('#000', (s) => s[0], (_, s) => s[4]));
  await save('surface', sheet('#00ff00', ([, metal, rough]) => `#00${hex(rough)}${hex(metal)}`, (key, s) => `<rect width="${s[2]}" height="${s[3]}" fill="${glossy.includes(key) ? '#004019' : '#007000'}"/>`));
  await save('glow', sheet('#000', (s) => s[3] ?? '#000', (key, s) => (glowing.includes(key) ? `<g opacity=".55">${s[4]}</g>` : '')));
  writeFileSync(`${out}atlas.json`, JSON.stringify({
    swatches: Object.fromEntries(Object.keys(swatches).map((n, i) => [n, at(i).map((v) => (v + 16) / SIZE)])),
    signs: Object.fromEntries(Object.entries(signs).map(([n, s]) => [n, s.slice(0, 4).map((v) => v / SIZE)])),
  }));
}

/**
 * One texture holds the colour of everything on a car but its paint and glass, so each car needs only three materials.
 * Flat colours are 32 px squares from the top left, 16 to a row; signs are below. cars.py reads sheet/atlas.json.
 */
// name: [colour, metalness, roughness, glow]
const SWATCHES = {
  rubber: ['#17181a', 0, 0.92], plastic: ['#1d1f22', 0, 0.65], gloss: ['#0b0c0e', 0, 0.16], gap: ['#08090a', 0, 0.9],
  under: ['#101113', 0, 0.95], chrome: ['#d9dde0', 1, 0.16], alloy: ['#b4b9bf', 0.85, 0.32], dark_alloy: ['#3b3e43', 0.8, 0.36],
  disc: ['#7d8085', 0.9, 0.42], caliper: ['#a81f1f', 0, 0.4], led: ['#f6fbff', 0, 0.15, '#c4d4e0'], lens: ['#aebcc6', 0.6, 0.1, '#3c444a'],
  tail: ['#5e080c', 0, 0.15, '#3a0305'], tail_led: ['#ff2a2a', 0, 0.2, '#c01414'], amber: ['#f08a1c', 0, 0.2, '#5a2c04'], cabin: ['#2a2b2f', 0, 0.85],
  seat: ['#4a4642', 0, 0.8], headliner: ['#8d8981', 0, 0.95], screen: ['#1c3346', 0, 0.2, '#16405e'], white: ['#eef0f0', 0, 0.35],
  blue_light: ['#1546d8', 0, 0.15, '#0f36c0'], red_light: ['#d81a1a', 0, 0.15, '#b01010'], black_paint: ['#101216', 0.1, 0.25], mirror: ['#9fb0bb', 0.9, 0.06], seam: ['#2b2d30', 0, 0.9], far_glass: ['#23292d', 0, 0.12],
};
// name: [x, y, w, h, svg]
const checks = Array.from({ length: 48 }, (_, i) => `<rect x="${(i % 24) * 20}" y="${(i / 24 | 0) * 20}" width="20" height="20" fill="${(i + (i / 24 | 0)) % 2 ? '#f3f3ee' : '#111214'}"/>`).join('');
const SIGNS = {
  plate: [4, 100, 240, 60, `<rect width="240" height="60" fill="#eceee9"/><rect x="3" y="3" width="234" height="54" rx="6" fill="none" stroke="#23314f" stroke-width="3"/>${text(120, 45, 42, 'KIT 5180', '#23314f', 'letter-spacing="2"')}`],
  taxi: [260, 100, 240, 60, `<rect width="240" height="60" fill="#fff6d8"/>${text(120, 49, 52, 'TAXI', '#15161a', 'letter-spacing="10"')}`],
  police: [4, 172, 480, 80, `<rect width="480" height="80" fill="#101216"/>${text(240, 65, 72, 'POLICE', '#eef0f0', 'letter-spacing="16"')}`],
  checks: [4, 264, 480, 40, checks],
};
await atlas(SWATCHES, SIGNS, { glowing: ['taxi'], glossy: ['police'] });
