// Genere tous les assets du projet, en Node, sans dependance native.
//
//   assets/*.png     planches de pixel art (tuiles, personnages, creatures,
//                    decors, objets) exportees depuis le code du jeu lui-meme
//   build/icon.png   icone de l application de bureau
//   android/.../res  icones du lanceur Android (si le projet natif existe)
//
// Les planches sont produites en executant le vrai code de rendu du jeu sur
// un mini-canvas ecrit ici : ce qui est exporte est donc, au pixel pres, ce
// qui s affiche en jeu. Encodeur PNG maison (zlib de Node).

import zlib from 'node:zlib'
import fs from 'node:fs'
import path from 'node:path'
import { pathToFileURL } from 'node:url'

/* ================================================================== */
/* Encodeur PNG                                                       */
/* ================================================================== */

const CRC = (() => {
  const t = new Int32Array(256)
  for (let n = 0; n < 256; n++) {
    let c = n
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1
    t[n] = c
  }
  return t
})()

const crc32 = buf => {
  let c = -1
  for (let i = 0; i < buf.length; i++) c = CRC[(c ^ buf[i]) & 0xff] ^ (c >>> 8)
  return (c ^ -1) >>> 0
}

function chunk(type, data) {
  const len = Buffer.alloc(4)
  len.writeUInt32BE(data.length)
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data])
  const crc = Buffer.alloc(4)
  crc.writeUInt32BE(crc32(body))
  return Buffer.concat([len, body, crc])
}

function encodePNG(w, h, rgba) {
  const stride = w * 4
  const raw = Buffer.alloc((stride + 1) * h)
  for (let y = 0; y < h; y++) {
    raw[y * (stride + 1)] = 0
    rgba.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride)
  }
  const ihdr = Buffer.alloc(13)
  ihdr.writeUInt32BE(w, 0)
  ihdr.writeUInt32BE(h, 4)
  ihdr[8] = 8
  ihdr[9] = 6
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0))
  ])
}

/* ================================================================== */
/* Mini-canvas : juste ce dont le code de rendu du jeu a besoin        */
/* ================================================================== */

function parseColor(s) {
  if (typeof s !== 'string') return [0, 0, 0, 255]
  if (s[0] === '#') {
    const h = s.length === 4
      ? s[1] + s[1] + s[2] + s[2] + s[3] + s[3]
      : s.slice(1)
    return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16), 255]
  }
  const m = s.match(/rgba?\(([^)]+)\)/)
  if (m) {
    const v = m[1].split(',').map(x => parseFloat(x))
    return [v[0] | 0, v[1] | 0, v[2] | 0, Math.round((v[3] ?? 1) * 255)]
  }
  return [0, 0, 0, 255]
}

class Ctx {
  constructor(cv) {
    this.cv = cv
    this.fillStyle = '#000000'
    this.strokeStyle = '#000000'
    this.globalAlpha = 1
    this.imageSmoothingEnabled = false
    this._ellipse = null
  }
  _blend(x, y, c) {
    const cv = this.cv
    if (x < 0 || y < 0 || x >= cv.width || y >= cv.height) return
    const a = (c[3] / 255) * this.globalAlpha
    if (a <= 0) return
    const i = ((y | 0) * cv.width + (x | 0)) * 4
    const d = cv.data
    const da = d[i + 3] / 255
    const oa = a + da * (1 - a)
    for (let k = 0; k < 3; k++) {
      d[i + k] = Math.round((c[k] * a + d[i + k] * da * (1 - a)) / (oa || 1))
    }
    d[i + 3] = Math.round(oa * 255)
  }
  fillRect(x, y, w, h) {
    const c = parseColor(this.fillStyle)
    for (let j = 0; j < Math.round(h); j++) {
      for (let i = 0; i < Math.round(w); i++) this._blend(Math.round(x) + i, Math.round(y) + j, c)
    }
  }
  clearRect(x, y, w, h) {
    for (let j = 0; j < Math.round(h); j++) {
      for (let i = 0; i < Math.round(w); i++) {
        const px = Math.round(x) + i
        const py = Math.round(y) + j
        if (px < 0 || py < 0 || px >= this.cv.width || py >= this.cv.height) continue
        this.cv.data.fill(0, (py * this.cv.width + px) * 4, (py * this.cv.width + px) * 4 + 4)
      }
    }
  }
  beginPath() { this._ellipse = null }
  ellipse(cx, cy, rx, ry) { this._ellipse = [cx, cy, rx, ry] }
  arc(cx, cy, r) { this._ellipse = [cx, cy, r, r] }
  fill() {
    if (!this._ellipse) return
    const [cx, cy, rx, ry] = this._ellipse
    const c = parseColor(this.fillStyle)
    for (let y = Math.floor(cy - ry); y <= Math.ceil(cy + ry); y++) {
      for (let x = Math.floor(cx - rx); x <= Math.ceil(cx + rx); x++) {
        const nx = (x + 0.5 - cx) / rx
        const ny = (y + 0.5 - cy) / ry
        if (nx * nx + ny * ny <= 1) this._blend(x, y, c)
      }
    }
  }
  drawImage(src, sx, sy, sw, sh, dx, dy, dw, dh) {
    if (dx === undefined) { dx = sx; dy = sy; dw = src.width; dh = src.height; sx = 0; sy = 0; sw = src.width; sh = src.height }
    else if (dw === undefined) { dw = sw; dh = sh; sw = src.width; sh = src.height; sx = 0; sy = 0 }
    for (let y = 0; y < Math.round(dh); y++) {
      const py = sy + Math.floor((y * sh) / dh)
      for (let x = 0; x < Math.round(dw); x++) {
        const px = sx + Math.floor((x * sw) / dw)
        if (px < 0 || py < 0 || px >= src.width || py >= src.height) continue
        const i = (py * src.width + px) * 4
        this._blend(Math.round(dx) + x, Math.round(dy) + y,
          [src.data[i], src.data[i + 1], src.data[i + 2], src.data[i + 3]])
      }
    }
  }
  save() {} restore() {} translate() {} scale() {} stroke() {} fillText() {} moveTo() {} lineTo() {}
  createRadialGradient() { return { addColorStop() {} } }
  createLinearGradient() { return { addColorStop() {} } }
}

class Canvas {
  constructor(w = 1, h = 1) { this._w = w; this._h = h; this.data = Buffer.alloc(w * h * 4) }
  get width() { return this._w }
  set width(v) { this._w = v | 0; this.data = Buffer.alloc(this._w * this._h * 4) }
  get height() { return this._h }
  set height(v) { this._h = v | 0; this.data = Buffer.alloc(this._w * this._h * 4) }
  getContext() { return this._ctx || (this._ctx = new Ctx(this)) }
  toDataURL() { return 'data:image/png;base64,' + encodePNG(this._w, this._h, this.data).toString('base64') }
  png() { return encodePNG(this._w, this._h, this.data) }
}

globalThis.document = { createElement: tag => (tag === 'canvas' ? new Canvas() : {}) }

const blank = (w, h) => new Canvas(w, h)

function scaleUp(src, n) {
  const out = new Canvas(src.width * n, src.height * n)
  out.getContext().drawImage(src, 0, 0, src.width, src.height, 0, 0, out.width, out.height)
  return out
}

/* ================================================================== */
/* Planches                                                           */
/* ================================================================== */

const root = process.cwd()
let written = 0

function write(rel, buf) {
  const full = path.join(root, rel)
  fs.mkdirSync(path.dirname(full), { recursive: true })
  fs.writeFileSync(full, buf)
  written++
  console.log('  + ' + rel.padEnd(42) + String(buf.length).padStart(7) + ' o')
}

// Assemble une grille de sprites, exporte en 1x (source) et 4x (lisible).
function sheet(name, cells, cols) {
  const cw = Math.max(...cells.map(c => c.img.width))
  const ch = Math.max(...cells.map(c => c.img.height))
  const rows = Math.ceil(cells.length / cols)
  const out = blank(cw * cols, ch * rows)
  const g = out.getContext()
  cells.forEach((c, i) => {
    const x = (i % cols) * cw + Math.floor((cw - c.img.width) / 2)
    const y = Math.floor(i / cols) * ch + (ch - c.img.height)
    g.drawImage(c.img, x, y)
  })
  write(`assets/${name}.png`, out.png())
  write(`assets/${name}@4x.png`, scaleUp(out, 4).png())
  return { cw, ch, cols, rows, cells: cells.map(c => c.name) }
}

/* ================================================================== */
/* Icone de l application                                             */
/* ================================================================== */

const hex = c => [parseInt(c.slice(1, 3), 16), parseInt(c.slice(3, 5), 16), parseInt(c.slice(5, 7), 16), 255]
const NIGHT = hex('#0b101c')
const EDGE = hex('#2f3f5a')
const RED = hex('#e8503a')
const ORANGE = hex('#f5992f')
const YELLOW = hex('#ffdb6b')
const LOG = hex('#8a6236')
const LOG_D = hex('#5c4022')
const EMBER = hex('#3d2a18')

const FLAME = [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 8, 8, 7, 5]

function drawIcon(background) {
  const S = 32
  const cv = blank(S, S)
  const put = (x, y, c) => cv.getContext()._blend(x, y, c)
  const bar = (x, y, w, c) => { for (let i = 0; i < w; i++) put(x + i, y, c) }

  if (background) {
    for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) put(x, y, NIGHT)
    for (let i = 0; i < S; i++) { put(i, 0, EDGE); put(i, S - 1, EDGE); put(0, i, EDGE); put(S - 1, i, EDGE) }
    for (const [x, y] of [[0, 0], [S - 1, 0], [0, S - 1], [S - 1, S - 1]]) {
      cv.data.fill(0, (y * S + x) * 4, (y * S + x) * 4 + 4)
    }
  }

  FLAME.forEach((hw, i) => {
    const y = 4 + i
    const x0 = 16 - hw
    const x1 = 16 + hw - 1
    for (let x = x0; x <= x1; x++) {
      const d = Math.min(x - x0, x1 - x)
      put(x, y, d < 1 ? RED : d < 3 ? ORANGE : YELLOW)
    }
  })

  bar(5, 24, 22, LOG)
  bar(4, 25, 24, LOG_D)
  bar(6, 26, 20, LOG)
  bar(8, 27, 16, EMBER)
  put(9, 24, LOG_D); put(20, 24, LOG_D); put(13, 26, LOG_D)
  return cv
}

function foreground(size, glyph) {
  const out = blank(size, size)
  const inner = scaleUp(glyph, Math.max(1, Math.round((size * 0.62) / glyph.width)))
  const off = Math.round((size - inner.width) / 2)
  out.getContext().drawImage(inner, off, off)
  return out
}

/* ================================================================== */
/* Execution                                                          */
/* ================================================================== */

const src = pathToFileURL(path.join(root, 'src/render/sprites.js')).href
const { buildAssets, buildPlayerSet, SHIRTS, assets } = await import(src)

console.log('Generation des assets…')
buildAssets()

// --- terrain
const TILE_NAMES = ['eau profonde', 'eau', 'sable', 'prairie', 'steppe', 'roche', 'neige']
write('assets/tileset.png', assets.tiles.png())
write('assets/tileset@4x.png', scaleUp(assets.tiles, 4).png())

// --- personnages : 8 tenues x 6 poses
const chars = []
SHIRTS.forEach((_, i) => {
  const set = buildPlayerSet(i, i % 4, (i * 3) % 5)
  for (const dir of ['down', 'up', 'side']) {
    chars.push({ name: `tenue${i}-${dir}-0`, img: set[dir][0] })
    chars.push({ name: `tenue${i}-${dir}-1`, img: set[dir][1] })
  }
})
sheet('characters', chars, 6)

// --- creatures
const mobs = []
for (const dir of ['down', 'up', 'side']) {
  mobs.push({ name: `desseche-${dir}-0`, img: assets.mobs.husk[dir][0] })
  mobs.push({ name: `desseche-${dir}-1`, img: assets.mobs.husk[dir][1] })
}
mobs.push({ name: 'gluant-0', img: assets.mobs.slime.down[0] })
mobs.push({ name: 'gluant-1', img: assets.mobs.slime.down[1] })
sheet('mobs', mobs, 6)

// --- decors
const props = []
for (const [k, v] of Object.entries(assets.props)) {
  if (Array.isArray(v)) v.forEach((img, i) => props.push({ name: `${k}-${i}`, img }))
  else props.push({ name: k, img: v })
}
sheet('props', props, 5)

// --- objets
sheet('items', Object.entries(assets.icons).map(([name, img]) => ({ name, img })), 5)

// --- icones de l application
const square = drawIcon(true)
const glyph = drawIcon(false)
write('assets/icon.png', scaleUp(square, 8).png())
write('build/icon.png', scaleUp(square, 16).png())

const res = 'android/app/src/main/res'
if (fs.existsSync(path.join(root, res))) {
  const DPI = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
  const FG = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }
  for (const [dpi, size] of Object.entries(DPI)) {
    const out = blank(size, size)
    out.getContext().drawImage(square, 0, 0, 32, 32, 0, 0, size, size)
    write(`${res}/mipmap-${dpi}/ic_launcher.png`, out.png())
    write(`${res}/mipmap-${dpi}/ic_launcher_round.png`, out.png())
    write(`${res}/mipmap-${dpi}/ic_launcher_foreground.png`, foreground(FG[dpi], glyph).png())
  }
  write(`${res}/values/ic_launcher_background.xml`, Buffer.from(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">#0B101C</color>\n</resources>\n', 'utf8'))
} else {
  console.log('  (pas de projet android/ : icones du lanceur ignorees)')
}

// --- notice
write('assets/README.md', Buffer.from(`# Assets

Planches de pixel art du jeu, **exportees depuis le code** par
\`npm run assets\` (script \`scripts/assets.mjs\`).

| Fichier | Contenu |
| --- | --- |
| \`tileset.png\` | ${TILE_NAMES.length} terrains x 4 variantes, tuiles de 16 px |
| \`characters.png\` | 8 tenues x 3 orientations x 2 images |
| \`mobs.png\` | desseche (3 orientations x 2 images), gluant (2 images) |
| \`props.png\` | arbres, rochers, buissons, cactus, feu de camp, murs, coffre |
| \`items.png\` | icones d objets et de ressources |
| \`icon.png\` | icone de l application |

Les versions \`@4x\` sont la uniquement pour etre regardees : elles ne sont pas
utilisees par le jeu.

## Modifier l art

La source fait autorite : \`src/render/sprites.js\`. Chaque sprite y est une
carte de pixels (une lettre = une couleur de palette). Modifiez-la, relancez
\`npm run assets\`, et les planches suivent.

Le jeu ne charge aucun fichier image au demarrage : il redessine tout depuis
ces cartes de pixels. Zero requete reseau, zero temps de chargement.
`, 'utf8'))

console.log(`\n${written} fichiers generes.`)
