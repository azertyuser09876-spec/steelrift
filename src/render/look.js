// Apparence des personnages : le corps, les coiffures, la pilosite et les
// lunettes sont des couches separees, superposees a la volee. Chaque partie
// est recolorable independamment, ce qui donne des dizaines de milliers de
// combinaisons a partir d une poignee de cartes de pixels.

/* ------------------------------------------------------------------ */
/* Corps (tete chauve : la coiffure est une couche par-dessus)         */
/* ------------------------------------------------------------------ */

export const BODY_DOWN = [
  '...SSSSSS...',
  '..SSSSSSSS..',
  '..SSSSSSSS..',
  '..SSESSESS..',
  '..SSSSSSSS..',
  '..SSSMMSSS..',
  '...SSSSSS...',
  '..ACCCCCCA..',
  '..ACCCCCCA..',
  '..ACCCCCCA..',
  '...CCCCCC...',
  '...PPPPPP...',
  '...PP..PP...',
  '...PP..PP...',
  '...BB..BB...'
]

export const BODY_DOWN_2 = BODY_DOWN.slice(0, 12).concat([
  '..PPP..PP...',
  '..PP...PPP..',
  '..BB....BB..'
])

export const BODY_UP = [
  '...SSSSSS...',
  '..SSSSSSSS..',
  '..SSSSSSSS..',
  '..SSSSSSSS..',
  '..SSSSSSSS..',
  '..SSSSSSSS..',
  '...SSSSSS...',
  '..ACCCCCCA..',
  '..ACCCCCCA..',
  '..ACCCCCCA..',
  '...CCCCCC...',
  '...PPPPPP...',
  '...PP..PP...',
  '...PP..PP...',
  '...BB..BB...'
]

export const BODY_UP_2 = BODY_UP.slice(0, 12).concat([
  '..PPP..PP...',
  '..PP...PPP..',
  '..BB....BB..'
])

export const BODY_SIDE = [
  '...SSSSS....',
  '..SSSSSSS...',
  '..SSSSSSS...',
  '..SSSSESS...',
  '..SSSSSSS...',
  '..SSSSMSS...',
  '...SSSSS....',
  '...CCCCC....',
  '..ACCCCCA...',
  '...CCCCC....',
  '...CCCCC....',
  '...PPPPP....',
  '...PP.PP....',
  '...PP.PP....',
  '...BB.BB....'
]

export const BODY_SIDE_2 = BODY_SIDE.slice(0, 12).concat([
  '..PPP.PP....',
  '..PP..PPP...',
  '..BB...BB...'
])

/* ------------------------------------------------------------------ */
/* Coiffures et couvre-chefs                                           */
/* ------------------------------------------------------------------ */

const E = '............'

export const HAIRSTYLES = [
  {
    id: 'chauve',
    name: 'Chauve',
    down: [], up: [], side: []
  },
  {
    id: 'court',
    name: 'Courts',
    down: ['...HHHHHH...', '..HHHHHHHH..', '..HH....HH..', '..H......H..'],
    up: ['...HHHHHH...', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '...HHHHHH...'],
    side: ['...HHHHH....', '..HHHHHHH...', '..HHH.......', '..HH........']
  },
  {
    id: 'long',
    name: 'Longs',
    down: ['...HHHHHH...', '..HHHHHHHH..', '..HH....HH..', '..H......H..', '..H......H..', '..H......H..', '..H......H..', '..H......H..'],
    up: ['...HHHHHH...', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '...HHHHHH...', '...HHHHHH...'],
    side: ['...HHHHH....', '..HHHHHHH...', '..HHH.......', '..HH........', '..HH........', '..HH........', '..HH........', '..HH........']
  },
  {
    id: 'queue',
    name: 'Queue',
    down: ['...HHHHHH...', '..HHHHHHHH..', '..HH....HH..', '..H......HH.', '.........HH.', '..........H.'],
    up: ['...HHHHHH...', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '....HHHH....', '....HHHH....', '.....HH.....'],
    side: ['...HHHHH....', '..HHHHHHH...', '.HHH........', 'HHH.........', '.HH.........', '..H.........']
  },
  {
    id: 'crete',
    name: 'Crete',
    down: ['....HHHH....', '....HHHH....', '....HHHH....', '.....HH.....'],
    up: ['....HHHH....', '....HHHH....', '....HHHH....', '....HHHH....', '....HHHH....', '.....HH.....'],
    side: ['...HHHHH....', '..HHHHHHH...', '...HHHH.....', '....HH......']
  },
  {
    id: 'bonnet',
    name: 'Bonnet',
    down: ['...HHHHHH...', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..'],
    up: ['...HHHHHH...', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '..HHHHHHHH..', '...HHHHHH...'],
    side: ['...HHHHH....', '..HHHHHHH...', '..HHHHHHH...', '..HH........']
  },
  {
    id: 'chapeau',
    name: 'Chapeau',
    down: ['...HHHHHH...', '..HHHHHHHH..', '..HHHHHHHH..', '.HHHHHHHHHH.'],
    up: ['...HHHHHH...', '..HHHHHHHH..', '..HHHHHHHH..', '.HHHHHHHHHH.', '..HHHHHHHH..', '...HHHHHH...'],
    side: ['...HHHHH....', '..HHHHHHH...', '..HHHHHHH...', '.HHHHHHHHH..']
  },
  {
    id: 'capuche',
    name: 'Capuche',
    down: ['..HHHHHHHH..', '.HHHHHHHHHH.', '.HH......HH.', '.HH......HH.', '.HH......HH.', '..H......H..', '..HH....HH..'],
    up: ['..HHHHHHHH..', '.HHHHHHHHHH.', '.HHHHHHHHHH.', '.HHHHHHHHHH.', '.HHHHHHHHHH.', '.HHHHHHHHHH.', '..HHHHHHHH..'],
    side: ['..HHHHHH....', '.HHHHHHHH...', '.HHH....H...', '.HHH........', '.HHH........', '..HH........']
  }
]

/* ------------------------------------------------------------------ */
/* Pilosite et lunettes                                                */
/* ------------------------------------------------------------------ */

export const BEARD = {
  down: [E, E, E, E, '..DD....DD..', '..DDDMMDDD..', '...DDDDDD...', '....DDDD....'],
  up: [],
  side: [E, E, E, E, '..DDDDDDD...', '..DDDDMDD...', '...DDDDD....', '....DDD.....']
}

export const GLASSES = {
  down: [E, E, E, '..GLLGGLLG..'],
  up: [],
  side: [E, E, E, '..GGLLLG....']
}

/* ------------------------------------------------------------------ */
/* Palettes                                                            */
/* ------------------------------------------------------------------ */

export const SKINS = [
  '#f0cba8', '#e8b98d', '#d79b6a', '#c98d5f',
  '#a86b42', '#8c5a37', '#6b4227', '#4e2f1c'
]

export const HAIR_COLORS = [
  '#161616', '#3a2a1d', '#5c3a1e', '#8a5a2b', '#b07b38',
  '#c8a24a', '#e0d6b8', '#9a9a9a', '#7a3226', '#b4442f',
  '#3f6f8f', '#6a4a8f', '#3f8f6a', '#c04a7a'
]

export const SHIRTS = [
  '#e0703a', '#3f9dd4', '#7bc25a', '#d1494f',
  '#9b6ad4', '#e0c04a', '#3fb9a5', '#d95f9e',
  '#4a5568', '#e8dcc8', '#8a6236', '#2f6f4f'
]

export const PANTS = [
  '#39405c', '#2b2f42', '#5c4a33', '#3f5c3f',
  '#6b4a5c', '#4a4a4a', '#8a7a5c', '#2f4a6b'
]

export const SHOES = [
  '#241f2e', '#4a331b', '#6b6b6b', '#5c2f2f', '#2f4a3f', '#8a7a5c'
]

/* ------------------------------------------------------------------ */
/* Un "look" : uniquement des index, donc minuscule sur le reseau      */
/* ------------------------------------------------------------------ */

export const DEFAULT_LOOK = {
  skin: 1, hair: 1, hairColor: 1, shirt: 0, pants: 0, shoes: 0, beard: 0, glasses: 0
}

export function normalizeLook(l) {
  const s = { ...DEFAULT_LOOK, ...(l || {}) }
  const wrap = (v, n) => ((Math.round(Number(v) || 0) % n) + n) % n
  return {
    skin: wrap(s.skin, SKINS.length),
    hair: wrap(s.hair, HAIRSTYLES.length),
    hairColor: wrap(s.hairColor, HAIR_COLORS.length),
    shirt: wrap(s.shirt, SHIRTS.length),
    pants: wrap(s.pants, PANTS.length),
    shoes: wrap(s.shoes, SHOES.length),
    beard: s.beard ? 1 : 0,
    glasses: s.glasses ? 1 : 0
  }
}

export function randomLook() {
  const r = n => Math.floor(Math.random() * n)
  return {
    skin: r(SKINS.length),
    hair: r(HAIRSTYLES.length),
    hairColor: r(HAIR_COLORS.length),
    shirt: r(SHIRTS.length),
    pants: r(PANTS.length),
    shoes: r(SHOES.length),
    beard: Math.random() < 0.3 ? 1 : 0,
    glasses: Math.random() < 0.22 ? 1 : 0
  }
}

export const lookKey = l =>
  `${l.skin}.${l.hair}.${l.hairColor}.${l.shirt}.${l.pants}.${l.shoes}.${l.beard}.${l.glasses}`

export function countCombos() {
  return SKINS.length * HAIRSTYLES.length * HAIR_COLORS.length *
    SHIRTS.length * PANTS.length * SHOES.length * 2 * 2
}
