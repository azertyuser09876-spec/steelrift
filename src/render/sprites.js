// Tous les assets sont dessines ici, en code : pas un seul fichier image.
// Les sprites sont ecrits en "pixel maps" (une lettre = un pixel = une couleur
// de palette), les tuiles de terrain sont generees avec du bruit deterministe.

import { hash2 } from '../core/rng.js'
import { TILE, T } from '../world/world.js'
import {
  BODY_DOWN, BODY_DOWN_2, BODY_UP, BODY_UP_2, BODY_SIDE, BODY_SIDE_2,
  HAIRSTYLES, BEARD, GLASSES, SKINS, HAIR_COLORS, SHIRTS, PANTS, SHOES,
  normalizeLook, lookKey
} from './look.js'

export { SKINS, HAIR_COLORS, SHIRTS, PANTS, SHOES, HAIRSTYLES } from './look.js'

export function pixels(rows, pal, scale = 1) {
  let w = 0
  for (const r of rows) w = Math.max(w, r.length)
  const h = rows.length
  const c = document.createElement('canvas')
  c.width = w * scale
  c.height = h * scale
  const g = c.getContext('2d')
  for (let y = 0; y < h; y++) {
    const row = rows[y]
    for (let x = 0; x < row.length; x++) {
      const col = pal[row[x]]
      if (!col) continue
      g.fillStyle = col
      g.fillRect(x * scale, y * scale, scale, scale)
    }
  }
  return c
}

/* ------------------------------------------------------------------ */
/* Personnages : corps + coiffure + pilosite, composes couche par couche */
/* ------------------------------------------------------------------ */

function shade(hexColor, amount) {
  const n = parseInt(hexColor.slice(1), 16)
  const ch = i => {
    const v = (n >> (16 - i * 8)) & 0xff
    return Math.max(0, Math.min(255, Math.round(v + 255 * amount)))
  }
  return '#' + [ch(0), ch(1), ch(2)].map(v => v.toString(16).padStart(2, '0')).join('')
}

function bodyPalette(L) {
  const skin = SKINS[L.skin]
  return {
    S: skin,
    A: skin,
    E: '#241a17',
    M: shade(skin, -0.22),
    C: SHIRTS[L.shirt],
    P: PANTS[L.pants],
    B: SHOES[L.shoes]
  }
}

const MOB_SKIN = '#7fa26a'

const SLIME_A = [
  '............',
  '....GGGG....',
  '..GGGGGGGG..',
  '.GGGGGGGGGG.',
  '.GGEGGGGEGG.',
  'GGGGGGGGGGGG',
  'GGGGGGGGGGGG',
  '.GGGGGGGGGG.',
  '..DDDDDDDD..'
]

const SLIME_B = [
  '............',
  '............',
  '...GGGGGG...',
  '..GGGGGGGG..',
  '.GGEGGGGEGG.',
  'GGGGGGGGGGGG',
  'GGGGGGGGGGGG',
  '.GGGGGGGGGG.',
  '..DDDDDDDD..'
]

const SLIME_PAL = { G: '#5fbf6a', D: '#2f7a41', E: '#12241a' }

/* ------------------------------------------------------------------ */
/* Decor                                                               */
/* ------------------------------------------------------------------ */

const TREE = [
  '......LLLL......',
  '....LLLLLLLL....',
  '...LLLLLLLLLL...',
  '..LLLLDDLLLLLL..',
  '.LLLLLDDLLLLLLL.',
  'LLLLLLLLLLLLLLLL',
  'LLDLLLLLLLLDLLLL',
  'LLLLLLLLLLLLLLLL',
  '.LLLLLLLLLLLLLL.',
  '..LLLLLLLLLLLL..',
  '...LLDLLLLLLL...',
  '....LLLLLLLL....',
  '.....LLLLLL.....',
  '......TTTT......',
  '......TKTT......',
  '......TTKT......',
  '......TKTT......',
  '......TTTT......',
  '.....TTTTTT.....',
  '....KKTTTTKK....'
]

const TREE_PAL = { L: '#4f9e4a', D: '#357a37', T: '#7a5230', K: '#553719' }
const TREE_PAL_2 = { L: '#5cae52', D: '#3d8a3d', T: '#6e4a2c', K: '#4a3016' }
const TREE_PAL_3 = { L: '#438a42', D: '#2d6b30', T: '#845a36', K: '#5e3d1d' }
const PINE_PAL = { L: '#3f8f7a', D: '#2c6b5c', T: '#6b4a2c', K: '#4a3018' }

const ROCK = [
  '................',
  '.....RRRRR......',
  '...RRRRRRRRR....',
  '..RRRLRRRRRRR...',
  '.RRRLLRRRRRRRR..',
  '.RRRRRRRRRRRRR..',
  'RRRRRRRRRRRRRRRR',
  'RRRDRRRRRRRRDRRR',
  '.RRRRRRRRRRRRRR.',
  '..DDDDDDDDDDDD..'
]

const ROCK_PAL = { R: '#8d94a3', L: '#b9c0ce', D: '#5b6272' }

const BUSH = [
  '................',
  '.....VVVV.......',
  '...VVVVVVVV.....',
  '..VVVBVVVBVV....',
  '..VVVVVVVVVV....',
  '.VVVVBVVVVVVV...',
  '.VVVVVVVVVVVV...',
  '..VVVVVVVVVV....',
  '...WVVVVVVW.....',
  '....WWWWWW......'
]

const BUSH_PAL = { V: '#4a8f3c', B: '#d8455f', W: '#2f5c28' }

const CACTUS = [
  '................',
  '......NNN.......',
  '..N...NNN...N...',
  '.NNN..NNN..NNN..',
  '.NNN..NNN..NNN..',
  '.NNNNNNNNNNNNN..',
  '..NNNNNNNNNNN...',
  '......NNN.......',
  '......NNN.......',
  '.....NNNNN......'
]

const CACTUS_PAL = { N: '#4f8f5e' }

const FLINT = [
  '................',
  '................',
  '................',
  '................',
  '................',
  '.....FF.........',
  '....FFFF..FF....',
  '...FFFFF.FFFF...',
  '...DDDDD.DDDD...',
  '................'
]

const FLINT_PAL = { F: '#6e7887', D: '#454d5c' }


const MUSHROOM = [
  '................',
  '................',
  '................',
  '.....RRRR.......',
  '....RWRRRR......',
  '...RRRRRWRR.....',
  '...RRWRRRRR.....',
  '....WWWWWW......',
  '.....WWWW.......',
  '.....WWWW.......'
]

const MUSHROOM_PAL = { R: '#c4453f', W: '#e8dcc8' }

const REED = [
  '................',
  '.....N..........',
  '....NN...N......',
  '....NN...NN.....',
  '...NN...NN..N...',
  '...NN..NN..NN...',
  '..NN..NN...NN...',
  '..NN..NN..NN....',
  '..NNNNNNNNNN....',
  '...GGGGGGGG.....'
]

const REED_PAL = { N: '#7fae4a', G: '#4a6b3a' }

const IRONORE = [
  '................',
  '.....RRRRR......',
  '...RRRRIRRR.....',
  '..RRIRRRRRRR....',
  '.RRRRRRRIRRRR...',
  '.RRIRRRRRRRRR...',
  'RRRRRRRIRRRRRR..',
  'RRRIRRRRRRIRRR..',
  '.RRRRRRRRRRRR...',
  '..DDDDDDDDDD....'
]

const IRONORE_PAL = { R: '#8d94a3', I: '#c98a4a', D: '#5b6272' }

const BED = [
  '................',
  '................',
  '..KKKKKKKKKKKK..',
  '..KWWWWWWWWWWK..',
  '..KWPPPPPPPPWK..',
  '..KWPPPPPPPPWK..',
  '..KWWWWWWWWWWK..',
  '..KLLLLWWWWWWK..',
  '..KLLLLWWWWWWK..',
  '..KKKKKKKKKKKK..'
]

const BED_PAL = { K: '#4a331b', W: '#8a6236', P: '#b8453f', L: '#e8dcc8' }

const WOLF_A = [
  '................',
  '............KK.K',
  '...K........KKKK',
  '..KKK......KKKKK',
  '.KKKKKKKKKKKKEKK',
  '.KKKKKKKKKKKKKKK',
  '.KKKKKKKKKKKKWKK',
  '..KKKKKKKKKKKKK.',
  '..K.KK....KK.K..',
  '..K.KK....KK.K..',
  '..K.KK....KK.K..',
  '..D.DD....DD.D..'
]

const WOLF_B = [
  '................',
  '............KK.K',
  '...K........KKKK',
  '..KKK......KKKKK',
  '.KKKKKKKKKKKKEKK',
  '.KKKKKKKKKKKKKKK',
  '.KKKKKKKKKKKKWKK',
  '..KKKKKKKKKKKKK.',
  '.KK..KK..KK..KK.',
  '.K...KK..KK...K.',
  '.K...KK..KK...K.',
  '.D...DD..DD...D.'
]

const WOLF_PAL = { K: '#6e6f78', W: '#c9cbd4', E: '#d8b13a', D: '#3f4048' }
const BOAR_PAL = { K: '#6b4f3a', W: '#e8dcc8', E: '#2a1a12', D: '#3d2a1c' }


/* ---------------- batis de village ---------------- */

const HUT = [
  '................',
  '.....RRRRRR.....',
  '....RRRRRRRR....',
  '...RRRRRRRRRR...',
  '..RRRRRRRRRRRR..',
  '.RRRRRRRRRRRRRR.',
  'RRRRRRRRRRRRRRRR',
  '.WWWWWWWWWWWWWW.',
  '.WWWWWWWWWWWWWW.',
  '.WWKKWWWWWWKKWW.',
  '.WWKKWWWWWWKKWW.',
  '.WWWWWWWWWWWWWW.',
  '.WWWWWDDDDWWWWW.',
  '.WWWWWDDDDWWWWW.',
  '.WWWWWDDMDWWWWW.',
  '.WWWWWDDDDWWWWW.',
  '.WWWWWDDDDWWWWW.',
  '.BBBBBBBBBBBBBB.'
]

const HUT_PAL = { R: '#a0442f', W: '#d9c9a8', K: '#3f5c7a', D: '#7a5230', M: '#e0bb54', B: '#5c4a33' }
const HUT_PAL_2 = { R: '#8a6236', W: '#c9b98f', K: '#3f5c7a', D: '#6b4a28', M: '#e0bb54', B: '#4a3b28' }
const HUT_PAL_3 = { R: '#7a5a7a', W: '#e0d4bc', K: '#3f5c7a', D: '#5c4028', M: '#e0bb54', B: '#544433' }

const WELL = [
  '................',
  '.....KKKKKK.....',
  '....KKKKKKKK....',
  '.......KK.......',
  '.......KK.......',
  '..SSSSSSSSSSSS..',
  '..SLSSSSSSSSLS..',
  '..SSWWWWWWWWSS..',
  '..SSWWWWWWWWSS..',
  '..SSWWWWWWWWSS..',
  '..SLSSSSSSSSLS..',
  '..SSSSSSSSSSSS..',
  '...SSSSSSSSSS...',
  '................'
]

const WELL_PAL = { K: '#6b4a2c', S: '#8d94a3', L: '#b9c0ce', W: '#2a6ba0' }

const LAMP = [
  '................',
  '......YYYY......',
  '.....YOOOOY.....',
  '.....YOOOOY.....',
  '......YYYY......',
  '.......KK.......',
  '.......KK.......',
  '.......KK.......',
  '.......KK.......',
  '.......KK.......',
  '.......KK.......',
  '......KKKK......',
  '.....KKKKKK.....'
]

const LAMP_PAL = { Y: '#ffdb6b', O: '#f5992f', K: '#4a4a52' }

const STALL = [
  '................',
  '.RRRRRRRRRRRRRR.',
  '.RWRWRWRWRWRWRR.',
  '.RRRRRRRRRRRRRR.',
  '..K..........K..',
  '..K..........K..',
  '..K..........K..',
  '..KWWWWWWWWWWK..',
  '..KWMMWMMWMMWK..',
  '..KWWWWWWWWWWK..',
  '..K..........K..',
  '..K..........K..',
  '..KKKKKKKKKKKK..'
]

const STALL_PAL = { R: '#c2542f', W: '#e8dcc8', K: '#7a5230', M: '#7bc25a' }

const FENCE = [
  '................',
  '................',
  '................',
  '..K..........K..',
  '..K..........K..',
  '.KKKKKKKKKKKKKK.',
  '..K..........K..',
  '..K..........K..',
  '.KKKKKKKKKKKKKK.',
  '..K..........K..',
  '..K..........K..',
  '..K..........K..'
]

const FENCE_PAL = { K: '#7a5230' }

const CAMPFIRE_A = [
  '................',
  '................',
  '.......Y........',
  '......YOY.......',
  '.....YOOOY......',
  '.....YOROY......',
  '....WYOOOYW.....',
  '...WWWYYYWWW....',
  '..WWKWWWWWKWW...',
  '....KKKKKKK.....'
]

const CAMPFIRE_B = [
  '................',
  '................',
  '................',
  '.......Y........',
  '......YOY.......',
  '.....YORY.......',
  '....WYOOYW......',
  '...WWWYYWWW.....',
  '..WWKWWWWWKWW...',
  '....KKKKKKK.....'
]

const FIRE_PAL = { Y: '#ffdb6b', O: '#f5992f', R: '#e8503a', W: '#6b4a2c', K: '#3d2a18' }

const WALL = [
  'KKKKKKKKKKKKKKKK',
  'KWWWWWWWWWWWWWWK',
  'KWWNWWWWWWNWWWWK',
  'KWWWWWWWWWWWWWWK',
  'KKKKKKKKKKKKKKKK',
  'KWWWWWWNWWWWWWWK',
  'KWWWWWWWWWWWWWWK',
  'KWWWWWWWWWNWWWWK',
  'KKKKKKKKKKKKKKKK',
  'KWWNWWWWWWWWWWWK',
  'KWWWWWWWWWWWWWWK',
  'KWWWWWWWWWWNWWWK',
  'KKKKKKKKKKKKKKKK',
  'KWWWWWWWWWWWWWWK',
  'KWWWWWNWWWWWWWWK',
  'KKKKKKKKKKKKKKKK'
]

const WALL_PAL = { W: '#8a6236', N: '#6b4a28', K: '#4a331b' }

const CHEST = [
  '................',
  '................',
  '..KKKKKKKKKKK...',
  '.KWWWWWWWWWWWK..',
  '.KWWWWWWWWWWWK..',
  '.KKKKKMMKKKKKK..',
  '.KWWWWMMWWWWWK..',
  '.KWWWWWWWWWWWK..',
  '.KWWWWWWWWWWWK..',
  '..KKKKKKKKKKK...'
]

const CHEST_PAL = { W: '#a5723d', K: '#513418', M: '#e0bb54' }

/* ------------------------------------------------------------------ */
/* Icones d'objets (12x12)                                             */
/* ------------------------------------------------------------------ */

const ICONS = {
  wood: [
    '............',
    '............',
    '..KKKKKKKK..',
    '.KWWWWWWWWK.',
    '.KWOWWOWWWK.',
    '.KWWWWWWWWK.',
    '..KKKKKKKK..',
    '...KKKKKK...',
    '..KWWWWWWK..',
    '..KWOWWOWK..',
    '..KKKKKKKK..',
    '............'
  ],
  stone: [
    '............',
    '............',
    '....GGGG....',
    '...GLGGGG...',
    '..GGGGGGGG..',
    '..GGGGGGGG..',
    '.GGGGGGGGGG.',
    '.GGDGGGGDGG.',
    '..DDDDDDDD..',
    '............',
    '............',
    '............'
  ],
  fiber: [
    '............',
    '...V.V..V...',
    '..V..V.V.V..',
    '..V.V..V.V..',
    '...VVVVVV...',
    '..BBBBBBBB..',
    '...VVVVVV...',
    '..V.V..V.V..',
    '..V..V.V.V..',
    '...V.V..V...',
    '............',
    '............'
  ],
  flint: [
    '............',
    '............',
    '.....FF.....',
    '....FFFF....',
    '...FFFFFF...',
    '..FFFFFFFF..',
    '..FFFFFFDD..',
    '...FFFDDD...',
    '....DDDD....',
    '............',
    '............',
    '............'
  ],
  berry: [
    '............',
    '.....V......',
    '....VV......',
    '...RRR.RRR..',
    '..RRRRRRRRR.',
    '..RRRRRRRRR.',
    '..DRRRDRRRD.',
    '...DDD.DDD..',
    '............',
    '............',
    '............',
    '............'
  ],
  meat: [
    '............',
    '.....KK.....',
    '....KKKK....',
    '...MMMMMM...',
    '..MMMMMMMM..',
    '.MMMPMMPMMM.',
    '.MMMMMMMMMM.',
    '..MMMMMMMM..',
    '...MMMMMM...',
    '....DDDD....',
    '............',
    '............'
  ],
  cooked: [
    '............',
    '.....KK.....',
    '....KKKK....',
    '...BBBBBB...',
    '..BBBBBBBB..',
    '.BBBYBBYBBB.',
    '.BBBBBBBBBB.',
    '..BBBBBBBB..',
    '...BBBBBB...',
    '....DDDD....',
    '............',
    '............'
  ],
  axe: [
    '............',
    '.....GGGG...',
    '....GLLLGG..',
    '...GGLLLLG..',
    '..GGGGLLLG..',
    '...KKGGGG...',
    '..KK........',
    '.KK.........',
    'KK..........',
    'K...........',
    '............',
    '............'
  ],
  pick: [
    '............',
    '..GG....GG..',
    '.GLLGGGGLLG.',
    '..GGLLLLGG..',
    '....GKKG....',
    '.....KK.....',
    '.....KK.....',
    '....KK......',
    '....KK......',
    '............',
    '............',
    '............'
  ],
  sword: [
    '............',
    '.........LL.',
    '........LLH.',
    '.......LLH..',
    '......LLH...',
    '.....LLH....',
    '....LLH.....',
    '..MMMM......',
    '..KMM.......',
    '.KK.........',
    'KK..........',
    '............'
  ],
  torch: [
    '............',
    '.....Y......',
    '....YOY.....',
    '....YRY.....',
    '....YOY.....',
    '.....K......',
    '.....K......',
    '....K.......',
    '....K.......',
    '...K........',
    '............',
    '............'
  ],
  campfire: [
    '............',
    '.....Y......',
    '....YOY.....',
    '...YORYY....',
    '...YOOOY....',
    '..KYYOYYK...',
    '.KKKYYYKKK..',
    '..K.....K...',
    '............',
    '............',
    '............',
    '............'
  ],
  wall: [
    '............',
    '..KKKKKKKK..',
    '..KWWWWWWK..',
    '..KKKKKKKK..',
    '..KWWWWWWK..',
    '..KKKKKKKK..',
    '..KWWWWWWK..',
    '..KKKKKKKK..',
    '..KWWWWWWK..',
    '..KKKKKKKK..',
    '............',
    '............'
  ],
  chest: [
    '............',
    '............',
    '..KKKKKKKK..',
    '.KWWWWWWWWK.',
    '.KKKKMMKKKK.',
    '.KWWWMMWWWK.',
    '.KWWWWWWWWK.',
    '..KKKKKKKK..',
    '............',
    '............',
    '............',
    '............'
  ],
  mushroom: [
    '............',
    '............',
    '....RRRR....',
    '...RWRRRR...',
    '..RRRRRWRR..',
    '..RRWRRRRR..',
    '...WWWWWW...',
    '....WWWW....',
    '....WWWW....',
    '............',
    '............',
    '............'
  ],
  iron_ore: [
    '............',
    '............',
    '....GGGG....',
    '...GIGGGG...',
    '..GGGGIGGG..',
    '..GIGGGGGG..',
    '.GGGGGIGGGG.',
    '.GGIGGGGDGG.',
    '..DDDDDDDD..',
    '............',
    '............',
    '............'
  ],
  iron: [
    '............',
    '............',
    '............',
    '...LLLLLL...',
    '..LGGGGGGL..',
    '.LGGGGGGGGL.',
    '.GGGGGGGGGG.',
    '.GDDDDDDDDG.',
    '..DDDDDDDD..',
    '............',
    '............',
    '............'
  ],
  hide: [
    '............',
    '...B....B...',
    '..BBB..BBB..',
    '.BBBBBBBBBB.',
    'BBBBBBBBBBBB',
    'BBBBWWBBBBBB',
    'BBBBBBBBBBBB',
    '.BBBBBBBBBB.',
    '..BB....BB..',
    '...B....B...',
    '............',
    '............'
  ],
  rope: [
    '............',
    '...KKKKKK...',
    '..K.K.K.K.K.',
    '..KKKKKKKKK.',
    '..K.K.K.K.K.',
    '..KKKKKKKKK.',
    '..K.K.K.K.K.',
    '..KKKKKKKKK.',
    '...KKKKKK...',
    '............',
    '............',
    '............'
  ],
  bed: [
    '............',
    '............',
    '..KKKKKKKK..',
    '..KWWWWWWK..',
    '..KWRRRRWK..',
    '..KWWWWWWK..',
    '..KLLWWWWK..',
    '..KKKKKKKK..',
    '............',
    '............',
    '............',
    '............'
  ],
  vest: [
    '............',
    '..BB....BB..',
    '.BBBB..BBBB.',
    '.BBBBBBBBBB.',
    '.BBKBBBBKBB.',
    '.BBBBBBBBBB.',
    '.BBBBBBBBBB.',
    '.BBBBBBBBBB.',
    '..BBBBBBBB..',
    '..BBBBBBBB..',
    '............',
    '............'
  ],
  bandage: [
    '............',
    '..WWWW......',
    '.WWWWWW.....',
    '.WWWRRWW....',
    '..WWRRWWW...',
    '...WWWWWWW..',
    '....WWRRWW..',
    '.....WWRRW..',
    '......WWWW..',
    '............',
    '............',
    '............'
  ]
}

const ICON_PAL = {
  W: '#e8dcc8',
  K: '#4a331b',
  O: '#f5992f',
  R: '#e8503a',
  L: '#c9d2e0',
  D: '#4c5364',
  V: '#7fae4a',
  M: '#b8462f',
  B: '#8b5230',
  Y: '#ffdb6b',
  P: '#e78b7a',
  F: '#6e7887'
}

const ITEM_ICON_PAL = { ...ICON_PAL, R: '#d0453f', G: '#8d94a3', H: '#5b6272', I: '#c98a4a' }
const IRON_TOOL_PAL = { ...ITEM_ICON_PAL, G: '#93a9c6', L: '#dce7f5', H: '#5a6b85' }

/* ------------------------------------------------------------------ */
/* Terrain : atlas genere avec du bruit                                */
/* ------------------------------------------------------------------ */

const TILE_STYLE = {
  [T.DEEP]:  { base: '#173a63', a: '#12305a', b: '#20497a', density: 0.10 },
  [T.WATER]: { base: '#2a6ba0', a: '#245f92', b: '#3c85b8', density: 0.12 },
  [T.SAND]:  { base: '#d9c48b', a: '#cbb479', b: '#e6d5a3', density: 0.16 },
  [T.GRASS]: { base: '#4f8f45', a: '#437f3b', b: '#5da052', density: 0.22 },
  [T.DRY]:   { base: '#9d9a58', a: '#8e8b4d', b: '#b0ad69', density: 0.18 },
  [T.ROCK]:  { base: '#6e7484', a: '#616776', b: '#828a9b', density: 0.20 },
  [T.SNOW]:  { base: '#e2eaf2', a: '#d2dce8', b: '#f4f9ff', density: 0.10 }
}

export const VARIANTS = 4

function paintTile(g, ox, oy, type, variant) {
  const st = TILE_STYLE[type]
  g.fillStyle = st.base
  g.fillRect(ox, oy, TILE, TILE)
  const seed = (type * 7919 + variant * 104729) | 0
  for (let y = 0; y < TILE; y++) {
    for (let x = 0; x < TILE; x++) {
      const h = hash2(x, y, seed)
      if (h < st.density) {
        g.fillStyle = st.a
        g.fillRect(ox + x, oy + y, 1, 1)
      } else if (h > 1 - st.density * 0.7) {
        g.fillStyle = st.b
        g.fillRect(ox + x, oy + y, 1, 1)
      }
    }
  }
  if (type === T.GRASS || type === T.DRY) {
    g.fillStyle = st.b
    for (let i = 0; i < 5; i++) {
      const x = ((hash2(i, variant, seed) * TILE) | 0)
      const y = ((hash2(i + 40, variant, seed) * TILE) | 0)
      g.fillRect(ox + x, oy + y, 1, 2)
    }
  }
  if (type === T.WATER || type === T.DEEP) {
    g.fillStyle = st.b
    for (let i = 0; i < 3; i++) {
      const x = ((hash2(i + 9, variant, seed) * (TILE - 6)) | 0)
      const y = ((hash2(i + 77, variant, seed) * TILE) | 0)
      g.fillRect(ox + x, oy + y, 5, 1)
    }
  }
  if (type === T.ROCK) {
    g.fillStyle = st.a
    const x = ((hash2(3, variant, seed) * (TILE - 8)) | 0)
    const y = ((hash2(8, variant, seed) * (TILE - 4)) | 0)
    g.fillRect(ox + x, oy + y, 7, 1)
    g.fillRect(ox + x + 2, oy + y + 2, 4, 1)
  }
}

/* ------------------------------------------------------------------ */
/* Construction de la banque d'assets                                  */
/* ------------------------------------------------------------------ */


export const assets = {
  tiles: null,
  players: new Map(),
  mobs: {},
  props: {},
  icons: {},
  shadow: null
}

function buildShadow() {
  const c = document.createElement('canvas')
  c.width = 16
  c.height = 8
  const g = c.getContext('2d')
  g.fillStyle = 'rgba(0,0,0,0.28)'
  g.beginPath()
  g.ellipse(8, 4, 6, 3, 0, 0, Math.PI * 2)
  g.fill()
  return c
}

export function buildPlayerSet(look) {
  const L = normalizeLook(look)
  const key = lookKey(L)
  const cached = assets.players.get(key)
  if (cached) return cached

  const pal = bodyPalette(L)
  const hairCol = HAIR_COLORS[L.hairColor]
  const hairPal = { H: hairCol }
  const beardPal = { D: shade(hairCol, -0.08), M: shade(SKINS[L.skin], -0.22) }
  const glassPal = { G: '#2b3242', L: '#9fd8e8' }
  const style = HAIRSTYLES[L.hair]

  const compose = (rows, dir) => {
    const c = pixels(rows, pal)
    const g = c.getContext('2d')
    if (style[dir] && style[dir].length) g.drawImage(pixels(style[dir], hairPal), 0, 0)
    if (L.beard && BEARD[dir].length) g.drawImage(pixels(BEARD[dir], beardPal), 0, 0)
    if (L.glasses && GLASSES[dir].length) g.drawImage(pixels(GLASSES[dir], glassPal), 0, 0)
    return c
  }

  const set = {
    down: [compose(BODY_DOWN, 'down'), compose(BODY_DOWN_2, 'down')],
    up: [compose(BODY_UP, 'up'), compose(BODY_UP_2, 'up')],
    side: [compose(BODY_SIDE, 'side'), compose(BODY_SIDE_2, 'side')]
  }

  // le cache suit les joueurs croises : on le borne
  if (assets.players.size > 80) assets.players.clear()
  assets.players.set(key, set)
  return set
}

export function buildAssets() {
  const atlas = document.createElement('canvas')
  atlas.width = TILE * VARIANTS
  atlas.height = TILE * 7
  const g = atlas.getContext('2d')
  for (let t = 0; t < 7; t++) {
    for (let v = 0; v < VARIANTS; v++) paintTile(g, v * TILE, t * TILE, t, v)
  }
  assets.tiles = atlas

  const huskPal = { S: MOB_SKIN, A: MOB_SKIN, E: '#d8452f', M: '#3f5233', C: '#4e5b3a', P: '#3a4230', B: '#241f2e' }
  const huskHair = { H: '#2f3a24' }
  const husk = (rows, dir) => {
    const c = pixels(rows, huskPal)
    c.getContext('2d').drawImage(pixels(HAIRSTYLES[2][dir], huskHair), 0, 0)
    return c
  }
  assets.mobs.husk = {
    down: [husk(BODY_DOWN, 'down'), husk(BODY_DOWN_2, 'down')],
    up: [husk(BODY_UP, 'up'), husk(BODY_UP_2, 'up')],
    side: [husk(BODY_SIDE, 'side'), husk(BODY_SIDE_2, 'side')]
  }
  const slime = [pixels(SLIME_A, SLIME_PAL), pixels(SLIME_B, SLIME_PAL)]
  assets.mobs.slime = { down: slime, up: slime, side: slime }

  assets.props.tree = [pixels(TREE, TREE_PAL), pixels(TREE, TREE_PAL_2), pixels(TREE, TREE_PAL_3)]
  assets.props.pine = pixels(TREE, PINE_PAL)
  assets.props.rock = pixels(ROCK, ROCK_PAL)
  assets.props.bush = pixels(BUSH, BUSH_PAL)
  assets.props.cactus = pixels(CACTUS, CACTUS_PAL)
  assets.props.flint = pixels(FLINT, FLINT_PAL)
  assets.props.campfire = [pixels(CAMPFIRE_A, FIRE_PAL), pixels(CAMPFIRE_B, FIRE_PAL)]
  assets.props.wall = pixels(WALL, WALL_PAL)
  assets.props.chest = pixels(CHEST, CHEST_PAL)
  assets.props.mushroom = pixels(MUSHROOM, MUSHROOM_PAL)
  assets.props.reed = pixels(REED, REED_PAL)
  assets.props.ironore = pixels(IRONORE, IRONORE_PAL)
  assets.props.bed = pixels(BED, BED_PAL)
  assets.props.hut = [pixels(HUT, HUT_PAL), pixels(HUT, HUT_PAL_2), pixels(HUT, HUT_PAL_3)]
  assets.props.well = pixels(WELL, WELL_PAL)
  assets.props.lamp = pixels(LAMP, LAMP_PAL)
  assets.props.stall = pixels(STALL, STALL_PAL)
  assets.props.fence = pixels(FENCE, FENCE_PAL)

  const wolf = [pixels(WOLF_A, WOLF_PAL), pixels(WOLF_B, WOLF_PAL)]
  assets.mobs.wolf = { down: wolf, up: wolf, side: wolf }
  const boar = [pixels(WOLF_A, BOAR_PAL), pixels(WOLF_B, BOAR_PAL)]
  assets.mobs.boar = { down: boar, up: boar, side: boar }

  for (const [k, rows] of Object.entries(ICONS)) {
    assets.icons[k] = pixels(rows, ITEM_ICON_PAL)
  }
  // les outils en fer reprennent la meme forme, dans une autre teinte
  assets.icons.iron_axe = pixels(ICONS.axe, IRON_TOOL_PAL)
  assets.icons.iron_pick = pixels(ICONS.pick, IRON_TOOL_PAL)
  assets.icons.iron_sword = pixels(ICONS.sword, IRON_TOOL_PAL)

  assets.shadow = buildShadow()
  return assets
}

// Portrait d un personnage, pour les cartes de profil du menu.
export function lookDataUrl(look, scale = 4) {
  const src = buildPlayerSet(look).down[0]
  const c = document.createElement('canvas')
  c.width = src.width * scale
  c.height = src.height * scale
  const g = c.getContext('2d')
  g.imageSmoothingEnabled = false
  g.drawImage(src, 0, 0, c.width, c.height)
  return c.toDataURL()
}

// Sert a afficher une icone dans le DOM (inventaire, artisanat, barre rapide).
export function iconDataUrl(item, scale = 3) {
  const src = assets.icons[item]
  if (!src) return ''
  const c = document.createElement('canvas')
  c.width = src.width * scale
  c.height = src.height * scale
  const g = c.getContext('2d')
  g.imageSmoothingEnabled = false
  g.drawImage(src, 0, 0, c.width, c.height)
  return c.toDataURL()
}
