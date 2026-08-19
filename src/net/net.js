// Reseau pair-a-pair : aucun serveur de jeu a heberger.
// Un joueur est l hote (il fait autorite sur le monde), les autres se
// connectent a lui en WebRTC. La decouverte passe par des relais publics.
//
// Les parties publiques sont annoncees dans un "salon" : une room partagee
// ou chaque hote diffuse la fiche de sa partie. Toujours zero serveur.

export const APP_ID = 'steelrift-survival-v1'
export const LOBBY_ROOM = 'steelrift-lobby-v1'
export const STRATEGIES = [
  { id: 'nostr', label: 'Nostr (defaut)' },
  { id: 'mqtt', label: 'MQTT' },
  { id: 'torrent', label: 'BitTorrent' }
]

let current = 'nostr'
const cache = new Map()

export function setStrategy(id) {
  current = STRATEGIES.some(s => s.id === id) ? id : 'nostr'
  localStorage.setItem('sr_strategy', current)
}

export function getStrategy() {
  return current
}

export function loadSavedStrategy() {
  const s = localStorage.getItem('sr_strategy')
  if (s) current = s
  return current
}

async function mod(id = current) {
  if (cache.has(id)) return cache.get(id)
  let m
  if (id === 'mqtt') m = await import('trystero/mqtt')
  else if (id === 'torrent') m = await import('trystero/torrent')
  else m = await import('trystero/nostr')
  cache.set(id, m)
  return m
}

export async function mySelfId() {
  return (await mod()).selfId
}

const ACTIONS = ['hello', 'welcome', 'snap', 'pin', 'act', 'grant', 'dmg', 'chat', 'bye', 'note']

export async function openRoom(roomId) {
  const { joinRoom, selfId } = await mod()
  const room = joinRoom({ appId: APP_ID }, roomId)
  const send = {}
  const handlers = {}
  for (const a of ACTIONS) {
    const [tx, rx] = room.makeAction(a)
    send[a] = tx
    rx((data, peer) => {
      const h = handlers[a]
      if (h) h(data, peer)
    })
  }
  return {
    room,
    selfId,
    roomId,
    on(name, fn) { handlers[name] = fn },
    send(name, payload, to) { send[name](payload, to) },
    peers() { return Object.keys(room.getPeers()) },
    onJoin(fn) { room.onPeerJoin(fn) },
    onLeave(fn) { room.onPeerLeave(fn) },
    leave() { try { room.leave() } catch (e) { /* deja ferme */ } }
  }
}

/* ------------------------------------------------------------------ */
/* Salon public                                                        */
/* ------------------------------------------------------------------ */

export async function openLobby() {
  const { joinRoom, selfId } = await mod()
  const room = joinRoom({ appId: APP_ID }, LOBBY_ROOM)
  const [sendAnn, getAnn] = room.makeAction('ann')
  const [sendPing, getPing] = room.makeAction('ping')
  const [sendGone, getGone] = room.makeAction('gone')
  return { room, selfId, sendAnn, getAnn, sendPing, getPing, sendGone, getGone }
}

// Cote hote : annonce la partie toutes les 3 s tant que beacon.stop() n est pas appele.
export async function startBeacon(getInfo) {
  const lb = await openLobby()
  const emit = () => {
    try { lb.sendAnn(getInfo()) } catch (e) { /* pas encore de pair */ }
  }
  lb.getPing(() => emit())
  lb.room.onPeerJoin(() => setTimeout(emit, 350))
  const timer = setInterval(emit, 3000)
  setTimeout(emit, 600)
  return {
    stop() {
      clearInterval(timer)
      try { lb.sendGone({ code: getInfo().code }) } catch (e) { /* ignore */ }
      setTimeout(() => lb.room.leave(), 120)
    }
  }
}

// Cote navigateur : ecoute les annonces et maintient la liste a jour.
export async function watchLobby(onList) {
  const lb = await openLobby()
  const games = new Map()
  const flush = () => {
    const now = Date.now()
    for (const [k, v] of games) if (now - v.seen > 11000) games.delete(k)
    onList([...games.values()].sort((a, b) => b.seen - a.seen))
  }
  lb.getAnn(info => {
    if (!info || !info.code) return
    games.set(info.code, { ...info, seen: Date.now() })
    flush()
  })
  lb.getGone(d => {
    if (d && d.code) { games.delete(d.code); flush() }
  })
  const ask = () => { try { lb.sendPing({ t: Date.now() }) } catch (e) { /* ignore */ } }
  lb.room.onPeerJoin(() => setTimeout(ask, 250))
  setTimeout(ask, 500)
  const timer = setInterval(() => { ask(); flush() }, 4000)
  return {
    stop() {
      clearInterval(timer)
      try { lb.room.leave() } catch (e) { /* ignore */ }
    }
  }
}

export function roomIdFor(code) {
  return 'steelrift-game-' + String(code).toUpperCase()
}
