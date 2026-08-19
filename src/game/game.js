import { World, TILE, T, RESOURCES } from '../world/world.js'
import { ITEMS, RECIPES, INV_SIZE, addItem, removeItem, countItem, canCraft, hasRoom, itemName } from './items.js'
import { clamp, lerp, mulberry32, hash2 } from '../core/rng.js'
import { VILLAGE_RADIUS } from '../world/world.js'
import { npcIdentity, traderStock, ORDER_TARGETS, GATHER_YIELD, COMPANION_COST, COMPANION_MAX } from './npc.js'

export const DAY_LENGTH = 480      // secondes pour un cycle complet
export const DAWN = 0.25   // 06:00
export const DUSK = 0.83   // 20:00
const TWILIGHT = 0.05      // duree de l aube et du crepuscule
const SNAP_HZ = 12
const PIN_HZ = 20
const REACH = 34
const PICKUP_RANGE = 15

const DIRS = ['down', 'up', 'left', 'right']

const MOBS = {
  slime: { hp: 16, dmg: 5,  speed: 20, range: 16, sight: 120, drops: [['meat', 1]], night: false },
  husk:  { hp: 30, dmg: 7,  speed: 34, range: 18, sight: 190, drops: [['meat', 1], ['fiber', 1]], night: true },
  wolf:  { hp: 26, dmg: 9,  speed: 54, range: 16, sight: 230, drops: [['meat', 1], ['hide', 1]], night: false },
  boar:  { hp: 44, dmg: 11, speed: 30, range: 16, sight: 130, drops: [['meat', 3], ['hide', 2]], night: false, timid: true }
}

const STRUCTS = {
  wall:     { hp: 45, solid: true,  light: 0 },
  campfire: { hp: 20, solid: false, light: 95 },
  chest:    { hp: 25, solid: true,  light: 0, slots: 12 },
  bed:      { hp: 30, solid: false, light: 0 }
}

export const CHEST_SLOTS = 12

let uid = 0
const nextUid = p => p + '_' + (++uid)

export class Game {
  constructor(opts) {
    this.seed = opts.seed >>> 0
    this.world = new World(this.seed)
    this.isHost = !!opts.isHost
    this.net = opts.net || null
    this.myId = opts.myId
    this.online = !!opts.net

    this.time = DAY_LENGTH * 0.29
    this.worldTime = 0
    this.players = new Map()
    this.mobs = new Map()
    this.drops = new Map()
    this.structures = new Map()
    this.harvested = new Map()
    this.resHp = new Map()

    this.deltas = []
    this.floats = []
    this.particles = []
    this.messages = []
    this.chat = []
    this.dirty = true

    this.spawn = this.world.findSpawn()
    this.home = null            // lit servant de point de reapparition
    this.session = opts.session || null
    this.openChest = null       // cle du coffre ouvert
    this.rain = 0               // 0 = sec, 1 = averse
    this.rainTimer = 90 + Math.random() * 180
    this.hordeWarned = 0
    this.npcs = new Map()
    this.npcAcc = 0
    this.stockUsed = new Map()   // achats deja faits, cote client
    this.talking = null
    this.rng = mulberry32(this.seed ^ 0x5eed)
    this.snapAcc = 0
    this.pinAcc = 0
    this.mobAcc = 0
    this.statAcc = 0

    this.me = this.addPlayer({
      id: this.myId,
      name: opts.name,
      look: opts.look,
      x: this.spawn.x,
      y: this.spawn.y
    })
    this.me.local = true
    if (opts.starter !== false) {
      addItem(this.me.inv, 'wood', 5)
      addItem(this.me.inv, 'fiber', 3)
    }
  }

  /* ---------------------------------------------------------------- */
  /* Joueurs                                                           */
  /* ---------------------------------------------------------------- */

  addPlayer(d) {
    const p = {
      id: d.id,
      name: d.name || 'Survivant',
      look: d.look || { shirt: 0, skin: 0, hair: 0 },
      x: d.x, y: d.y, nx: d.x, ny: d.y,
      dir: 0, moving: false, anim: 0,
      hp: d.hp ?? 100, maxHp: 100,
      food: 100, water: 100, energy: 100,
      inv: new Array(INV_SIZE).fill(null),
      hot: 0, dead: false, respawn: 0,
      swing: 0, swingDir: 0, hurt: 0, local: false, light: 0
    }
    this.players.set(p.id, p)
    this.dirty = true
    return p
  }

  removePlayer(id) {
    this.players.delete(id)
    this.dirty = true
  }

  equipped() {
    return this.me.inv[this.me.hot]
  }

  log(text, kind = 'info') {
    this.messages.push({ text, kind, t: 4.2 })
    if (this.messages.length > 8) this.messages.shift()
  }

  float(x, y, text, color) {
    this.floats.push({ x, y, text, color, t: 0.9 })
  }

  puff(x, y, color, n = 6) {
    for (let i = 0; i < n; i++) {
      const a = Math.random() * Math.PI * 2
      const s = 12 + Math.random() * 34
      this.particles.push({
        x, y, vx: Math.cos(a) * s, vy: Math.sin(a) * s - 12,
        t: 0.35 + Math.random() * 0.3, color
      })
    }
  }

  /* ---------------------------------------------------------------- */
  /* Collisions                                                        */
  /* ---------------------------------------------------------------- */

  key(tx, ty) { return tx + ',' + ty }

  resourceAt(tx, ty) {
    const k = this.key(tx, ty)
    if (this.harvested.has(k)) return null
    if (this.structures.has(k)) return null
    return this.world.resource(tx, ty)
  }

  solidAt(x, y) {
    const tx = Math.floor(x / TILE)
    const ty = Math.floor(y / TILE)
    if (this.world.blockedTile(tx, ty)) return true
    const st = this.structures.get(this.key(tx, ty))
    if (st && STRUCTS[st.type].solid) return true
    const r = this.resourceAt(tx, ty)
    if (r && RESOURCES[r].solid) return true
    return false
  }

  canWalk(x, y) {
    const r = 4
    return !this.solidAt(x - r, y - 2) && !this.solidAt(x + r, y - 2) &&
           !this.solidAt(x - r, y + 4) && !this.solidAt(x + r, y + 4)
  }

  moveEntity(e, dx, dy) {
    if (dx && this.canWalk(e.x + dx, e.y)) e.x += dx
    if (dy && this.canWalk(e.x, e.y + dy)) e.y += dy
  }

  /* ---------------------------------------------------------------- */
  /* Boucle                                                            */
  /* ---------------------------------------------------------------- */

  update(dt, aim) {
    this.time = (this.time + dt) % DAY_LENGTH
    this.worldTime += dt

    if (this.session) this.session.setDays(this.day())
    this.updateLocalPlayer(dt)
    this.updateSurvival(dt)

    for (const p of this.players.values()) {
      if (p.local) continue
      p.x = lerp(p.x, p.nx, Math.min(1, dt * 13))
      p.y = lerp(p.y, p.ny, Math.min(1, dt * 13))
      p.anim += p.moving ? dt * 7 : 0
      if (p.swing > 0) p.swing -= dt
      if (p.hurt > 0) p.hurt -= dt
    }

    if (this.isHost) this.hostUpdate(dt)
    else {
      for (const m of this.mobs.values()) {
        m.x = lerp(m.x, m.nx, Math.min(1, dt * 13))
        m.y = lerp(m.y, m.ny, Math.min(1, dt * 13))
        m.anim = (m.anim || 0) + dt * 6
        if (m.hurt > 0) m.hurt -= dt
      }
      for (const n of this.npcs.values()) {
        n.x = lerp(n.x, n.nx, Math.min(1, dt * 12))
        n.y = lerp(n.y, n.ny, Math.min(1, dt * 12))
        if (n.moving) n.anim = (n.anim || 0) + dt * 5
      }
    }

    for (let i = this.floats.length - 1; i >= 0; i--) {
      const f = this.floats[i]
      f.t -= dt
      f.y -= dt * 22
      if (f.t <= 0) this.floats.splice(i, 1)
    }
    for (let i = this.particles.length - 1; i >= 0; i--) {
      const q = this.particles[i]
      q.t -= dt
      q.x += q.vx * dt
      q.y += q.vy * dt
      q.vy += 120 * dt
      if (q.t <= 0) this.particles.splice(i, 1)
    }
    for (let i = this.messages.length - 1; i >= 0; i--) {
      this.messages[i].t -= dt
      if (this.messages[i].t <= 0) this.messages.splice(i, 1)
    }

    this.autoPickup()
    if (this.net) this.netTick(dt)
  }

  updateLocalPlayer(dt) {
    const p = this.me
    if (p.swing > 0) p.swing -= dt
    if (p.hurt > 0) p.hurt -= dt

    if (p.dead) {
      p.respawn -= dt
      if (p.respawn <= 0) {
        p.dead = false
        p.hp = 60
        p.food = Math.max(p.food, 45)
        p.water = Math.max(p.water, 45)
        const bed = this.home && this.structures.get(this.key(this.home.tx, this.home.ty))
        if (bed && bed.type === 'bed') {
          p.x = bed.tx * TILE + 8
          p.y = bed.ty * TILE + 14
          this.log('Vous vous reveillez dans votre lit.', 'good')
        } else {
          p.x = this.spawn.x
          p.y = this.spawn.y
          this.log('Vous vous reveillez au camp de depart.', 'good')
        }
      }
      return
    }

    const ax = this.intent ? this.intent.x : 0
    const ay = this.intent ? this.intent.y : 0
    const sprint = this.intent && this.intent.sprint && p.energy > 1
    let speed = 62
    if (sprint) speed = 92
    const tx = Math.floor(p.x / TILE)
    const ty = Math.floor(p.y / TILE)
    if (this.world.tile(tx, ty) === T.WATER) speed *= 0.55

    if (ax || ay) {
      this.moveEntity(p, ax * speed * dt, ay * speed * dt)
      p.moving = true
      p.anim += dt * (sprint ? 11 : 7)
      if (Math.abs(ax) > Math.abs(ay)) p.dir = ax > 0 ? 3 : 2
      else p.dir = ay > 0 ? 0 : 1
      if (sprint) p.energy = Math.max(0, p.energy - dt * 9)
    } else {
      p.moving = false
      p.energy = Math.min(100, p.energy + dt * 6)
    }

    const eq = this.equipped()
    p.light = eq && ITEMS[eq.id] && ITEMS[eq.id].light ? ITEMS[eq.id].light : 0
  }

  updateSurvival(dt) {
    const p = this.me
    if (p.dead) return
    this.statAcc += dt
    if (this.statAcc < 0.5) return
    const d = this.statAcc
    this.statAcc = 0

    // une jauge pleine doit tenir plus d une journee de jeu (8 min)
    p.food = Math.max(0, p.food - d * 0.085)
    p.water = Math.max(0, p.water - d * 0.155)

    // sous la pluie, on se desaltere lentement
    if (this.rain > 0.5 && !this.underCover(p.x, p.y)) {
      p.water = Math.min(100, p.water + d * 0.9)
    }

    let regen = 0
    if (p.food > 45 && p.water > 45) regen += 0.9
    if (p.food <= 0) regen -= 1.1
    if (p.water <= 0) regen -= 1.7

    const night = this.darkness()
    if (night > 0.55 && !this.nearFire(p.x, p.y, 90)) regen -= 0.5
    if (this.nearFire(p.x, p.y, 80)) {
      regen += 0.6
      p.energy = Math.min(100, p.energy + d * 3)
    }

    p.hp = clamp(p.hp + regen * d, 0, p.maxHp)
    if (p.hp <= 0 && !p.dead) this.killLocal()
  }

  killLocal() {
    const p = this.me
    p.dead = true
    p.respawn = 6
    p.hp = 0
    this.log('Vous etes mort. Reapparition dans 6 s.', 'bad')
    if (this.session) this.session.count('morts')
    this.puff(p.x, p.y - 6, '#d0453f', 14)
  }

  // A l abri : sous un arbre ou entoure de murs.
  underCover(x, y) {
    const tx = Math.floor(x / TILE)
    const ty = Math.floor(y / TILE)
    if (this.resourceAt(tx, ty)) return true
    let walls = 0
    for (let dy = -1; dy <= 1; dy++) {
      for (let dx = -1; dx <= 1; dx++) {
        const st = this.structures.get(this.key(tx + dx, ty + dy))
        if (st && st.type === 'wall') walls++
      }
    }
    return walls >= 4
  }

  nearFire(x, y, r) {
    for (const s of this.structures.values()) {
      if (s.type !== 'campfire' || s.fuel <= 0) continue
      const dx = s.tx * TILE + 8 - x
      const dy = s.ty * TILE + 8 - y
      if (dx * dx + dy * dy < r * r) return s
    }
    return null
  }

  // 0 = plein jour, 1 = nuit noire, avec une transition a l aube et au crepuscule.
  darkness() {
    const f = this.time / DAY_LENGTH
    if (f < DAWN - TWILIGHT) return 1
    if (f < DAWN) return (DAWN - f) / TWILIGHT
    if (f < DUSK) return 0
    if (f < DUSK + TWILIGHT) return (f - DUSK) / TWILIGHT
    return 1
  }

  day() {
    return 1 + Math.floor(this.worldTime / DAY_LENGTH)
  }

  // Toutes les cinq nuits, les desseches arrivent en nombre.
  isHordeNight() {
    return this.day() % 5 === 0 && this.darkness() > 0.5
  }

  // Reduction de degats apportee par la meilleure piece d armure portee.
  armorFactor() {
    let best = 0
    for (const s of this.me.inv) {
      if (!s) continue
      const def = ITEMS[s.id]
      if (def && def.armor) best = Math.max(best, def.armor)
    }
    return 1 - best
  }

  clockLabel() {
    const h = Math.floor((this.time / DAY_LENGTH) * 24)
    const m = Math.floor(((this.time / DAY_LENGTH) * 24 - h) * 60 / 10) * 10
    return String(h).padStart(2, '0') + ':' + String(m).padStart(2, '0')
  }

  /* ---------------------------------------------------------------- */
  /* Actions du joueur                                                 */
  /* ---------------------------------------------------------------- */

  use(aimX, aimY) {
    const p = this.me
    if (p.dead || p.swing > 0.12) return
    const dx = aimX - p.x
    const dy = aimY - p.y - 4
    const dist = Math.hypot(dx, dy) || 1
    const ux = dx / dist
    const uy = dy / dist
    p.swingDir = Math.atan2(uy, ux)
    if (Math.abs(ux) > Math.abs(uy)) p.dir = ux > 0 ? 3 : 2
    else p.dir = uy > 0 ? 0 : 1

    const eq = this.equipped()
    const def = eq ? ITEMS[eq.id] : null

    if (def && def.place) {
      this.tryPlace(aimX, aimY, eq.id, def.place)
      return
    }

    p.swing = 0.3
    const reach = Math.min(dist, REACH)
    const hx = p.x + ux * Math.max(14, reach)
    const hy = p.y - 4 + uy * Math.max(14, reach)

    // 1) une creature ?
    let best = null
    let bestD = 26 * 26
    for (const m of this.mobs.values()) {
      const d2 = (m.x - hx) ** 2 + (m.y - 4 - hy) ** 2
      if (d2 < bestD) { bestD = d2; best = m }
    }
    if (best) {
      const dmg = (def && def.dmg) ? def.dmg : 2
      this.request('hitmob', { id: best.id, dmg })
      this.puff(best.x, best.y - 4, '#e8503a', 5)
      return
    }

    // 2) une ressource ou une construction ?
    const tx = Math.floor(hx / TILE)
    const ty = Math.floor(hy / TILE)
    const st = this.structures.get(this.key(tx, ty))
    if (st) {
      this.request('hitstruct', { tx, ty, dmg: (def && def.dmg) ? def.dmg : 3 })
      this.puff(tx * TILE + 8, ty * TILE + 8, '#a5723d', 4)
      return
    }
    const res = this.resourceAt(tx, ty)
    if (res && RESOURCES[res].fixed) {
      this.log('Ce batiment resiste a vos coups.', 'warn')
      return
    }
    if (res) {
      const rd = RESOURCES[res]
      const tool = def && def.tool
      const good = !rd.tool || rd.tool === tool
      const dmg = good ? (def && def.dmg ? 2 : 1) + 1 : 0.34
      this.request('hitres', { tx, ty, dmg })
      this.puff(tx * TILE + 8, ty * TILE + 10, res === 'rock' ? '#b9c0ce' : '#4f9e4a', 4)
      if (!good && rd.tool) {
        this.hintTool = rd.tool
        this.log('Il faut ' + (rd.tool === 'axe' ? 'une hache' : 'une pioche') + ' pour aller plus vite.', 'warn')
      }
    }
  }

  tryPlace(aimX, aimY, itemId, type) {
    const tx = Math.floor(aimX / TILE)
    const ty = Math.floor(aimY / TILE)
    const p = this.me
    const d = Math.hypot(tx * TILE + 8 - p.x, ty * TILE + 8 - p.y)
    if (d > 64) { this.log('Trop loin pour construire ici.', 'warn'); return }
    if (this.structures.has(this.key(tx, ty))) { this.log('Cet emplacement est occupe.', 'warn'); return }
    if (this.resourceAt(tx, ty)) { this.log('Degagez la case avant de construire.', 'warn'); return }
    if (this.world.isWater(tx, ty)) { this.log('Impossible de construire sur l eau.', 'warn'); return }
    if (!removeItem(this.me.inv, itemId, 1)) return
    this.dirty = true
    if (this.session) this.session.count('constructions')
    if (type === 'bed') this.home = { tx, ty }
    this.request('place', { tx, ty, type })
    p.swing = 0.25
  }

  // Agit sur la construction la plus proche, quel que soit son type :
  // un coffre colle a un lit ne doit pas voler l interaction.
  interact() {
    const p = this.me
    if (p.dead) return

    // un habitant a portee prime sur le decor
    let npc = null
    let npcD = 30 * 30
    for (const n of this.npcs.values()) {
      const d2 = (n.x - p.x) ** 2 + (n.y - p.y) ** 2
      if (d2 < npcD) { npcD = d2; npc = n }
    }
    if (npc) {
      this.talking = npc
      return npc.kind === 'trader' ? 'trade' : npc.kind === 'comp' ? 'orders' : 'talk'
    }

    let best = null
    let bestD = 34 * 34
    for (const st of this.structures.values()) {
      if (st.type === 'wall') continue
      const dx = st.tx * TILE + 8 - p.x
      const dy = st.ty * TILE + 8 - p.y
      const d2 = dx * dx + dy * dy
      if (d2 < bestD) { bestD = d2; best = st }
    }

    if (best && best.type === 'chest') {
      this.openChest = this.key(best.tx, best.ty)
      return 'chest'
    }

    if (best && best.type === 'bed') {
      this.home = { tx: best.tx, ty: best.ty }
      if (this.darkness() > 0.4) {
        this.request('sleep', {})
        this.log('Vous vous allongez\u2026', 'good')
      } else {
        this.log('Point de reapparition defini.', 'good')
      }
      return
    }

    if (best && best.type === 'campfire') {
      if (countItem(p.inv, 'wood') > 0) {
        removeItem(p.inv, 'wood', 1)
        this.request('fuel', { tx: best.tx, ty: best.ty, amount: 55 })
        this.log('Vous alimentez le feu.', 'good')
        this.dirty = true
        return
      }
      this.log('Il vous faut du bois pour alimenter le feu.', 'warn')
      return
    }

    const tx = Math.floor(p.x / TILE)
    const ty = Math.floor(p.y / TILE)
    for (let dy = -1; dy <= 1; dy++) {
      for (let dx = -1; dx <= 1; dx++) {
        const r = this.resourceAt(tx + dx, ty + dy)
        if (r && RESOURCES[r] && RESOURCES[r].drink) {
          if (p.water >= 99) { this.log('Vous n avez pas soif.', 'info'); return }
          p.water = 100
          this.float(p.x, p.y - 18, '+eau', '#5fd1e0')
          this.log('Vous puisez au puits du village.', 'good')
          return
        }
        if (this.world.isWater(tx + dx, ty + dy)) {
          if (p.water >= 99) { this.log('Vous n avez pas soif.', 'info'); return }
          p.water = Math.min(100, p.water + 34)
          this.float(p.x, p.y - 18, '+eau', '#5fd1e0')
          this.log('Vous buvez a la source.', 'good')
          return
        }
      }
    }
    this.log('Rien a faire ici.', 'info')
  }

  nearStruct(x, y, r, type) {
    for (const s of this.structures.values()) {
      if (type && s.type !== type) continue
      const dx = s.tx * TILE + 8 - x
      const dy = s.ty * TILE + 8 - y
      if (dx * dx + dy * dy < r * r) return s
    }
    return null
  }

  consumeSlot(i) {
    const s = this.me.inv[i]
    if (!s) return
    const def = ITEMS[s.id]
    if (!def || !def.eat) return
    const p = this.me
    if (def.eat.food) p.food = Math.min(100, p.food + def.eat.food)
    if (def.eat.water) p.water = Math.min(100, p.water + def.eat.water)
    if (def.eat.hp) p.hp = clamp(p.hp + def.eat.hp, 0, p.maxHp)
    removeItem(p.inv, s.id, 1)
    this.float(p.x, p.y - 18, def.eat.hp && def.eat.hp < 0 ? 'beurk' : 'miam', '#7bc25a')
    this.dirty = true
    if (p.hp <= 0) this.killLocal()
  }

  craft(recipeId) {
    const r = RECIPES.find(x => x.id === recipeId)
    if (!r) return
    const p = this.me
    if (!canCraft(p.inv, r)) { this.log('Ressources insuffisantes.', 'warn'); return }
    if (r.fire && !this.nearFire(p.x, p.y, 40)) { this.log('Approchez-vous d un feu de camp allume.', 'warn'); return }
    if (!hasRoom(p.inv, r.out[0], r.out[1])) { this.log('Inventaire plein.', 'warn'); return }
    for (const [id, n] of Object.entries(r.need)) removeItem(p.inv, id, n)
    addItem(p.inv, r.out[0], r.out[1])
    if (this.session) this.session.count('fabrications', r.out[1])
    this.log('Fabrique : ' + itemName(r.out[0]) + ' x' + r.out[1], 'good')
    this.dirty = true
  }

  dropSlot(i) {
    const s = this.me.inv[i]
    if (!s) return
    const p = this.me
    this.request('spawndrop', { item: s.id, n: s.n, x: p.x + (Math.random() * 16 - 8), y: p.y + 8 })
    this.me.inv[i] = null
    this.dirty = true
  }

  autoPickup() {
    const p = this.me
    if (p.dead) return
    for (const d of this.drops.values()) {
      if (d.claim) continue
      if (this.worldTime - d.born < 0.55) continue
      const dx = d.x - p.x
      const dy = d.y - p.y
      if (dx * dx + dy * dy > PICKUP_RANGE * PICKUP_RANGE) continue
      if (!hasRoom(p.inv, d.item, d.n)) continue
      d.claim = true
      this.request('pickup', { id: d.id })
    }
  }

  grant(item, n) {
    const got = addItem(this.me.inv, item, n)
    if (got > 0) {
      this.float(this.me.x, this.me.y - 20, '+' + got + ' ' + itemName(item), '#f0a830')
      this.dirty = true
    }
  }

  /* ---------------------------------------------------------------- */
  /* Requetes : locales si hote, sinon envoyees a l hote               */
  /* ---------------------------------------------------------------- */

  request(type, data) {
    if (this.isHost) this.applyRequest(this.myId, type, data)
    else if (this.net) this.net.send('act', { type, ...data })
  }

  applyRequest(from, type, d) {
    if (!this.isHost) return
    switch (type) {
      case 'hitres': return this.hostHitRes(from, d)
      case 'hitmob': return this.hostHitMob(from, d)
      case 'hitstruct': return this.hostHitStruct(from, d)
      case 'place': return this.hostPlace(from, d)
      case 'fuel': return this.hostFuel(d)
      case 'pickup': return this.hostPickup(from, d)
      case 'spawndrop': return this.hostSpawnDrop(d.item, d.n, d.x, d.y)
      case 'sleep': return this.hostSleep(from)
      case 'chestput': return this.hostChestPut(from, d)
      case 'chesttake': return this.hostChestTake(from, d)
      case 'recruit': return this.hostRecruit(from, d)
      case 'order': return this.hostOrder(from, d)
    }
  }

  hostHitRes(from, d, silent) {
    const k = this.key(d.tx, d.ty)
    const res = this.resourceAt(d.tx, d.ty)
    if (!res) return
    const def = RESOURCES[res]
    if (def.fixed) return
    const hp = (this.resHp.get(k) ?? def.hp) - (d.dmg || 1)
    if (hp > 0) { this.resHp.set(k, hp); return }
    this.resHp.delete(k)
    if (from === this.myId && this.session) this.session.count('recoltes')
    const until = this.worldTime + def.respawn
    this.harvested.set(k, until)
    this.pushDelta(['h', k, until])
    const loot = []
    for (const [item, n] of def.yield) {
      const count = n + (this.rng() < 0.3 ? 1 : 0)
      // un compagnon emporte sa recolte : rien ne traine au pied de l arbre
      if (silent) loot.push([item, count])
      else this.hostSpawnDrop(item, count, d.tx * TILE + 8 + (this.rng() * 10 - 5), d.ty * TILE + 10)
    }
    return loot
  }

  hostHitMob(from, d) {
    const m = this.mobs.get(d.id)
    if (!m) return
    m.hp -= d.dmg || 1
    m.hurt = 0.2
    m.target = from
    m.aggro = MOBS[m.type].timid ? 11 : 6
    const ang = Math.atan2(m.y - (this.players.get(from)?.y ?? m.y), m.x - (this.players.get(from)?.x ?? m.x))
    m.x += Math.cos(ang) * 5
    m.y += Math.sin(ang) * 5
    this.pushDelta(['mh', m.id, Math.max(0, m.hp)])
    if (m.hp <= 0) {
      for (const [item, n] of MOBS[m.type].drops) this.hostSpawnDrop(item, n, m.x, m.y)
      this.mobs.delete(m.id)
      this.pushDelta(['md', m.id])
      if (from === this.myId && this.session) this.session.count('creatures')
    }
  }

  hostHitStruct(from, d) {
    const k = this.key(d.tx, d.ty)
    const s = this.structures.get(k)
    if (!s) return
    s.hp -= d.dmg || 1
    if (s.hp > 0) return
    this.structures.delete(k)
    this.pushDelta(['x', k])
    this.hostSpawnDrop(s.type, 1, d.tx * TILE + 8, d.ty * TILE + 8)
    if (s.items) {
      for (const it of s.items) {
        if (it) this.hostSpawnDrop(it.id, it.n, d.tx * TILE + 8 + (this.rng() * 12 - 6), d.ty * TILE + 10)
      }
    }
  }

  hostPlace(from, d) {
    const k = this.key(d.tx, d.ty)
    if (this.structures.has(k)) return
    const base = STRUCTS[d.type]
    if (!base) return
    const s = { tx: d.tx, ty: d.ty, type: d.type, hp: base.hp, fuel: d.type === 'campfire' ? 120 : 0 }
    if (base.slots) s.items = new Array(base.slots).fill(null)
    this.structures.set(k, s)
    this.pushDelta(['s', k, s.tx, s.ty, s.type, s.hp, s.fuel])
    if (base.slots) this.pushDelta(['c', k, s.items])
  }

  hostFuel(d) {
    const s = this.structures.get(this.key(d.tx, d.ty))
    if (!s) return
    s.fuel = Math.min(400, s.fuel + (d.amount || 50))
    this.pushDelta(['f', this.key(d.tx, d.ty), Math.round(s.fuel)])
  }

  hostSpawnDrop(item, n, x, y) {
    const id = nextUid('d')
    this.drops.set(id, { id, item, n, x, y, born: this.worldTime })
    this.pushDelta(['dr', id, item, n, Math.round(x), Math.round(y)])
    return id
  }

  hostPickup(from, d) {
    const drop = this.drops.get(d.id)
    if (!drop) return
    this.drops.delete(d.id)
    this.pushDelta(['dx', d.id])
    if (from === this.myId) this.grant(drop.item, drop.n)
    else if (this.net) this.net.send('grant', { item: drop.item, n: drop.n }, from)
  }

  // Dormir : ne saute la nuit que si tout le monde est au lit.
  hostSleep(from) {
    if (this.darkness() <= 0.4) return
    let ready = 0
    for (const p of this.players.values()) {
      if (p.dead || this.nearStruct(p.x, p.y, 34, 'bed')) ready++
    }
    if (ready < this.players.size) {
      const manque = this.players.size - ready
      if (this.net) this.net.send('note', { text: manque + ' survivant(s) doivent aussi se coucher.' })
      this.log(manque + ' survivant(s) doivent aussi se coucher.', 'warn')
      return
    }
    this.time = DAY_LENGTH * (DAWN + 0.005)
    this.worldTime += 60
    this.log('La nuit passe. Un nouveau jour se leve.', 'good')
    if (this.net) this.net.send('note', { text: 'La nuit passe. Un nouveau jour se leve.' })
    // les creatures nocturnes se dispersent
    for (const m of [...this.mobs.values()]) {
      if (MOBS[m.type].night) { this.mobs.delete(m.id); this.pushDelta(['md', m.id]) }
    }
  }

  hostChestPut(from, d) {
    const st = this.structures.get(d.key)
    if (!st || !st.items) return
    let slot = st.items.findIndex(x => x && x.id === d.item && x.n < (ITEMS[d.item]?.stack || 99))
    if (slot < 0) slot = st.items.findIndex(x => !x)
    if (slot < 0) return
    const max = (ITEMS[d.item] && ITEMS[d.item].stack) || 99
    let left = d.n
    while (left > 0) {
      let i = st.items.findIndex(x => x && x.id === d.item && x.n < max)
      if (i < 0) i = st.items.findIndex(x => !x)
      if (i < 0) break
      if (!st.items[i]) st.items[i] = { id: d.item, n: 0 }
      const put = Math.min(max - st.items[i].n, left)
      st.items[i].n += put
      left -= put
    }
    if (left > 0) this.hostSpawnDrop(d.item, left, st.tx * TILE + 8, st.ty * TILE + 14)
    this.pushDelta(['c', d.key, st.items])
  }

  hostChestTake(from, d) {
    const st = this.structures.get(d.key)
    if (!st || !st.items) return
    const it = st.items[d.slot]
    if (!it) return
    st.items[d.slot] = null
    this.pushDelta(['c', d.key, st.items])
    if (from === this.myId) this.grant(it.id, it.n)
    else if (this.net) this.net.send('grant', { item: it.id, n: it.n }, from)
  }

  pushDelta(d) {
    this.deltas.push(d)
    this.applyDelta(d)
  }

  applyDelta(d) {
    switch (d[0]) {
      case 'h': this.harvested.set(d[1], d[2]); break
      case 'u': this.harvested.delete(d[1]); break
      case 's': this.structures.set(d[1], { tx: d[2], ty: d[3], type: d[4], hp: d[5], fuel: d[6] }); break
      case 'x': this.structures.delete(d[1]); break
      case 'f': { const s = this.structures.get(d[1]); if (s) s.fuel = d[2]; break }
      case 'dr': if (!this.drops.has(d[1])) this.drops.set(d[1], { id: d[1], item: d[2], n: d[3], x: d[4], y: d[5], born: this.worldTime }); break
      case 'dx': this.drops.delete(d[1]); break
      case 'md': { const m = this.mobs.get(d[1]); if (m) this.puff(m.x, m.y, '#5fbf6a', 8); this.mobs.delete(d[1]); break }
      case 'mh': { const m = this.mobs.get(d[1]); if (m) { m.hp = d[2]; m.hurt = 0.2 } break }
      case 'c': { const st = this.structures.get(d[1]); if (st) st.items = d[2]; break }
      case 'w': this.rain = d[1]; break
      case 'np': {
        if (this.npcs.has(d[1])) break
        const idn = npcIdentity(this.seed, d[3], d[4])
        this.npcs.set(d[1], {
          id: d[1], kind: d[2], vid: d[3], idx: d[4],
          name: idn.name, job: idn.job, line: idn.line, look: idn.look,
          x: d[5], y: d[6], nx: d[5], ny: d[6], dir: 0, anim: 0, moving: false
        })
        break
      }
      case 'nq': this.npcs.delete(d[1]); break
      case 'nc': {
        // compagnon recrute par un joueur
        const idn = npcIdentity(this.seed, d[3], d[4])
        this.npcs.set(d[1], {
          id: d[1], kind: 'comp', vid: d[3], idx: d[4], owner: d[2],
          name: idn.name, job: idn.job, line: idn.line, look: idn.look,
          mode: 'follow', x: d[5], y: d[6], nx: d[5], ny: d[6],
          hx: d[5], hy: d[6], dir: 0, anim: 0, moving: false, hp: 60,
          carry: null, carryN: 0, cd: 0, block: 0, detour: 0, job2: null
        })
        break
      }
      case 'nm': { const n = this.npcs.get(d[1]); if (n) n.mode = d[2]; break }
    }
  }

  /* ---------------------------------------------------------------- */
  /* Logique de l hote                                                 */
  /* ---------------------------------------------------------------- */

  hostUpdate(dt) {
    for (const [k, until] of this.harvested) {
      if (this.worldTime >= until) {
        this.harvested.delete(k)
        this.pushDelta(['u', k])
      }
    }
    for (const [k, s] of this.structures) {
      if (s.type === 'campfire' && s.fuel > 0) {
        s.fuel -= dt * (this.rain > 0.5 ? 2.4 : 1)
        if (s.fuel <= 0) { s.fuel = 0; this.pushDelta(['f', k, 0]) }
      }
    }
    for (const d of this.drops.values()) {
      if (this.worldTime - d.born > 300) {
        this.drops.delete(d.id)
        this.pushDelta(['dx', d.id])
      }
    }

    const d5 = this.day()
    if (d5 % 5 === 0 && this.darkness() > 0.15 && this.hordeWarned !== d5) {
      this.hordeWarned = d5
      const msg = 'Nuit de horde : ils viendront en nombre. Barricadez-vous.'
      this.log(msg, 'bad')
      if (this.net) this.net.send('note', { text: msg })
    }

    this.rainTimer -= dt
    if (this.rainTimer <= 0) {
      const wet = this.rain > 0.5
      this.rain = wet ? 0 : 1
      this.rainTimer = wet ? 150 + this.rng() * 260 : 60 + this.rng() * 110
      this.pushDelta(['w', this.rain])
      this.log(this.rain ? 'La pluie se met a tomber.' : 'La pluie s arrete.', 'info')
    }

    this.npcAcc += dt
    if (this.npcAcc > 2) { this.npcAcc = 0; this.spawnVillagers() }
    this.updateNpcs(dt)

    this.mobAcc += dt
    if (this.mobAcc > 1.6) {
      this.mobAcc = 0
      this.spawnWave()
    }
    this.updateMobs(dt)
  }

  spawnWave() {
    const dark = this.darkness()
    const horde = this.isHordeNight()
    const cap = (3 + this.players.size * 3) * (horde ? 2 : 1)
    if (this.mobs.size >= cap) return
    const wantNight = dark > 0.5
    for (const p of this.players.values()) {
      if (p.dead) continue
      if (this.rng() > (horde ? 0.9 : wantNight ? 0.5 : 0.16)) continue
      const r = this.rng()
      const type = horde
        ? (r < 0.82 ? 'husk' : 'wolf')
        : wantNight
          ? (r < 0.62 ? 'husk' : r < 0.84 ? 'wolf' : 'slime')
          : (r < 0.44 ? 'slime' : r < 0.80 ? 'boar' : 'wolf')
      for (let a = 0; a < 8; a++) {
        const ang = this.rng() * Math.PI * 2
        const r = 230 + this.rng() * 150
        const x = p.x + Math.cos(ang) * r
        const y = p.y + Math.sin(ang) * r
        if (!this.canWalk(x, y)) continue
        const tx = Math.floor(x / TILE)
        const ty = Math.floor(y / TILE)
        if (this.world.isWater(tx, ty)) continue
        if (this.nearFire(x, y, 130)) continue
        const id = nextUid('m')
        this.mobs.set(id, {
          id, type, x, y, nx: x, ny: y,
          hp: MOBS[type].hp, dir: 0, anim: 0, hurt: 0,
          cd: 0, aggro: 0, wx: x, wy: y, wt: 0
        })
        break
      }
    }
  }

  updateMobs(dt) {
    const dark = this.darkness()
    for (const m of this.mobs.values()) {
      const def = MOBS[m.type]
      if (m.hurt > 0) m.hurt -= dt
      if (m.cd > 0) m.cd -= dt
      if (m.aggro > 0) m.aggro -= dt

      if (def.night && dark < 0.25) {
        m.hp -= dt * 8
        if (m.hp <= 0) { this.mobs.delete(m.id); this.pushDelta(['md', m.id]); continue }
      }

      let target = null
      let bestD = def.sight * def.sight
      const passive = def.timid && m.aggro <= 0
      if (!passive) {
        for (const p of this.players.values()) {
          if (p.dead) continue
          const d2 = (p.x - m.x) ** 2 + (p.y - m.y) ** 2
          if (d2 < bestD) { bestD = d2; target = p }
        }
      }

      if (target) {
        const d = Math.sqrt(bestD) || 1
        if (d > def.range) {
          this.stepToward(m, target.x, target.y, def.speed, dt)
        } else if (m.cd <= 0) {
          m.cd = 1.15
          this.hostHurtPlayer(target.id, def.dmg)
        }
      } else {
        m.wt -= dt
        if (m.wt <= 0) {
          m.wt = 1.5 + this.rng() * 2.5
          const a = this.rng() * Math.PI * 2
          m.wx = Math.cos(a)
          m.wy = Math.sin(a)
          if (this.rng() < 0.4) { m.wx = 0; m.wy = 0 }
        }
        if (m.wx || m.wy) {
          this.moveEntity(m, m.wx * def.speed * 0.4 * dt, m.wy * def.speed * 0.4 * dt)
          m.anim += dt * 4
        }
      }
      m.nx = m.x
      m.ny = m.y
    }
  }

  /* ---------------- habitants ---------------- */

  // Un village se peuple quand un joueur s en approche, et se vide quand il
  // s eloigne : jamais plus d une poignee d entites actives.
  spawnVillagers() {
    const seen = new Set()
    for (const p of this.players.values()) {
      const v = this.world.nearestVillage(Math.floor(p.x / TILE), Math.floor(p.y / TILE))
      if (!v || v.dist > VILLAGE_RADIUS + 22) continue
      seen.add(v.id)
      const count = 4 + Math.floor(hash2(v.tx, v.ty, this.seed ^ 0x9a11) * 4)
      for (let i = 0; i < count; i++) {
        const id = 'v_' + v.id + '_' + i
        if (this.npcs.has(id)) continue
        const trader = i < 2
        const idn = npcIdentity(this.seed, v.id, i)
        const a = hash2(i, 5, this.seed) * Math.PI * 2
        const r = trader ? 3 : 3 + hash2(i, 9, this.seed) * (VILLAGE_RADIUS - 4)
        const x = (v.tx + Math.cos(a) * r) * TILE + 8
        const y = (v.ty + Math.sin(a) * r) * TILE + 8
        const npc = {
          id, kind: trader ? 'trader' : 'villager', vid: v.id, idx: i,
          name: idn.name, job: idn.job, line: idn.line, look: idn.look,
          x, y, nx: x, ny: y, hx: x, hy: y, dir: 0, anim: 0, moving: false,
          wt: 0, wx: 0, wy: 0
        }
        this.npcs.set(id, npc)
        this.pushDelta(['np', id, npc.kind, v.id, i, Math.round(x), Math.round(y)])
      }
    }
    for (const [id, n] of this.npcs) {
      if (n.kind === 'comp') continue
      if (seen.has(n.vid)) continue
      this.npcs.delete(id)
      this.pushDelta(['nq', id])
    }
  }

  updateNpcs(dt) {
    for (const n of this.npcs.values()) {
      if (n.kind === 'comp') { this.updateCompanion(n, dt); continue }
      // les commercants restent a leur etal, les autres flanent
      if (n.kind === 'trader') { n.moving = false; continue }
      n.wt -= dt
      if (n.wt <= 0) {
        n.wt = 2 + this.rng() * 4
        if (this.rng() < 0.45) { n.wx = 0; n.wy = 0 }
        else {
          const a = this.rng() * Math.PI * 2
          n.wx = Math.cos(a)
          n.wy = Math.sin(a)
        }
      }
      if (n.wx || n.wy) {
        const back = Math.hypot(n.x - n.hx, n.y - n.hy) > VILLAGE_RADIUS * TILE
        const dx = back ? (n.hx - n.x) : n.wx
        const dy = back ? (n.hy - n.y) : n.wy
        const d = Math.hypot(dx, dy) || 1
        this.moveEntity(n, (dx / d) * 22 * dt, (dy / d) * 22 * dt)
        n.moving = true
        n.anim += dt * 5
        n.dir = Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 3 : 2) : (dy > 0 ? 0 : 1)
      } else n.moving = false
      n.nx = n.x
      n.ny = n.y
    }
  }

  /* ---------------- compagnons ---------------- */

  // Cherche la ressource recoltable la plus proche correspondant a un ordre.
  findResourceFor(n, kinds, radius) {
    const ctx = Math.floor(n.x / TILE)
    const cty = Math.floor(n.y / TILE)
    const R = Math.ceil(radius / TILE)
    let best = null
    let bestD = Infinity
    for (let dy = -R; dy <= R; dy++) {
      for (let dx = -R; dx <= R; dx++) {
        const tx = ctx + dx
        const ty = cty + dy
        const r = this.resourceAt(tx, ty)
        if (!r || !kinds.includes(r)) continue
        const d = dx * dx + dy * dy
        if (d < bestD) { bestD = d; best = { tx, ty, type: r } }
      }
    }
    return best
  }

  nearestHostile(x, y, radius) {
    let best = null
    let bestD = radius * radius
    for (const m of this.mobs.values()) {
      const d = (m.x - x) ** 2 + (m.y - y) ** 2
      if (d < bestD) { bestD = d; best = m }
    }
    return best
  }

  // Va vers un point en longeant les obstacles.
  //
  // Le blocage se mesure a la progression vers la cible, pas au deplacement
  // brut : une entite qui glisse le long d une palissade avance sans jamais
  // se rapprocher, et resterait coincee indefiniment.
  stepToward(e, tx, ty, speed, dt) {
    const dx = tx - e.x
    const dy = ty - e.y
    const d = Math.hypot(dx, dy)
    if (d < 2) { e.moving = false; return d }

    let vx = dx / d
    let vy = dy / d
    if (e.detour > 0) {
      e.detour -= dt
      vx = e.dvx
      vy = e.dvy
    }

    this.moveEntity(e, vx * speed * dt, vy * speed * dt)

    if (e.lastD === undefined || d < e.lastD - 1.5 || d > e.lastD + 48) {
      e.lastD = d
      e.stuckT = 0
      e.tries = 0
    } else {
      e.stuckT = (e.stuckT || 0) + dt
      if (e.stuckT > 0.5 && e.detour <= 0) {
        e.stuckT = 0
        e.lastD = undefined
        e.tries = (e.tries || 0) + 1
        // apres deux echecs, on longe l obstacle par l autre cote
        if (e.tries % 3 === 0 || !e.side) e.side = (e.side === 1 ? -1 : 1)
        e.dvx = (-dy / d) * e.side
        e.dvy = (dx / d) * e.side
        e.detour = 0.8 + this.rng() * 0.9
      }
    }

    e.moving = true
    e.anim = (e.anim || 0) + dt * 6
    e.dir = Math.abs(vx) > Math.abs(vy) ? (vx > 0 ? 3 : 2) : (vy > 0 ? 0 : 1)
    return d
  }

  compDeliver(n) {
    if (!n.carry || n.carryN <= 0) return
    const owner = this.players.get(n.owner)
    const x = owner ? owner.x + (this.rng() * 12 - 6) : n.x
    const y = owner ? owner.y + 10 : n.y
    this.hostSpawnDrop(n.carry, n.carryN, x, y)
    n.carry = null
    n.carryN = 0
  }

  updateCompanion(n, dt) {
    if (!(n.cd >= 0)) n.cd = 0
    if (n.cd > 0) n.cd -= dt
    const owner = this.players.get(n.owner)
    const mode = n.mode || 'follow'

    // Laisse dure : quoi qu il arrive, un compagnon ne se perd jamais. Sans
    // cette regle, la moindre poursuite ratee l emmene a l autre bout du monde.
    if (owner && mode !== 'hold' && mode !== 'camp') {
      const far = Math.hypot(owner.x - n.x, owner.y - n.y)
      if (far > 560) {
        n.x = owner.x + (this.rng() * 24 - 12)
        n.y = owner.y + (this.rng() * 24 - 12)
        n.nx = n.x
        n.ny = n.y
        n.detour = 0
        n.lastD = undefined
        n.job2 = null
      }
    }

    // en toute circonstance, un compagnon se defend
    const foe = this.nearestHostile(n.x, n.y, mode === 'hunt' ? 420 : 120)
    let fighting = foe && (mode === 'follow' || mode === 'hold' || mode === 'hunt')
    // en mode "suivre", il ne s eloigne jamais beaucoup de son employeur
    if (fighting && mode === 'follow' && owner &&
        (Math.hypot(foe.x - owner.x, foe.y - owner.y) > 150 ||
         Math.hypot(n.x - owner.x, n.y - owner.y) > 150)) fighting = false
    if (fighting && mode === 'hold' &&
        Math.hypot(foe.x - n.hx, foe.y - n.hy) > 170) fighting = false
    if (fighting) {
      const d = this.stepToward(n, foe.x, foe.y, 46, dt)
      if (d > 0 && d < 20 && n.cd <= 0) {
        n.cd = 1
        this.hostHitMob(n.owner, { id: foe.id, dmg: 5 })
      }
      return
    }

    if (mode === 'hold') {
      this.stepToward(n, n.hx, n.hy, 40, dt)
      return
    }

    if (mode === 'follow') {
      if (!owner) return
      const d = Math.hypot(owner.x - n.x, owner.y - n.y)
      if (d > 42) this.stepToward(n, owner.x, owner.y, d > 200 ? 82 : 58, dt)
      else n.moving = false
      if (n.carryN > 0) this.compDeliver(n)
      return
    }

    if (mode === 'hunt') { this.stepToward(n, n.hx, n.hy, 34, dt); return }

    // ordres de recolte
    const kinds = ORDER_TARGETS[mode]
    if (kinds) {
      if (n.carryN >= 8) {
        if (!owner) { n.carry = null; n.carryN = 0; return }
        const d = this.stepToward(n, owner.x, owner.y, 62, dt)
        if (d > 0 && d < 34) this.compDeliver(n)
        return
      }
      if (!n.job2 || !this.resourceAt(n.job2.tx, n.job2.ty)) {
        // on cherche autour du joueur : le compagnon reste dans ses parages
        n.job2 = this.findResourceFor(owner || n, kinds, 300)
        if (!n.job2) {
          if (owner) this.stepToward(n, owner.x, owner.y, 48, dt)
          return
        }
      }
      const gx = n.job2.tx * TILE + 8
      const gy = n.job2.ty * TILE + 14
      const d = this.stepToward(n, gx, gy, 58, dt)
      if (d > 0 && d < 24 && n.cd <= 0) {
        n.cd = 0.5
        const loot = this.hostHitRes(n.owner, { tx: n.job2.tx, ty: n.job2.ty, dmg: 3 }, true)
        if (loot && loot.length) {
          for (const [item, qty] of loot) {
            if (n.carry && n.carry !== item) this.compDeliver(n)
            n.carry = item
            n.carryN = (n.carryN || 0) + qty
          }
          n.job2 = null
        }
      }
      return
    }

    // etablir un camp : rassembler du bois, puis batir
    if (mode === 'camp') {
      if ((n.carryN || 0) < 8 && n.carry !== 'built') {
        const src = n.job2 && this.resourceAt(n.job2.tx, n.job2.ty)
          ? n.job2 : (n.job2 = this.findResourceFor(n, ORDER_TARGETS.wood, 300))
        if (!src) { n.mode = 'hold'; return }
        const d = this.stepToward(n, src.tx * TILE + 8, src.ty * TILE + 14, 58, dt)
        if (d > 0 && d < 24 && n.cd <= 0) {
          n.cd = 0.5
          const loot = this.hostHitRes(n.owner, { tx: src.tx, ty: src.ty, dmg: 3 }, true)
          if (loot && loot.length) {
            n.carryN = (n.carryN || 0) + loot.reduce((a, [, q]) => a + q, 0)
            n.job2 = null
          }
        }
        return
      }
      const cx = Math.floor(n.hx / TILE)
      const cy = Math.floor(n.hy / TILE)
      const d = this.stepToward(n, n.hx, n.hy, 58, dt)
      if (d > 26) return
      if (n.cd > 0) return
      n.cd = 0.5
      const spots = [[0, 0, 'campfire'], [-2, -2, 'wall'], [2, -2, 'wall'], [-2, 2, 'wall'], [2, 2, 'wall']]
      for (const [dx, dy, type] of spots) {
        const tx = cx + dx
        const ty = cy + dy
        const k = this.key(tx, ty)
        if (this.structures.has(k) || this.resourceAt(tx, ty) || this.world.isWater(tx, ty)) continue
        this.hostPlace(n.owner, { tx, ty, type })
        return
      }
      n.carry = 'built'
      n.mode = 'hold'
      this.pushDelta(['nm', n.id, 'hold'])
      if (this.net) this.net.send('note', { text: n.name + ' a termine le camp.' })
      this.log(n.name + ' a termine le camp.', 'good')
      return
    }

    n.moving = false
  }

  hostRecruit(from, d) {
    const n = this.npcs.get(d.id)
    if (!n || n.kind !== 'villager') return
    let owned = 0
    for (const x of this.npcs.values()) if (x.kind === 'comp' && x.owner === from) owned++
    if (owned >= COMPANION_MAX) return
    n.kind = 'comp'
    n.owner = from
    n.mode = 'follow'
    n.hp = 60
    n.carry = null
    n.carryN = 0
    n.cd = 0
    this.pushDelta(['nq', n.id])
    this.pushDelta(['nc', n.id, from, n.vid, n.idx, Math.round(n.x), Math.round(n.y)])
  }

  hostOrder(from, d) {
    const n = this.npcs.get(d.id)
    if (!n || n.kind !== 'comp' || n.owner !== from) return
    n.mode = d.mode
    n.job2 = null
    if (d.hx !== undefined) { n.hx = d.hx; n.hy = d.hy }
    this.pushDelta(['nm', n.id, d.mode])
  }

  hostHurtPlayer(id, dmg) {
    if (id === this.myId) this.takeDamage(dmg)
    else if (this.net) this.net.send('dmg', { dmg }, id)
  }

  takeDamage(dmg) {
    const p = this.me
    if (p.dead) return
    dmg = dmg * this.armorFactor()
    p.hp = clamp(p.hp - dmg, 0, p.maxHp)
    p.hurt = 0.25
    this.float(p.x, p.y - 20, '-' + Math.round(dmg), '#e8503a')
    this.puff(p.x, p.y - 4, '#e8503a', 4)
    if (p.hp <= 0) this.killLocal()
  }

  /* ---------------------------------------------------------------- */
  /* Reseau                                                            */
  /* ---------------------------------------------------------------- */

  netTick(dt) {
    if (this.isHost) {
      this.snapAcc += dt
      if (this.snapAcc >= 1 / SNAP_HZ) {
        this.snapAcc = 0
        this.net.send('snap', this.snapshot())
        this.deltas.length = 0
      }
    }
    this.pinAcc += dt
    if (this.pinAcc >= 1 / PIN_HZ) {
      this.pinAcc = 0
      const p = this.me
      this.net.send('pin', {
        x: Math.round(p.x), y: Math.round(p.y), d: p.dir,
        mv: p.moving ? 1 : 0, hp: Math.round(p.hp),
        dead: p.dead ? 1 : 0, sw: p.swing > 0 ? 1 : 0, li: p.light
      })
    }
  }

  snapshot() {
    const p = []
    for (const pl of this.players.values()) {
      const px = pl.local ? pl.x : pl.nx
      const py = pl.local ? pl.y : pl.ny
      p.push([pl.id, Math.round(px), Math.round(py), pl.dir, pl.moving ? 1 : 0, Math.round(pl.hp), pl.dead ? 1 : 0, pl.light])
    }
    const m = []
    for (const mo of this.mobs.values()) {
      m.push([mo.id, mo.type, Math.round(mo.x), Math.round(mo.y), mo.dir, Math.round(mo.hp)])
    }
    const n = []
    for (const npc of this.npcs.values()) {
      n.push([npc.id, Math.round(npc.x), Math.round(npc.y), npc.dir, npc.moving ? 1 : 0])
    }
    return { t: Math.round(this.time * 10) / 10, w: Math.round(this.worldTime), p, m, n, d: this.deltas.slice() }
  }

  applySnapshot(s) {
    this.time = s.t
    this.worldTime = s.w
    for (const row of s.p) {
      const [id, x, y, dir, mv, hp, dead, light] = row
      if (id === this.myId) continue
      let pl = this.players.get(id)
      if (!pl) pl = this.addPlayer({ id, name: 'Survivant', x, y })
      pl.nx = x
      pl.ny = y
      pl.dir = dir
      pl.moving = !!mv
      pl.hp = hp
      pl.dead = !!dead
      pl.light = light || 0
    }
    const seen = new Set(s.m.map(r => r[0]))
    for (const id of [...this.mobs.keys()]) if (!seen.has(id)) this.mobs.delete(id)
    for (const [id, type, x, y, dir, hp] of s.m) {
      let m = this.mobs.get(id)
      if (!m) {
        m = { id, type, x, y, nx: x, ny: y, dir, hp, anim: 0, hurt: 0 }
        this.mobs.set(id, m)
      } else {
        m.nx = x
        m.ny = y
        m.dir = dir
        m.hp = hp
      }
    }
    for (const d of s.d) this.applyDelta(d)
    for (const [id, x, y, dir, mv] of (s.n || [])) {
      const npc = this.npcs.get(id)
      if (!npc) continue
      npc.nx = x
      npc.ny = y
      npc.dir = dir
      npc.moving = !!mv
    }
  }

  applyPin(id, d) {
    const pl = this.players.get(id)
    if (!pl) return
    pl.nx = d.x
    pl.ny = d.y
    pl.dir = d.d
    pl.moving = !!d.mv
    pl.hp = d.hp
    pl.dead = !!d.dead
    pl.light = d.li || 0
    if (d.sw && pl.swing <= 0) {
      pl.swing = 0.25
      // swingDir n est pas transmis : on le deduit de l orientation
      pl.swingDir = [Math.PI / 2, -Math.PI / 2, Math.PI, 0][pl.dir] || 0
    }
  }

  welcomePayload() {
    return {
      seed: this.seed,
      time: this.time,
      worldTime: this.worldTime,
      spawn: this.spawn,
      rain: this.rain,
      npcs: [...this.npcs.values()].map(n => [n.id, n.kind, n.vid, n.idx,
        Math.round(n.x), Math.round(n.y), n.owner || null, n.mode || null]),
      harvested: [...this.harvested.entries()],
      structures: [...this.structures.entries()].map(([k, s]) => [k, s.tx, s.ty, s.type, s.hp, Math.round(s.fuel), s.items || null]),
      drops: [...this.drops.values()].map(d => [d.id, d.item, d.n, Math.round(d.x), Math.round(d.y)]),
      players: [...this.players.values()].map(p => ({ id: p.id, name: p.name, look: p.look }))
    }
  }

  applyWelcome(w) {
    this.time = w.time
    this.worldTime = w.worldTime
    this.spawn = w.spawn
    this.rain = w.rain || 0
    for (const [id, kind, vid, idx, x, y, owner, mode] of (w.npcs || [])) {
      const idn = npcIdentity(this.seed, vid, idx)
      this.npcs.set(id, {
        id, kind, vid, idx, owner: owner || undefined, mode: mode || undefined,
        name: idn.name, job: idn.job, line: idn.line, look: idn.look,
        x, y, nx: x, ny: y, dir: 0, anim: 0, moving: false, hp: 60
      })
    }
    this.harvested = new Map(w.harvested)
    this.structures = new Map(w.structures.map(([k, tx, ty, type, hp, fuel, items]) => [k, { tx, ty, type, hp, fuel, items: items || undefined }]))
    this.drops = new Map(w.drops.map(([id, item, n, x, y]) => [id, { id, item, n, x, y, born: this.worldTime }]))
    for (const p of w.players) {
      if (p.id === this.myId) continue
      const ex = this.players.get(p.id)
      if (ex) { ex.name = p.name; ex.look = p.look }
      else this.addPlayer({ id: p.id, name: p.name, look: p.look, x: this.spawn.x, y: this.spawn.y })
    }
    this.me.x = this.spawn.x
    this.me.y = this.spawn.y
    this.dirty = true
  }
}

export { MOBS, STRUCTS, DIRS }
