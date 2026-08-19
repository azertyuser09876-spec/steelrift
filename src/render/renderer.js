import { TILE, RESOURCES } from '../world/world.js'
import { assets, buildPlayerSet, VARIANTS } from './sprites.js'
import { hash2, clamp } from '../core/rng.js'
import { STRUCTS } from '../game/game.js'
import { T } from '../world/world.js'

// Couleur d un terrain sur la minicarte.
const MINI = ['#12305a', '#2a6ba0', '#d9c48b', '#4f8f45', '#9d9a58', '#6e7484', '#e2eaf2']
const MINI_SPAN = 128   // cases visibles de part et d autre

export class Renderer {
  constructor(canvas) {
    this.canvas = canvas
    this.ctx = canvas.getContext('2d', { alpha: false })
    this.light = document.createElement('canvas')
    this.lctx = this.light.getContext('2d')
    this.scale = 3
    this.cam = { x: 0, y: 0 }
    this.shake = 0
    this.resize()
  }

  // La minicarte est reconstruite deux fois par seconde seulement :
  // 16 000 lectures de tuiles par image seraient inutiles.
  buildMinimap(game, force) {
    const now = game.worldTime
    if (!force && this.miniAt !== undefined && now - this.miniAt < 0.5) return
    this.miniAt = now
    if (!this.mini) {
      this.mini = document.createElement('canvas')
      this.mini.width = MINI_SPAN
      this.mini.height = MINI_SPAN
    }
    const g = this.mini.getContext('2d')
    const cx = Math.floor(game.me.x / TILE) - MINI_SPAN / 2
    const cy = Math.floor(game.me.y / TILE) - MINI_SPAN / 2
    this.miniOrigin = { cx, cy }
    const img = g.createImageData(MINI_SPAN, MINI_SPAN)
    const d = img.data
    for (let y = 0; y < MINI_SPAN; y++) {
      for (let x = 0; x < MINI_SPAN; x++) {
        const t = game.world.tile(cx + x, cy + y)
        const hex = MINI[t] || '#000000'
        const i = (y * MINI_SPAN + x) * 4
        d[i] = parseInt(hex.slice(1, 3), 16)
        d[i + 1] = parseInt(hex.slice(3, 5), 16)
        d[i + 2] = parseInt(hex.slice(5, 7), 16)
        d[i + 3] = 255
      }
    }
    g.putImageData(img, 0, 0)
  }

  // Dessine la minicarte dans un canvas du HUD.
  drawMinimap(game, target) {
    this.buildMinimap(game)
    const g = target.getContext('2d')
    const S = target.width / MINI_SPAN
    g.imageSmoothingEnabled = false
    g.clearRect(0, 0, target.width, target.height)
    g.drawImage(this.mini, 0, 0, target.width, target.height)

    const { cx, cy } = this.miniOrigin
    const put = (wx, wy, color, size) => {
      const x = (wx / TILE - cx) * S
      const y = (wy / TILE - cy) * S
      if (x < 0 || y < 0 || x > target.width || y > target.height) return
      g.fillStyle = color
      g.fillRect(Math.round(x) - size, Math.round(y) - size, size * 2, size * 2)
    }

    for (const st of game.structures.values()) {
      const c = st.type === 'campfire' ? (st.fuel > 0 ? '#f5992f' : '#6b4a2c')
        : st.type === 'bed' ? '#c04a7a' : st.type === 'chest' ? '#e0bb54' : '#8a6236'
      put(st.tx * TILE + 8, st.ty * TILE + 8, c, 2)
    }
    for (const m of game.mobs.values()) put(m.x, m.y, '#d0453f', 1)
    for (const n of game.npcs.values()) {
      put(n.x, n.y, n.kind === 'trader' ? '#f0a830' : n.kind === 'comp' ? '#5fd1e0' : '#e8dcc8', 1)
    }
    for (const p of game.players.values()) {
      if (p.id === game.myId) continue
      put(p.x, p.y, '#5fd1e0', 2)
    }

    // le joueur, avec une fleche vers son lit
    put(game.me.x, game.me.y, '#ffffff', 2)
    if (game.home) {
      const hx = game.home.tx * TILE + 8
      const hy = game.home.ty * TILE + 8
      const dx = hx - game.me.x
      const dy = hy - game.me.y
      const d = Math.hypot(dx, dy) || 1
      const r = Math.min(d / TILE * S, target.width / 2 - 6)
      g.fillStyle = '#c04a7a'
      g.fillRect(
        Math.round(target.width / 2 + (dx / d) * r) - 1,
        Math.round(target.height / 2 + (dy / d) * r) - 1, 3, 3)
    }

    g.strokeStyle = 'rgba(0,0,0,0.55)'
    g.strokeRect(0.5, 0.5, target.width - 1, target.height - 1)
  }

  resize() {
    const w = Math.max(320, Math.floor(innerWidth))
    const h = Math.max(240, Math.floor(innerHeight))
    this.canvas.width = w
    this.canvas.height = h
    this.light.width = w
    this.light.height = h
    this.scale = clamp(Math.round(Math.min(w / 400, h / 260)), 2, 5)
    this.ctx.imageSmoothingEnabled = false
  }

  screenToWorld(sx, sy) {
    return { x: sx / this.scale + this.cam.x, y: sy / this.scale + this.cam.y }
  }

  draw(game, dt) {
    const g = this.ctx
    const s = this.scale
    const w = this.canvas.width
    const h = this.canvas.height
    const vw = w / s
    const vh = h / s

    const p = game.me
    let cx = p.x - vw / 2
    let cy = p.y - vh / 2
    this.cam.x += (cx - this.cam.x) * Math.min(1, dt * 8)
    this.cam.y += (cy - this.cam.y) * Math.min(1, dt * 8)
    if (this.shake > 0) this.shake -= dt
    const ox = Math.round(this.cam.x) - (this.shake > 0 ? Math.round((Math.random() - 0.5) * 4) : 0)
    const oy = Math.round(this.cam.y) - (this.shake > 0 ? Math.round((Math.random() - 0.5) * 4) : 0)

    g.setTransform(1, 0, 0, 1, 0, 0)
    g.imageSmoothingEnabled = false
    g.fillStyle = '#0b101c'
    g.fillRect(0, 0, w, h)
    g.setTransform(s, 0, 0, s, -ox * s, -oy * s)

    const t0x = Math.floor(ox / TILE) - 1
    const t0y = Math.floor(oy / TILE) - 1
    const t1x = t0x + Math.ceil(vw / TILE) + 3
    const t1y = t0y + Math.ceil(vh / TILE) + 3

    // ---- terrain
    const atlas = assets.tiles
    for (let ty = t0y; ty < t1y; ty++) {
      for (let tx = t0x; tx < t1x; tx++) {
        const type = game.world.tile(tx, ty)
        const v = (hash2(tx, ty, 1337) * VARIANTS) | 0
        g.drawImage(atlas, v * TILE, type * TILE, TILE, TILE, tx * TILE, ty * TILE, TILE, TILE)
      }
    }

    // ---- objets tries par profondeur
    const list = []
    this.lamps = []
    for (let ty = t0y; ty < t1y; ty++) {
      for (let tx = t0x; tx < t1x; tx++) {
        const st = game.structures.get(tx + ',' + ty)
        if (st) { list.push({ y: ty * TILE + 16, kind: 'struct', o: st }); continue }
        const r = game.resourceAt(tx, ty)
        if (r) {
          list.push({ y: ty * TILE + 16, kind: 'res', r, tx, ty })
          const def = RESOURCES[r]
          if (def && def.light) this.lamps.push([tx * TILE + 8, ty * TILE + 2, def.light])
        }
      }
    }
    for (const d of game.drops.values()) list.push({ y: d.y, kind: 'drop', o: d })
    for (const m of game.mobs.values()) list.push({ y: m.y, kind: 'mob', o: m })
    for (const pl of game.players.values()) list.push({ y: pl.y, kind: 'player', o: pl })
    for (const n of game.npcs.values()) list.push({ y: n.y, kind: 'npc', o: n })
    list.sort((a, b) => a.y - b.y)

    const bob = Math.sin(game.worldTime * 3)
    for (const it of list) {
      if (it.kind === 'res') this.drawResource(g, it.r, it.tx, it.ty)
      else if (it.kind === 'struct') this.drawStruct(g, it.o, game)
      else if (it.kind === 'drop') this.drawDrop(g, it.o, bob)
      else if (it.kind === 'mob') this.drawMob(g, it.o)
      else if (it.kind === 'npc') this.drawNpc(g, it.o, game)
      else this.drawPlayer(g, it.o, game)
    }

    // ---- particules et textes flottants
    for (const q of game.particles) {
      g.globalAlpha = clamp(q.t * 2.5, 0, 1)
      g.fillStyle = q.color
      g.fillRect(Math.round(q.x), Math.round(q.y), 2, 2)
    }
    g.globalAlpha = 1

    g.font = '7px monospace'
    g.textAlign = 'center'
    for (const f of game.floats) {
      g.globalAlpha = clamp(f.t * 1.6, 0, 1)
      g.fillStyle = '#000'
      g.fillText(f.text, Math.round(f.x) + 1, Math.round(f.y) + 1)
      g.fillStyle = f.color
      g.fillText(f.text, Math.round(f.x), Math.round(f.y))
    }
    g.globalAlpha = 1

    // ---- curseur de visee / case ciblee
    if (game.aim) {
      const tx = Math.floor(game.aim.x / TILE)
      const ty = Math.floor(game.aim.y / TILE)
      const eq = game.equipped()
      g.strokeStyle = 'rgba(240,168,48,0.55)'
      g.lineWidth = 1
      g.strokeRect(tx * TILE + 0.5, ty * TILE + 0.5, TILE - 1, TILE - 1)
      if (eq) g.strokeRect(tx * TILE + 2.5, ty * TILE + 2.5, TILE - 5, TILE - 5)
    }

    if (game.rain > 0.5) this.drawRain(game, ox, oy, vw, vh)
    this.drawNight(game, s, ox, oy, w, h)
    g.setTransform(1, 0, 0, 1, 0, 0)
  }

  drawResource(g, type, tx, ty) {
    const set = assets.props[type]
    if (!set) return
    // certaines ressources ont plusieurs variantes : une foret d arbres
    // identiques se lit comme un mur uni
    const spr = Array.isArray(set)
      ? set[Math.floor(hash2(tx, ty, 4242) * set.length) % set.length]
      : set
    if (!spr) return
    const x = tx * TILE + (TILE - spr.width) / 2
    const y = ty * TILE + TILE - spr.height + 2
    g.drawImage(assets.shadow, tx * TILE, ty * TILE + TILE - 6)
    g.drawImage(spr, Math.round(x), Math.round(y))
  }

  drawStruct(g, s, game) {
    if (s.type === 'campfire') {
      const lit = s.fuel > 0
      const frames = assets.props.campfire
      const spr = lit ? frames[(game.worldTime * 8 | 0) % 2] : frames[1]
      g.globalAlpha = lit ? 1 : 0.65
      g.drawImage(spr, s.tx * TILE, s.ty * TILE + TILE - spr.height)
      g.globalAlpha = 1
      return
    }
    const spr = assets.props[s.type]
    if (!spr) return
    g.drawImage(spr, s.tx * TILE, s.ty * TILE + TILE - spr.height)
  }

  drawDrop(g, d, bob) {
    const spr = assets.icons[d.item]
    if (!spr) return
    const y = Math.round(d.y - 10 + bob)
    g.drawImage(assets.shadow, Math.round(d.x - 8), Math.round(d.y - 2), 16, 5)
    g.drawImage(spr, Math.round(d.x - spr.width / 2), y)
    if (d.n > 1) {
      g.font = '6px monospace'
      g.textAlign = 'center'
      g.fillStyle = '#000'
      g.fillText('x' + d.n, Math.round(d.x) + 1, y + 1)
      g.fillStyle = '#f0e3c0'
      g.fillText('x' + d.n, Math.round(d.x), y)
    }
  }

  frameOf(set, dir, anim, moving) {
    const key = dir === 0 ? 'down' : dir === 1 ? 'up' : 'side'
    const f = moving ? (Math.floor(anim) % 2) : 0
    return { img: set[key][f], flip: dir === 2 }
  }

  blit(g, img, x, y, flip, tint) {
    if (flip) {
      g.save()
      g.translate(Math.round(x) + img.width, Math.round(y))
      g.scale(-1, 1)
      g.drawImage(img, 0, 0)
      g.restore()
    } else {
      g.drawImage(img, Math.round(x), Math.round(y))
    }
    if (tint) {
      g.save()
      g.globalCompositeOperation = 'source-atop'
      g.globalAlpha = tint.a
      g.fillStyle = tint.c
      g.fillRect(Math.round(x) - 2, Math.round(y) - 2, img.width + 4, img.height + 4)
      g.restore()
    }
  }

  drawMob(g, m) {
    const set = assets.mobs[m.type]
    if (!set) return
    const { img, flip } = this.frameOf(set, m.dir, m.anim, true)
    g.drawImage(assets.shadow, Math.round(m.x - 8), Math.round(m.y - 2))
    g.globalAlpha = 1
    this.blit(g, img, m.x - img.width / 2, m.y - img.height + 4, flip)
    if (m.hurt > 0) {
      g.globalAlpha = clamp(m.hurt * 3, 0, 0.7)
      g.fillStyle = '#ff6a4a'
      g.fillRect(Math.round(m.x - img.width / 2), Math.round(m.y - img.height + 4), img.width, img.height)
      g.globalAlpha = 1
    }
  }

  drawPlayer(g, p, game) {
    if (p.ghost) return
    const set = buildPlayerSet(p.look)
    const { img, flip } = this.frameOf(set, p.dir, p.anim, p.moving)
    g.drawImage(assets.shadow, Math.round(p.x - 8), Math.round(p.y - 1))
    g.globalAlpha = p.dead ? 0.35 : 1
    this.blit(g, img, p.x - img.width / 2, p.y - img.height + 4, flip)
    g.globalAlpha = 1

    if (p.hurt > 0) {
      g.globalAlpha = clamp(p.hurt * 2.6, 0, 0.7)
      g.fillStyle = '#ff6a4a'
      g.fillRect(Math.round(p.x - img.width / 2), Math.round(p.y - img.height + 4), img.width, img.height)
      g.globalAlpha = 1
    }

    if (p.swing > 0) {
      const t = 1 - p.swing / 0.3
      const a = (p.swingDir ?? 0) - 0.7 + t * 1.4
      const r = 12 + t * 8
      g.strokeStyle = 'rgba(255,236,190,0.85)'
      g.lineWidth = 2
      g.beginPath()
      g.arc(p.x, p.y - 6, r, a - 0.5, a + 0.5)
      g.stroke()
    }

    if (!p.local) {
      g.font = '6px monospace'
      g.textAlign = 'center'
      const label = p.name.slice(0, 14)
      g.fillStyle = 'rgba(0,0,0,0.55)'
      g.fillRect(Math.round(p.x) - label.length * 2 - 2, Math.round(p.y) - img.height - 4, label.length * 4 + 4, 8)
      g.fillStyle = '#f0e3c0'
      g.fillText(label, Math.round(p.x), Math.round(p.y) - img.height + 2)
    }
  }

  // Averse : des traits deterministes qui defilent, sans particules a stocker.
  drawRain(game, ox, oy, vw, vh) {
    const g = this.ctx
    const t = game.worldTime
    g.strokeStyle = 'rgba(170,205,240,0.55)'
    g.lineWidth = 1
    g.beginPath()
    const count = 130
    for (let i = 0; i < count; i++) {
      const seed = i * 7919
      const px = ((seed % 977) / 977) * vw
      const speed = 150 + (seed % 60)
      const py = ((((seed % 613) / 613) * vh) + t * speed) % (vh + 20) - 10
      const x = ox + px
      const y = oy + py
      g.moveTo(x, y)
      g.lineTo(x - 1.5, y + 6)
    }
    g.stroke()
    g.fillStyle = 'rgba(30,50,80,0.14)'
    g.fillRect(ox, oy, vw, vh)
  }

  // Les habitants utilisent les memes sprites que les joueurs, avec un
  // marqueur au-dessus de la tete selon leur role.
  drawNpc(g, n, game) {
    const set = buildPlayerSet(n.look)
    const { img, flip } = this.frameOf(set, n.dir, n.anim || 0, n.moving)
    g.drawImage(assets.shadow, Math.round(n.x - 8), Math.round(n.y - 1))
    this.blit(g, img, n.x - img.width / 2, n.y - img.height + 4, flip)

    const top = Math.round(n.y) - img.height
    const mark = n.kind === 'trader' ? '\u25C6' : n.kind === 'comp' ? '\u25B2' : ''
    if (mark) {
      g.font = '7px monospace'
      g.textAlign = 'center'
      g.fillStyle = n.kind === 'trader' ? '#f0a830' : '#5fd1e0'
      g.fillText(mark, Math.round(n.x), top - 2)
    }
    g.font = '6px monospace'
    g.textAlign = 'center'
    const label = n.name.slice(0, 12)
    g.fillStyle = 'rgba(0,0,0,0.55)'
    g.fillRect(Math.round(n.x) - label.length * 2 - 2, top + 3, label.length * 4 + 4, 8)
    g.fillStyle = n.kind === 'comp' ? '#bfe9f2' : '#f0e3c0'
    g.fillText(label, Math.round(n.x), top + 9)
  }

  drawNight(game, s, ox, oy, w, h) {
    const dark = Math.min(1, game.darkness() + (game.rain > 0.5 ? 0.22 : 0))
    const lg = this.lctx
    lg.setTransform(1, 0, 0, 1, 0, 0)
    lg.clearRect(0, 0, w, h)
    if (dark <= 0.01) return

    const alpha = dark * 0.82
    lg.fillStyle = `rgba(6,10,26,${alpha})`
    lg.fillRect(0, 0, w, h)

    lg.globalCompositeOperation = 'destination-out'
    const punch = (wx, wy, radius, strength) => {
      const x = (wx - ox) * s
      const y = (wy - oy) * s
      const r = radius * s
      if (x < -r || y < -r || x > w + r || y > h + r) return
      const grad = lg.createRadialGradient(x, y, 0, x, y, r)
      grad.addColorStop(0, `rgba(0,0,0,${strength})`)
      grad.addColorStop(0.55, `rgba(0,0,0,${strength * 0.6})`)
      grad.addColorStop(1, 'rgba(0,0,0,0)')
      lg.fillStyle = grad
      lg.beginPath()
      lg.arc(x, y, r, 0, Math.PI * 2)
      lg.fill()
    }

    const flick = 1 + Math.sin(game.worldTime * 9) * 0.04 + Math.sin(game.worldTime * 23) * 0.02
    for (const st of game.structures.values()) {
      if (st.type !== 'campfire' || st.fuel <= 0) continue
      punch(st.tx * TILE + 8, st.ty * TILE + 8, STRUCTS.campfire.light * flick, 0.98)
    }
    // lampadaires des villages
    for (const [lx, ly, r] of (this.lamps || [])) punch(lx, ly, r, 0.9)
    for (const p of game.players.values()) {
      punch(p.x, p.y - 6, 30, 0.5)
      if (p.light) punch(p.x, p.y - 6, p.light * flick, 0.95)
    }

    lg.globalCompositeOperation = 'source-over'
    const g = this.ctx
    g.setTransform(1, 0, 0, 1, 0, 0)
    g.drawImage(this.light, 0, 0)
    g.setTransform(s, 0, 0, s, -ox * s, -oy * s)
  }
}
