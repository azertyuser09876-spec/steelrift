// Objets, recettes et utilitaires d'inventaire.

export const ITEMS = {
  wood:     { name: 'Bois',           stack: 99 },
  stone:    { name: 'Pierre',         stack: 99 },
  fiber:    { name: 'Fibre',          stack: 99 },
  flint:    { name: 'Silex',          stack: 99 },
  berry:    { name: 'Baies',          stack: 99, eat: { food: 12, water: 5 } },
  meat:     { name: 'Viande crue',    stack: 99, eat: { food: 10, hp: -4 } },
  cooked:   { name: 'Viande grillee', stack: 99, eat: { food: 34, hp: 4 } },
  bandage:  { name: 'Bandage',        stack: 20, eat: { hp: 28 } },
  axe:      { name: 'Hache',          stack: 1,  tool: 'axe',   dmg: 4 },
  pick:     { name: 'Pioche',         stack: 1,  tool: 'pick',  dmg: 4 },
  sword:    { name: 'Epee de silex',  stack: 1,  tool: 'sword', dmg: 9 },
  torch:    { name: 'Torche',         stack: 10, light: 78,     dmg: 2 },
  campfire: { name: 'Feu de camp',    stack: 10, place: 'campfire' },
  wall:     { name: 'Mur en rondins', stack: 50, place: 'wall' },
  chest:    { name: 'Coffre',         stack: 10, place: 'chest' },
  mushroom: { name: 'Champignon',     stack: 99, eat: { food: 14, hp: -2 } },
  iron_ore: { name: 'Minerai de fer', stack: 99 },
  iron:     { name: 'Lingot de fer',  stack: 99 },
  hide:     { name: 'Peau',           stack: 99 },
  rope:     { name: 'Corde',          stack: 99 },
  iron_axe:   { name: 'Hache en fer',  stack: 1, tool: 'axe',   dmg: 7 },
  iron_pick:  { name: 'Pioche en fer', stack: 1, tool: 'pick',  dmg: 7 },
  iron_sword: { name: 'Epee en fer',   stack: 1, tool: 'sword', dmg: 15 },
  vest:     { name: 'Gilet de cuir',  stack: 1, armor: 0.32 },
  bed:      { name: 'Lit',            stack: 5,  place: 'bed' },
  coin:     { name: 'Piece',          stack: 999 },
  seeds:    { name: 'Graines',        stack: 99, place: 'plot' },
  rod:      { name: 'Canne a peche',  stack: 1 },
  fish:     { name: 'Poisson',        stack: 99, eat: { food: 16, water: 6 } },
  grilled:  { name: 'Poisson grille', stack: 99, eat: { food: 30, hp: 3 } }
}

// Valeur de reference d un objet, en pieces.
export const PRICES = {
  wood: 1, stone: 1, fiber: 1, flint: 2, berry: 2, mushroom: 2, meat: 3,
  cooked: 7, fish: 4, grilled: 9, iron_ore: 6, iron: 14, hide: 7, rope: 6,
  bandage: 9, torch: 4, wall: 2, campfire: 20, chest: 28, bed: 45,
  axe: 22, pick: 22, sword: 30, vest: 50,
  iron_axe: 80, iron_pick: 80, iron_sword: 110, seeds: 8, rod: 35, coin: 1
}

export const buyPrice = id => Math.max(1, Math.round((PRICES[id] || 5) * 1.5))
export const sellPrice = id => Math.max(1, Math.floor((PRICES[id] || 5) * 0.45))

export const RECIPES = [
  { id: 'axe',      out: ['axe', 1],      need: { wood: 5, fiber: 3 } },
  { id: 'pick',     out: ['pick', 1],     need: { wood: 5, stone: 4 } },
  { id: 'sword',    out: ['sword', 1],    need: { wood: 3, flint: 3, fiber: 2 } },
  { id: 'torch',    out: ['torch', 2],    need: { wood: 2, fiber: 2 } },
  { id: 'bandage',  out: ['bandage', 1],  need: { fiber: 6 } },
  { id: 'wall',     out: ['wall', 4],     need: { wood: 6 } },
  { id: 'campfire', out: ['campfire', 1], need: { wood: 8, stone: 4 } },
  { id: 'chest',    out: ['chest', 1],    need: { wood: 12, fiber: 4 } },
  { id: 'cooked',   out: ['cooked', 1],   need: { meat: 1 }, fire: true },
  { id: 'rope',     out: ['rope', 1],     need: { fiber: 8 } },
  { id: 'iron',     out: ['iron', 1],     need: { iron_ore: 2, wood: 2 }, fire: true },
  { id: 'iron_axe',   out: ['iron_axe', 1],   need: { iron: 3, wood: 3, rope: 1 } },
  { id: 'iron_pick',  out: ['iron_pick', 1],  need: { iron: 3, wood: 3, rope: 1 } },
  { id: 'iron_sword', out: ['iron_sword', 1], need: { iron: 4, wood: 2, rope: 1 } },
  { id: 'vest',     out: ['vest', 1],     need: { hide: 4, rope: 2 } },
  { id: 'bed',      out: ['bed', 1],      need: { wood: 10, hide: 3, fiber: 6 } },
  { id: 'rod',      out: ['rod', 1],      need: { wood: 6, fiber: 6, rope: 1 } },
  { id: 'grilled',  out: ['grilled', 1],  need: { fish: 1 }, fire: true }
]

export const INV_SIZE = 24
export const HOTBAR_SIZE = 6

export function itemName(id) {
  return ITEMS[id] ? ITEMS[id].name : id
}

export function countItem(inv, id) {
  let n = 0
  for (const s of inv) if (s && s.id === id) n += s.n
  return n
}

export function addItem(inv, id, n) {
  const max = ITEMS[id] ? ITEMS[id].stack : 99
  let left = n
  for (let i = 0; i < inv.length && left > 0; i++) {
    const s = inv[i]
    if (s && s.id === id && s.n < max) {
      const put = Math.min(max - s.n, left)
      s.n += put
      left -= put
    }
  }
  for (let i = 0; i < inv.length && left > 0; i++) {
    if (!inv[i]) {
      const put = Math.min(max, left)
      inv[i] = { id, n: put }
      left -= put
    }
  }
  return n - left
}

export function removeItem(inv, id, n) {
  let left = n
  for (let i = inv.length - 1; i >= 0 && left > 0; i--) {
    const s = inv[i]
    if (!s || s.id !== id) continue
    const take = Math.min(s.n, left)
    s.n -= take
    left -= take
    if (s.n <= 0) inv[i] = null
  }
  return left === 0
}

export function canCraft(inv, recipe) {
  for (const [id, n] of Object.entries(recipe.need)) {
    if (countItem(inv, id) < n) return false
  }
  return true
}

export function hasRoom(inv, id, n) {
  const max = ITEMS[id] ? ITEMS[id].stack : 99
  let room = 0
  for (const s of inv) {
    if (!s) room += max
    else if (s.id === id) room += max - s.n
    if (room >= n) return true
  }
  return false
}
