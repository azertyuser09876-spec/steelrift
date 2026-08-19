// Createur de personnage : un apercu anime dessine avec les memes sprites
// que le jeu, et des reglages pour chaque couche.

import {
  SKINS, HAIR_COLORS, SHIRTS, PANTS, SHOES, HAIRSTYLES,
  normalizeLook, randomLook, countCombos
} from '../render/look.js'
import { buildPlayerSet } from '../render/sprites.js'

const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]))

const PARTS = [
  { key: 'skin', label: 'Peau', colors: SKINS },
  { key: 'hairColor', label: 'Cheveux', colors: HAIR_COLORS },
  { key: 'shirt', label: 'Haut', colors: SHIRTS },
  { key: 'pants', label: 'Pantalon', colors: PANTS },
  { key: 'shoes', label: 'Chaussures', colors: SHOES }
]

export class Creator {
  constructor(root, look, onChange) {
    this.root = root
    this.look = normalizeLook(look)
    this.onChange = onChange
    this.dir = 0
    this.walking = true
    this.t = 0
    this.raf = null
  }

  html() {
    return `
      <div class="creator">
        <div class="preview">
          <canvas id="cr-cv" width="132" height="176"></canvas>
          <div class="preview-ctl">
            <button id="cr-turn" title="Tourner">&#8635;</button>
            <button id="cr-walk" title="Animer" aria-pressed="${this.walking}">&#9654;</button>
          </div>
        </div>
        <div class="creator-opts">
          <div class="eyebrow">Coiffure</div>
          <div class="chips" id="cr-hair">
            ${HAIRSTYLES.map((h, i) =>
              `<button class="chip-btn" data-hair="${i}" aria-pressed="${i === this.look.hair}">${esc(h.name)}</button>`).join('')}
          </div>
          ${PARTS.map(p => `
            <div class="eyebrow">${p.label}</div>
            <div class="swatches" data-part="${p.key}">
              ${p.colors.map((c, i) =>
                `<button class="sw" data-i="${i}" aria-pressed="${i === this.look[p.key]}" style="background:${c}" title="${p.label} ${i + 1}"></button>`).join('')}
            </div>`).join('')}
          <div class="eyebrow">Details</div>
          <div class="chips">
            <button class="chip-btn" data-flag="beard" aria-pressed="${!!this.look.beard}">Barbe</button>
            <button class="chip-btn" data-flag="glasses" aria-pressed="${!!this.look.glasses}">Lunettes</button>
            <button class="chip-btn" id="cr-rand">Au hasard</button>
          </div>
          <p class="hint" style="margin-bottom:0">${countCombos().toLocaleString('fr-FR')} apparences possibles.</p>
        </div>
      </div>`
  }

  bind() {
    const q = sel => this.root.querySelectorAll(sel)

    q('[data-hair]').forEach(b => {
      b.onclick = () => {
        this.look.hair = +b.dataset.hair
        q('[data-hair]').forEach(x => x.setAttribute('aria-pressed', x === b))
        this.changed()
      }
    })

    q('[data-part]').forEach(row => {
      row.onclick = e => {
        const b = e.target.closest('.sw')
        if (!b) return
        this.look[row.dataset.part] = +b.dataset.i
        row.querySelectorAll('.sw').forEach(x => x.setAttribute('aria-pressed', x === b))
        this.changed()
      }
    })

    q('[data-flag]').forEach(b => {
      b.onclick = () => {
        const k = b.dataset.flag
        this.look[k] = this.look[k] ? 0 : 1
        b.setAttribute('aria-pressed', !!this.look[k])
        this.changed()
      }
    })

    const rand = this.root.querySelector('#cr-rand')
    if (rand) rand.onclick = () => {
      this.look = randomLook()
      this.refreshControls()
      this.changed()
    }

    const turn = this.root.querySelector('#cr-turn')
    if (turn) turn.onclick = () => { this.dir = (this.dir + 1) % 4 }

    const walk = this.root.querySelector('#cr-walk')
    if (walk) walk.onclick = () => {
      this.walking = !this.walking
      walk.setAttribute('aria-pressed', this.walking)
    }

    this.canvas = this.root.querySelector('#cr-cv')
    this.start()
  }

  refreshControls() {
    const q = sel => this.root.querySelectorAll(sel)
    q('[data-hair]').forEach(b => b.setAttribute('aria-pressed', +b.dataset.hair === this.look.hair))
    q('[data-part]').forEach(row => {
      row.querySelectorAll('.sw').forEach(b =>
        b.setAttribute('aria-pressed', +b.dataset.i === this.look[row.dataset.part]))
    })
    q('[data-flag]').forEach(b => b.setAttribute('aria-pressed', !!this.look[b.dataset.flag]))
  }

  changed() {
    if (this.onChange) this.onChange(normalizeLook(this.look))
  }

  start() {
    this.stop()
    const cv = this.canvas
    if (!cv) return
    const g = cv.getContext('2d')
    let last = performance.now()
    const loop = now => {
      try { this.frame(g, cv, now, last); last = now } catch (err) { this.error = err }
      this.raf = requestAnimationFrame(loop)
    }
    this.raf = requestAnimationFrame(loop)
  }

  frame(g, cv, now, last) {
    {
      const dt = Math.min(0.05, (now - last) / 1000)
      if (this.walking) this.t += dt * 6
      g.imageSmoothingEnabled = false
      g.clearRect(0, 0, cv.width, cv.height)

      // sol : un disque d'ombre, comme en jeu
      g.fillStyle = 'rgba(0,0,0,0.3)'
      g.beginPath()
      g.ellipse(cv.width / 2, 150, 30, 11, 0, 0, Math.PI * 2)
      g.fill()

      const set = buildPlayerSet(this.look)
      const key = this.dir === 0 ? 'down' : this.dir === 1 ? 'side' : this.dir === 2 ? 'up' : 'side'
      const frame = this.walking ? ((Math.floor(this.t) % 2) + 2) % 2 : 0
      const img = set[key][frame] || set[key][0]
      if (!img) { this.diag = { key, frame, t: this.t, dirs: Object.keys(set) }; return }
      const S = 9
      const x = Math.round((cv.width - img.width * S) / 2)
      const y = Math.round(154 - img.height * S)
      if (this.dir === 3) {
        g.save()
        g.translate(x + img.width * S, y)
        g.scale(-1, 1)
        g.drawImage(img, 0, 0, img.width * S, img.height * S)
        g.restore()
      } else {
        g.drawImage(img, x, y, img.width * S, img.height * S)
      }
    }
  }

  stop() {
    if (this.raf) cancelAnimationFrame(this.raf)
    this.raf = null
  }
}
