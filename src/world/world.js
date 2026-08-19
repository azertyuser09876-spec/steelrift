import { fbm, hash2 } from '../core/rng.js'

export const TILE = 16
export const CHUNK = 32

// Les villages sont places de facon deterministe : une cellule de 96 cases
// contient au plus un village, decide par la graine. Aucun peer n a donc
// besoin de transmettre quoi que ce soit sur leur emplacement.
export const VILLAGE_CELL = 96
export const VILLAGE_RADIUS = 8

export const T = {
  DEEP: 0,
  WATER: 1,
  SAND: 2,
  GRASS: 3,
  DRY: 4,
  ROCK: 5,
  SNOW: 6
}

export const TILE_NAMES = ['Eau profonde', 'Eau', 'Sable', 'Prairie', 'Steppe', 'Roche', 'Neige']

// Ressources recoltables. hp = nombre de coups avec le bon outil.
export const RESOURCES = {
  tree:   { hp: 5,  solid: true,  tool: 'axe',  yield: [['wood', 3], ['fiber', 1]], respawn: 210 },
  pine:   { hp: 5,  solid: true,  tool: 'axe',  yield: [['wood', 3]],               respawn: 210 },
  rock:   { hp: 6,  solid: true,  tool: 'pick', yield: [['stone', 3], ['flint', 1]], respawn: 260 },
  bush:   { hp: 2,  solid: false, tool: null,   yield: [['berry', 2], ['fiber', 1]], respawn: 130 },
  cactus: { hp: 3,  solid: true,  tool: null,   yield: [['fiber', 2], ['berry', 1]], respawn: 180 },
  flint:  { hp: 1,  solid: false, tool: null,   yield: [['flint', 2]],              respawn: 240 },
  // Batis de village : indestructibles, jamais recoltables.
  hut:    { hp: 0, solid: true,  fixed: true },
  well:   { hp: 0, solid: true,  fixed: true, drink: true },
  stall:  { hp: 0, solid: true,  fixed: true, market: true },
  lamp:   { hp: 0, solid: false, fixed: true, light: 62 },
  fence:  { hp: 0, solid: false, fixed: true },
  mushroom: { hp: 1, solid: false, tool: null,  yield: [['mushroom', 2]],           respawn: 160 },
  reed:   { hp: 1,  solid: false, tool: null,   yield: [['fiber', 3]],              respawn: 120 },
  ironore: { hp: 9, solid: true,  tool: 'pick', yield: [['iron_ore', 2], ['stone', 2]], respawn: 320 }
}

export class World {
  constructor(seed) {
    this.seed = seed >>> 0
    this.chunks = new Map()
    this.order = []
    this.villages = new Map()
  }

  /* ---------------- villages ---------------- */

  // Centre du village d une cellule, ou null. Resultat mis en cache : la
  // fonction est appelee pour chaque case visible, a chaque image.
  villageCenter(cx, cy) {
    const key = cx + ':' + cy
    if (this.villages.has(key)) return this.villages.get(key)
    let v = null
    if (hash2(cx, cy, (this.seed ^ 0x5171) | 0) < 0.3) {
      const ox = 20 + Math.floor(hash2(cx, cy, (this.seed ^ 0x1111) | 0) * (VILLAGE_CELL - 40))
      const oy = 20 + Math.floor(hash2(cx, cy, (this.seed ^ 0x2222) | 0) * (VILLAGE_CELL - 40))
      const tx = cx * VILLAGE_CELL + ox
      const ty = cy * VILLAGE_CELL + oy
      const t = this.computeTile(tx, ty)
      // il faut du terrain habitable, et pas une pointe de montagne
      if (t === T.GRASS || t === T.DRY) {
        let ok = true
        for (let d = -4; d <= 4 && ok; d += 4) {
          for (let e = -4; e <= 4; e++) {
            const tt = this.computeTile(tx + d, ty + e)
            if (tt === T.DEEP || tt === T.WATER) { ok = false; break }
          }
        }
        if (ok) v = { id: key, tx, ty }
      }
    }
    this.villages.set(key, v)
    if (this.villages.size > 400) this.villages.clear()
    return v
  }

  // Village dont le centre est le plus proche d une case (distance de Tchebychev).
  nearestVillage(tx, ty) {
    const cx = Math.floor(tx / VILLAGE_CELL)
    const cy = Math.floor(ty / VILLAGE_CELL)
    let best = null
    let bestD = Infinity
    for (let dy = -1; dy <= 1; dy++) {
      for (let dx = -1; dx <= 1; dx++) {
        const v = this.villageCenter(cx + dx, cy + dy)
        if (!v) continue
        const d = Math.max(Math.abs(v.tx - tx), Math.abs(v.ty - ty))
        if (d < bestD) { bestD = d; best = v }
      }
    }
    return best ? { ...best, dist: bestD } : null
  }

  // Plan du village : puits au centre, place degagee, maisons sur une trame,
  // lampadaires entre elles, palissade au bord.
  villageProp(v, tx, ty) {
    const dx = tx - v.tx
    const dy = ty - v.ty
    const ad = Math.max(Math.abs(dx), Math.abs(dy))
    if (ad > VILLAGE_RADIUS) return null
    const h = hash2(tx, ty, (this.seed ^ 0x7777) | 0)

    // palissade continue, avec quatre portes dans l axe du puits
    if (ad === VILLAGE_RADIUS) {
      if (dx === 0 || dy === 0 || Math.abs(dx) === 1 || Math.abs(dy) === 1) return null
      return 'fence'
    }

    if (ad === 0) return 'well'
    if (ad <= 2) return null                       // place du puits, degagee

    // etals sur la place, adosses au premier anneau
    if (ad === 3 && (dx === 0 || dy === 0)) return h < 0.55 ? 'stall' : null

    const gx = ((dx % 3) + 3) % 3
    const gy = ((dy % 3) + 3) % 3
    if (gx === 0 && gy === 0) return h < 0.88 ? 'hut' : null
    if (gx === 1 && gy === 1) return h < 0.45 ? 'lamp' : null
    return null
  }

  elevation(tx, ty) {
    const base = fbm(tx / 130, ty / 130, this.seed, 5)
    const ridge = fbm(tx / 45 + 300, ty / 45 - 210, (this.seed ^ 0x51ed) | 0, 3)
    return base * 0.78 + ridge * 0.22
  }

  moisture(tx, ty) {
    return fbm(tx / 78 + 811, ty / 78 - 407, (this.seed ^ 0x9e37) | 0, 4)
  }

  heat(tx, ty) {
    return fbm(tx / 190 - 91, ty / 190 + 55, (this.seed ^ 0x1a2b) | 0, 3)
  }

  computeTile(tx, ty) {
    const e = this.elevation(tx, ty)
    if (e < 0.315) return T.DEEP
    if (e < 0.375) return T.WATER
    if (e < 0.405) return T.SAND
    if (e > 0.735) return this.heat(tx, ty) < 0.45 ? T.SNOW : T.ROCK
    if (e > 0.665) return T.ROCK
    const m = this.moisture(tx, ty)
    const h = this.heat(tx, ty)
    if (h > 0.62 && m < 0.44) return T.DRY
    if (m < 0.34) return T.DRY
    return T.GRASS
  }

  chunk(cx, cy) {
    const key = cx + ',' + cy
    let c = this.chunks.get(key)
    if (c) return c
    c = new Uint8Array(CHUNK * CHUNK)
    const ox = cx * CHUNK
    const oy = cy * CHUNK
    for (let y = 0; y < CHUNK; y++) {
      for (let x = 0; x < CHUNK; x++) {
        c[y * CHUNK + x] = this.computeTile(ox + x, oy + y)
      }
    }
    this.chunks.set(key, c)
    this.order.push(key)
    if (this.order.length > 512) this.chunks.delete(this.order.shift())
    return c
  }

  tile(tx, ty) {
    const cx = Math.floor(tx / CHUNK)
    const cy = Math.floor(ty / CHUNK)
    const c = this.chunk(cx, cy)
    return c[(ty - cy * CHUNK) * CHUNK + (tx - cx * CHUNK)]
  }

  isWater(tx, ty) {
    const t = this.tile(tx, ty)
    return t === T.WATER || t === T.DEEP
  }

  // Ressource naturelle deterministe pour une case donnee.
  resource(tx, ty) {
    const v = this.nearestVillage(tx, ty)
    if (v && v.dist <= VILLAGE_RADIUS) return this.villageProp(v, tx, ty)
    const t = this.tile(tx, ty)
    const h = hash2(tx, ty, (this.seed ^ 0xabcdef) | 0)
    if (t === T.GRASS) {
      const forest = fbm(tx / 26, ty / 26, (this.seed ^ 0x7717) | 0, 3)
      if (forest > 0.56 && h < 0.32) return 'tree'
      if (forest > 0.56 && h > 0.93 && h < 0.955) return 'mushroom'
      if (h > 0.990) return 'ironore'
      if (h > 0.974) return 'rock'
      if (h > 0.935) return 'bush'
      // roseaux au bord de l eau
      if (h > 0.80 && (this.isWater(tx + 1, ty) || this.isWater(tx - 1, ty) ||
                       this.isWater(tx, ty + 1) || this.isWater(tx, ty - 1))) return 'reed'
      return null
    }
    if (t === T.SNOW) {
      if (h < 0.16) return 'pine'
      if (h > 0.982) return 'ironore'
      if (h > 0.962) return 'rock'
      return null
    }
    if (t === T.ROCK) {
      if (h > 0.955) return 'ironore'
      return h > 0.845 ? 'rock' : null
    }
    if (t === T.DRY) {
      if (h > 0.955) return 'cactus'
      if (h > 0.925) return 'bush'
      return null
    }
    if (t === T.SAND) {
      if (h > 0.982) return 'flint'
      if (h > 0.93 && (this.isWater(tx + 1, ty) || this.isWater(tx - 1, ty) ||
                       this.isWater(tx, ty + 1) || this.isWater(tx, ty - 1))) return 'reed'
      return null
    }
    return null
  }

  // Case franchissable a pied (avant prise en compte des constructions).
  blockedTile(tx, ty) {
    return this.tile(tx, ty) === T.DEEP
  }

  findSpawn() {
    for (let r = 0; r < 400; r++) {
      for (let a = 0; a < 16; a++) {
        const ang = (a / 16) * Math.PI * 2
        const tx = Math.round(Math.cos(ang) * r)
        const ty = Math.round(Math.sin(ang) * r)
        if (this.tile(tx, ty) !== T.GRASS) continue
        if (this.resource(tx, ty)) continue
        const nv = this.nearestVillage(tx, ty)
        if (nv && nv.dist <= VILLAGE_RADIUS + 3) continue
        let clear = true
        for (let dy = -1; dy <= 1 && clear; dy++) {
          for (let dx = -1; dx <= 1; dx++) {
            if (this.blockedTile(tx + dx, ty + dy) || this.resource(tx + dx, ty + dy)) {
              clear = false
              break
            }
          }
        }
        if (clear) return { x: tx * TILE + TILE / 2, y: ty * TILE + TILE / 2 }
      }
    }
    return { x: 8, y: 8 }
  }
}
