// Profils locaux.
//
// Pas de serveur, donc pas de compte au sens classique : tout vit dans le
// stockage du navigateur (ou de l application). En echange, un profil peut
// etre exporte sous forme de code et reimporte ailleurs — navigateur, .exe
// ou .apk — ce qui donne la meme portabilite sans rien heberger.

import { normalizeLook, randomLook } from '../render/look.js'

const KEY_LIST = 'sr_profiles'
const KEY_ACTIVE = 'sr_active'
const KEY_LEGACY = 'sr_profile'
const PREFIX = 'SR1.'

const BLANK_STATS = {
  parties: 0,
  jours: 0,
  meilleurJour: 0,
  creatures: 0,
  recoltes: 0,
  fabrications: 0,
  constructions: 0,
  morts: 0,
  secondes: 0
}

const uid = () => 'p' + Date.now().toString(36) + Math.random().toString(36).slice(2, 7)

function read(key, fallback) {
  try {
    const raw = localStorage.getItem(key)
    return raw ? JSON.parse(raw) : fallback
  } catch (e) {
    return fallback
  }
}

function write(key, value) {
  try { localStorage.setItem(key, JSON.stringify(value)) } catch (e) { /* mode prive */ }
}

function sanitize(p) {
  return {
    id: p.id || uid(),
    name: String(p.name || 'Survivant').trim().slice(0, 14) || 'Survivant',
    look: normalizeLook(p.look),
    stats: { ...BLANK_STATS, ...(p.stats || {}) },
    created: p.created || Date.now(),
    updated: p.updated || Date.now()
  }
}

export const profiles = {
  all() {
    let list = read(KEY_LIST, null)

    // reprise de l ancien profil unique
    if (!list) {
      const old = read(KEY_LEGACY, null)
      list = old ? [sanitize({ name: old.name, look: old.look })] : []
      if (list.length) write(KEY_LIST, list)
    }
    if (!Array.isArray(list) || !list.length) {
      const first = sanitize({ name: 'Survivant', look: randomLook() })
      list = [first]
      write(KEY_LIST, list)
      write(KEY_ACTIVE, first.id)
    }
    return list.map(sanitize)
  },

  active() {
    const list = this.all()
    const id = read(KEY_ACTIVE, null)
    return list.find(p => p.id === id) || list[0]
  },

  setActive(id) {
    write(KEY_ACTIVE, id)
    return this.active()
  },

  save(profile) {
    const list = this.all()
    const p = sanitize(profile)
    p.updated = Date.now()
    const i = list.findIndex(x => x.id === p.id)
    if (i >= 0) list[i] = p
    else list.push(p)
    write(KEY_LIST, list)
    return p
  },

  create(name, look) {
    const p = sanitize({ name: name || 'Survivant', look: look || randomLook() })
    const list = this.all()
    list.push(p)
    write(KEY_LIST, list)
    write(KEY_ACTIVE, p.id)
    return p
  },

  remove(id) {
    let list = this.all().filter(p => p.id !== id)
    if (!list.length) list = [sanitize({ name: 'Survivant', look: randomLook() })]
    write(KEY_LIST, list)
    if (read(KEY_ACTIVE, null) === id) write(KEY_ACTIVE, list[0].id)
    return list
  },

  // --- transfert entre appareils -----------------------------------

  exportCode(profile) {
    const p = sanitize(profile)
    const payload = { n: p.name, l: p.look, s: p.stats, c: p.created }
    const json = JSON.stringify(payload)
    const b64 = btoa(unescape(encodeURIComponent(json)))
      .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
    return PREFIX + b64
  },

  importCode(code) {
    const raw = String(code || '').trim()
    if (!raw.startsWith(PREFIX)) throw new Error('Ce code n est pas un profil Steelrift.')
    let b64 = raw.slice(PREFIX.length).replace(/-/g, '+').replace(/_/g, '/')
    while (b64.length % 4) b64 += '='
    let payload
    try {
      payload = JSON.parse(decodeURIComponent(escape(atob(b64))))
    } catch (e) {
      throw new Error('Code illisible ou tronque.')
    }
    const p = sanitize({ name: payload.n, look: payload.l, stats: payload.s, created: payload.c })
    const list = this.all()
    list.push(p)
    write(KEY_LIST, list)
    write(KEY_ACTIVE, p.id)
    return p
  }
}

/* ------------------------------------------------------------------ */
/* Suivi des statistiques d une partie                                 */
/* ------------------------------------------------------------------ */

export class Session {
  constructor(profile) {
    this.profile = profile
    this.start = Date.now()
    this.run = { jours: 0, creatures: 0, recoltes: 0, fabrications: 0, constructions: 0, morts: 0 }
    this.saved = false
  }

  count(key, n = 1) {
    if (this.run[key] === undefined) return
    this.run[key] += n
  }

  setDays(d) {
    this.run.jours = Math.max(this.run.jours, d)
  }

  // Enregistre la partie dans le profil et renvoie le resume affichable.
  commit() {
    if (this.saved) return this.summary
    this.saved = true
    const secondes = Math.round((Date.now() - this.start) / 1000)
    const s = this.profile.stats
    s.parties += 1
    s.jours += this.run.jours
    s.meilleurJour = Math.max(s.meilleurJour, this.run.jours)
    s.creatures += this.run.creatures
    s.recoltes += this.run.recoltes
    s.fabrications += this.run.fabrications
    s.constructions += this.run.constructions
    s.morts += this.run.morts
    s.secondes += secondes
    profiles.save(this.profile)
    this.summary = { ...this.run, secondes }
    return this.summary
  }
}

export function formatDuration(sec) {
  if (!sec) return '0 min'
  const h = Math.floor(sec / 3600)
  const m = Math.round((sec % 3600) / 60)
  if (h && m) return `${h} h ${m} min`
  if (h) return `${h} h`
  return `${m || 1} min`
}

export const STAT_LABELS = [
  ['parties', 'Parties jouees'],
  ['meilleurJour', 'Record de jours survecus'],
  ['jours', 'Jours cumules'],
  ['creatures', 'Creatures abattues'],
  ['recoltes', 'Ressources recoltees'],
  ['fabrications', 'Objets fabriques'],
  ['constructions', 'Constructions posees'],
  ['morts', 'Morts']
]
