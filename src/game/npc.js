// Habitants du monde : villageois, commercants et compagnons.
//
// Les villageois sont engendres par l hote a l approche d un village, avec une
// identite deterministe (meme graine => memes noms, memes visages partout).
// Les compagnons sont des villageois recrutes : ils obeissent a des ordres et,
// a defaut d ordre, vaquent a leurs occupations.

import { hash2, mulberry32 } from '../core/rng.js'

export const NPC_KINDS = { VILLAGER: 'villager', TRADER: 'trader', COMPANION: 'comp' }

const PRENOMS = [
  'Anselme', 'Brigitte', 'Corin', 'Dagmar', 'Elias', 'Fanny', 'Gaspard', 'Hedwige',
  'Isidore', 'Jehanne', 'Kilian', 'Lorette', 'Merlin', 'Norah', 'Osian', 'Perrine',
  'Quentin', 'Roselyne', 'Sylvain', 'Thelma', 'Ulric', 'Violaine', 'Wendel', 'Yvonne'
]

const METIERS = [
  'bucheron', 'tailleur de pierre', 'herboriste', 'chasseur', 'forgeron',
  'meunier', 'potier', 'berger', 'tisserand', 'apiculteur'
]

const REPLIQUES = [
  'Les nuits sont plus longues qu avant.',
  'Ne trainez pas dehors apres le crepuscule.',
  'Le puits ne tarit jamais, prenez-en.',
  'On dit que le fer dort dans la roche, au nord.',
  'Un loup a emporte deux betes la semaine passee.',
  'Si vous cherchez a troquer, voyez l etal.',
  'Le toit fuit, mais la maison tient.',
  'Bonne route, etranger.',
  'Rien ne pousse sans qu on s en occupe.',
  'La horde revient tous les cinq soirs. Comptez bien.'
]

const vidHash = vid =>
  Array.from(String(vid)).reduce((a, c) => Math.imul(a, 31) + c.charCodeAt(0) | 0, 7)

// Melange deterministe : chaque village tire sa propre liste de prenoms, ce
// qui garantit qu aucun habitant n en partage un avec son voisin.
function shuffled(list, rng) {
  const a = list.slice()
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1))
    const t = a[i]; a[i] = a[j]; a[j] = t
  }
  return a
}

const rosterCache = new Map()

function roster(seed, vid) {
  const key = seed + '|' + vid
  let r = rosterCache.get(key)
  if (!r) {
    r = shuffled(PRENOMS, mulberry32((Math.imul(vidHash(vid), 0x9e3779b1) ^ seed) >>> 0))
    rosterCache.set(key, r)
    if (rosterCache.size > 200) rosterCache.clear()
  }
  return r
}

// Identite stable d un habitant, deduite du village et de son rang.
export function npcIdentity(seed, vid, index) {
  const r = mulberry32((Math.imul(vidHash(vid), 0x85ebca6b) ^ Math.imul(index + 1, 0xc2b2ae35)) >>> 0)
  const pick = arr => arr[Math.floor(r() * arr.length)]
  return {
    name: roster(seed, vid)[index % PRENOMS.length],
    job: pick(METIERS),
    line: pick(REPLIQUES),
    look: {
      skin: Math.floor(r() * 8),
      hair: Math.floor(r() * 8),
      hairColor: Math.floor(r() * 14),
      shirt: Math.floor(r() * 12),
      pants: Math.floor(r() * 8),
      shoes: Math.floor(r() * 6),
      beard: r() < 0.3 ? 1 : 0,
      glasses: r() < 0.15 ? 1 : 0
    }
  }
}

/* ------------------------------------------------------------------ */
/* Commerce                                                            */
/* ------------------------------------------------------------------ */

// Ce qu un etal peut proposer, par famille de metier.
const CATALOGUE = [
  'wood', 'stone', 'fiber', 'flint', 'berry', 'meat', 'cooked', 'mushroom',
  'iron_ore', 'iron', 'hide', 'rope', 'bandage', 'torch', 'campfire', 'chest',
  'bed', 'vest', 'axe', 'pick', 'sword', 'iron_axe', 'iron_pick', 'iron_sword',
  'seeds', 'rod'
]

// Stock deterministe : le meme commercant propose la meme chose a tout le monde.
export function traderStock(seed, vid, index) {
  const vh = Array.from(String(vid)).reduce((a, c) => (a * 31 + c.charCodeAt(0)) | 0, 11)
  const r = mulberry32((vh ^ (index * 40503) ^ seed) >>> 0)
  const pool = CATALOGUE.slice()
  const offers = []
  const n = 4 + Math.floor(r() * 3)
  for (let i = 0; i < n && pool.length; i++) {
    const k = Math.floor(r() * pool.length)
    const id = pool.splice(k, 1)[0]
    offers.push({ id, qty: 1 + Math.floor(r() * 5) })
  }
  return offers
}

/* ------------------------------------------------------------------ */
/* Ordres donnes aux compagnons                                        */
/* ------------------------------------------------------------------ */

export const ORDERS = [
  { id: 'follow', name: 'Me suivre', hint: 'reste a vos cotes et vous defend' },
  { id: 'hold', name: 'Rester ici', hint: 'monte la garde sur place' },
  { id: 'wood', name: 'Couper du bois', hint: 'abat les arbres et depose le bois' },
  { id: 'stone', name: 'Extraire la pierre', hint: 'casse les rochers et depose la pierre' },
  { id: 'food', name: 'Cueillir', hint: 'ramasse baies et champignons' },
  { id: 'hunt', name: 'Chasser', hint: 'traque les creatures hostiles' }
]

export const ORDER_TARGETS = {
  wood: ['tree', 'pine'],
  stone: ['rock', 'ironore'],
  food: ['bush', 'mushroom', 'cactus', 'reed']
}

// Ce qu un compagnon rapporte quand il travaille.
export const GATHER_YIELD = {
  tree: 'wood', pine: 'wood', rock: 'stone', ironore: 'iron_ore',
  bush: 'berry', mushroom: 'mushroom', cactus: 'fiber', reed: 'fiber'
}

export const COMPANION_COST = 55
export const COMPANION_MAX = 3
