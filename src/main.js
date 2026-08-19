import './style.css'
import { Game, DAY_LENGTH } from './game/game.js'
import { Renderer } from './render/renderer.js'
import { buildAssets } from './render/sprites.js'
import { initInput, input, updateAxis, endFrame } from './core/input.js'
import { hashSeed, makeCode } from './core/rng.js'
import { openRoom, roomIdFor, startBeacon, watchLobby, loadSavedStrategy } from './net/net.js'
import { Menu, Hud, Sheet, setupTouch, el, toast } from './ui/ui.js'
import { profiles, Session } from './game/profile.js'

const MAX_PLAYERS = 8

class App {
  constructor() {
    buildAssets()
    loadSavedStrategy()
    this.canvas = el('cv')
    this.renderer = new Renderer(this.canvas)
    this.profile = this.loadProfile()
    this.game = null
    this.demo = null
    this.net = null
    this.beacon = null
    this.code = null
    this.isHost = false
    this.hostId = null
    this.aborted = false
    this.chatOpen = false
    this.last = performance.now()

    this.menu = new Menu(this)
    this.hud = new Hud(this)
    this.sheet = new Sheet(this)
    setupTouch(this)

    initInput(this.canvas, (code, e) => this.onKey(code, e))
    addEventListener('resize', () => this.renderer.resize())
    addEventListener('beforeunload', () => this.teardown())

    this.startDemo()
    const url = new URL(location.href)
    const code = (url.searchParams.get('code') || '').toUpperCase()
    this.menu.show(code ? 'join' : 'home', code)

    requestAnimationFrame(t => this.loop(t))
  }

  /* -------------------------------------------------------------- */
  /* Profil                                                          */
  /* -------------------------------------------------------------- */

  loadProfile() {
    return profiles.active()
  }

  saveProfile() {
    profiles.save(this.profile)
  }

  switchProfile(id) {
    this.profile = profiles.setActive(id)
    this.startDemo()
  }

  reloadProfile() {
    this.profile = profiles.active()
  }

  /* -------------------------------------------------------------- */
  /* Fond de menu : un vrai morceau de monde, genere en direct        */
  /* -------------------------------------------------------------- */

  startDemo() {
    const seed = (Math.random() * 0xffffffff) >>> 0
    this.demo = new Game({
      seed, isHost: true, myId: 'demo', name: '', look: this.profile.look, starter: false
    })
    this.demo.me.ghost = true
    this.demo.time = DAY_LENGTH * 0.3
    this.demoT = Math.random() * 1000
  }

  updateDemo(dt) {
    const d = this.demo
    this.demoT += dt * 0.06
    d.time = (d.time + dt * 6) % DAY_LENGTH
    d.worldTime += dt
    d.me.x = d.spawn.x + Math.cos(this.demoT) * 620 + this.demoT * 44
    d.me.y = d.spawn.y + Math.sin(this.demoT * 1.3) * 480
    d.me.moving = false
  }

  /* -------------------------------------------------------------- */
  /* Demarrage des parties                                           */
  /* -------------------------------------------------------------- */

  makeGame(seed, isHost, net, myId) {
    this.session = new Session(this.profile)
    return new Game({
      seed, isHost, net, myId,
      name: this.profile.name,
      look: this.profile.look,
      session: this.session
    })
  }

  enterGame() {
    this.menu.hide()
    this.hud.show()
    this.sheet.close()
    if (input.touch || matchMedia('(pointer: coarse)').matches) {
      input.touch = true
      el('touch').classList.remove('hidden')
    }
    this.hud.setRoom(this.code, this.isHost)
    this.hud.setPeers(this.game.players.size)
    this.renderer.cam.x = this.game.me.x
    this.renderer.cam.y = this.game.me.y
    this.game.log('Bienvenue. Recoltez du bois avant la nuit.', 'good')
  }

  startSolo() {
    this.teardown()
    this.game = null
    const seed = (Math.random() * 0xffffffff) >>> 0
    this.game = this.makeGame(seed, true, null, 'solo')
    this.code = null
    this.isHost = true
    this.enterGame()
  }

  async startHost(opts) {
    this.teardown()
    this.game = null
    this.aborted = false
    this.menu.show('wait', 'Ouverture de la partie…')
    try {
      const code = makeCode(5)
      const net = await openRoom(roomIdFor(code))
      if (this.aborted) { net.leave(); return }
      const seed = opts.seed ? hashSeed(opts.seed) : (Math.random() * 0xffffffff) >>> 0
      this.net = net
      this.code = code
      this.isHost = true
      this.game = this.makeGame(seed, true, net, net.selfId)
      this.title = opts.title
      this.wireHost(net)
      if (opts.pub) {
        this.beacon = await startBeacon(() => ({
          code,
          title: this.title,
          players: this.game ? this.game.players.size : 1,
          max: MAX_PLAYERS
        }))
      }
      this.enterGame()
      this.game.log('Partie ouverte. Code : ' + code, 'good')
    } catch (err) {
      console.error(err)
      this.menu.show('home')
      toast('Impossible d ouvrir la partie. Essayez un autre relais.')
    }
  }

  wireHost(net) {
    net.on('hello', (d, peer) => {
      if (!this.game) return
      if (this.game.players.size >= MAX_PLAYERS) return
      const p = this.game.players.get(peer) || this.game.addPlayer({
        id: peer, name: d.name, look: d.look,
        x: this.game.spawn.x, y: this.game.spawn.y
      })
      p.name = (d.name || 'Survivant').slice(0, 14)
      p.look = d.look || p.look
      net.send('welcome', { ...this.game.welcomePayload(), title: this.title, code: this.code }, peer)
      net.send('hello', { id: peer, name: p.name, look: p.look })
      this.game.log(p.name + ' rejoint le camp.', 'good')
      this.hud.setPeers(this.game.players.size)
    })
    net.on('pin', (d, peer) => this.game && this.game.applyPin(peer, d))
    net.on('act', (d, peer) => this.game && this.game.applyRequest(peer, d.type, d))
    net.on('chat', d => this.pushChat(d))
    net.onLeave(peer => {
      if (!this.game) return
      const p = this.game.players.get(peer)
      if (p) this.game.log(p.name + ' quitte le camp.', 'warn')
      this.game.removePlayer(peer)
      net.send('bye', { id: peer })
      this.hud.setPeers(this.game.players.size)
    })
  }

  async startJoin(code) {
    this.teardown()
    this.game = null
    this.aborted = false
    code = String(code).toUpperCase()
    this.menu.show('wait', 'Recherche de la partie ' + code + '…')
    try {
      const net = await openRoom(roomIdFor(code))
      if (this.aborted) { net.leave(); return }
      this.net = net
      this.code = code
      this.isHost = false

      let done = false
      const hello = () => net.send('hello', { name: this.profile.name, look: this.profile.look })

      net.on('welcome', (w, peer) => {
        if (done || !w || typeof w.seed !== 'number') return
        done = true
        clearTimeout(this.joinTimer)
        this.hostId = peer
        this.game = this.makeGame(w.seed, false, net, net.selfId)
        this.game.applyWelcome(w)
        this.title = w.title
        this.wireClient(net)
        this.enterGame()
        this.game.log('Connecte a la partie ' + code + '.', 'good')
      })

      net.onJoin(() => { if (!done) hello() })
      hello()
      this.helloTimer = setInterval(() => { if (!done) hello() }, 1500)

      this.joinTimer = setTimeout(() => {
        if (done || this.aborted) return
        clearInterval(this.helloTimer)
        this.menu.show('join', code)
        this.menu.status('Aucune partie trouvee avec ce code. Verifiez le code, ou choisissez le meme relais que l hote.', true)
        this.teardown()
      }, 25000)
    } catch (err) {
      console.error(err)
      this.menu.show('join', code)
      this.menu.status('Connexion impossible. Essayez un autre relais.', true)
    }
  }

  wireClient(net) {
    clearInterval(this.helloTimer)
    net.on('snap', s => this.game && this.game.applySnapshot(s))
    net.on('pin', (d, peer) => this.game && this.game.applyPin(peer, d))
    net.on('grant', d => this.game && this.game.grant(d.item, d.n))
    net.on('dmg', d => this.game && this.game.takeDamage(d.dmg))
    net.on('chat', d => this.pushChat(d))
    net.on('bye', d => this.game && this.game.removePlayer(d.id))
    net.on('note', d => this.game && d && this.game.log(String(d.text).slice(0, 90), 'good'))
    net.on('hello', d => {
      if (!this.game || !d || !d.id || d.id === this.game.myId) return
      const p = this.game.players.get(d.id)
      if (p) { p.name = d.name; p.look = d.look }
      else this.game.addPlayer({ id: d.id, name: d.name, look: d.look, x: this.game.spawn.x, y: this.game.spawn.y })
      this.hud.setPeers(this.game.players.size)
    })
    net.onLeave(peer => {
      if (!this.game) return
      if (peer === this.hostId) {
        toast('L hote a quitte la partie.')
        this.quit()
        return
      }
      this.game.removePlayer(peer)
      this.hud.setPeers(this.game.players.size)
    })
  }

  watchLobby(cb) {
    return watchLobby(cb)
  }

  abortConnect() {
    this.aborted = true
    clearTimeout(this.joinTimer)
    clearInterval(this.helloTimer)
    if (!this.game) this.teardown()
  }

  teardown() {
    clearTimeout(this.joinTimer)
    clearInterval(this.helloTimer)
    if (this.beacon) { this.beacon.stop(); this.beacon = null }
    if (this.net) { this.net.leave(); this.net = null }
    this.hostId = null
  }

  quit() {
    const summary = this.session ? this.session.commit() : null
    this.session = null
    this.teardown()
    this.game = null
    this.code = null
    this.hud.hide()
    this.hud.setRoom(null)
    this.sheet.close()
    el('touch').classList.add('hidden')
    el('death').classList.add('hidden')
    this.reloadProfile()
    this.startDemo()
    if (summary && (summary.jours || summary.recoltes || summary.creatures)) {
      this.menu.show('recap', summary)
    } else {
      this.menu.show('home')
    }
  }

  copyCode() {
    if (!this.code) return
    const link = location.origin + location.pathname + '?code=' + this.code
    navigator.clipboard?.writeText(link)
      .then(() => toast('Lien d invitation copie'))
      .catch(() => toast('Code : ' + this.code))
  }

  pushChat(d) {
    if (!this.game || !d) return
    this.game.chat.push({ kind: 'chat', text: (d.name || '?') + ' : ' + String(d.text).slice(0, 120), t: 8 })
    if (this.game.chat.length > 6) this.game.chat.shift()
  }

  /* -------------------------------------------------------------- */
  /* Entrees                                                         */
  /* -------------------------------------------------------------- */

  openChat() {
    if (!this.net) return
    this.chatOpen = true
    input.typing = true
    const w = el('chatwrap')
    w.classList.remove('hidden')
    const i = el('chatinput')
    i.value = ''
    i.focus()
  }

  closeChat(send) {
    const i = el('chatinput')
    const text = i.value.trim()
    this.chatOpen = false
    input.typing = false
    el('chatwrap').classList.add('hidden')
    i.blur()
    if (send && text && this.net) {
      const msg = { name: this.profile.name, text }
      this.net.send('chat', msg)
      this.pushChat(msg)
    }
  }

  pause() {
    if (!this.game) return
    const online = !!this.net
    this.menu.root.classList.remove('hidden')
    this.menu.render(`
      <div class="brand"><h1>Pause</h1><p>${online ? 'Partie en ligne' : 'Partie hors-ligne'}</p></div>
      <div class="rule"></div>
      ${this.code ? `<button id="cp">Copier le lien d invitation <span class="k">${this.code}</span></button>` : ''}
      <button class="primary" id="res">Reprendre</button>
      <button id="cmds">Commandes</button>
      <button id="qt">Quitter la partie</button>
    `)
    el('res').onclick = () => this.menu.hide()
    el('cmds').onclick = () => this.menu.show('help')
    el('qt').onclick = () => this.quit()
    if (el('cp')) el('cp').onclick = () => this.copyCode()
    const back = () => this.menu.hide()
    this.menu.root.querySelectorAll('[data-back]').forEach(b => { b.onclick = back })
  }

  onKey(code, e) {
    if (this.chatOpen) {
      if (code === 'enter') this.closeChat(true)
      if (code === 'escape') this.closeChat(false)
      return
    }
    if (!this.game) return
    const paused = !this.menu.root.classList.contains('hidden')

    if (code === 'escape') {
      if (this.sheet.open) this.sheet.close()
      else if (paused) this.menu.hide()
      else this.pause()
      return
    }
    if (paused) return

    switch (code) {
      case 'keyi': case 'tab': this.sheet.toggle('inv'); break
      case 'keyc': this.sheet.toggle('craft'); break
      case 'keym': this.hud.toggleMap(); break
      case 'keyt': case 'enter': this.openChat(); break
      case 'keye': case 'keyf': {
        const r = this.game.interact()
        if (r === 'chest') this.sheet.openChestPanel()
        else if (r) this.sheet.openNpc(r)
        break
      }
      case 'space': this.attackFacing(); break
      default:
        if (/^digit[1-6]$/.test(code)) {
          this.game.me.hot = +code.slice(5) - 1
          this.game.dirty = true
        }
    }
  }

  attackFacing() {
    const p = this.game.me
    const d = p.dir
    const dx = d === 3 ? 1 : d === 2 ? -1 : 0
    const dy = d === 0 ? 1 : d === 1 ? -1 : 0
    this.game.use(p.x + dx * 20, p.y + dy * 20 - 4)
  }

  /* -------------------------------------------------------------- */
  /* Boucle principale                                               */
  /* -------------------------------------------------------------- */

  loop(now) {
    const dt = Math.min(0.05, (now - this.last) / 1000)
    this.last = now
    const menuOpen = !this.menu.root.classList.contains('hidden')

    if (this.game && !menuOpen) {
      updateAxis()
      const g = this.game
      const panel = this.sheet.open || this.chatOpen
      g.intent = panel
        ? { x: 0, y: 0, sprint: false }
        : { x: input.axis.x, y: input.axis.y, sprint: input.keys.has('shiftleft') || input.keys.has('shiftright') }

      if (input.touch) {
        if (input.aim.active) {
          // on frappe la ou le doigt se pose, comme avec la souris
          g.aim = this.renderer.screenToWorld(input.aim.x, input.aim.y)
          if (!panel) g.use(g.aim.x, g.aim.y)
        } else {
          const p = g.me
          const d = p.dir
          g.aim = { x: p.x + (d === 3 ? 18 : d === 2 ? -18 : 0), y: p.y + (d === 0 ? 18 : d === 1 ? -14 : 0) }
        }
      } else {
        g.aim = this.renderer.screenToWorld(input.mouse.x, input.mouse.y)
        if (!panel && input.mouse.down) g.use(g.aim.x, g.aim.y)
      }

      g.update(dt, g.aim)
      this.renderer.draw(g, dt)
      this.hud.frame(g)
      if (this.hud.mapOn) this.renderer.drawMinimap(g, this.hud.map)
      if (this.sheet.open) {
        this.sheetAcc = (this.sheetAcc || 0) + dt
        if (this.sheetAcc > 0.4 && g.dirty) { this.sheetAcc = 0; g.dirty = false; this.sheet.paint() }
      }
      const dead = el('death')
      if (g.me.dead) {
        dead.classList.remove('hidden')
        el('respawn').textContent = 'Reapparition dans ' + Math.max(0, Math.ceil(g.me.respawn)) + ' s'
      } else dead.classList.add('hidden')

      if (this.beacon) this.hud.setPeers(g.players.size)
    } else {
      this.updateDemo(dt)
      this.renderer.draw(this.demo, dt)
      if (this.game) this.hud.frame(this.game)
    }

    endFrame()
    requestAnimationFrame(t => this.loop(t))
  }
}

const boot = () => { window.__steelrift = new App() }
if (document.readyState === 'loading') addEventListener('DOMContentLoaded', boot)
else boot()
