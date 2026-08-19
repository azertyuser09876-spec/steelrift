import { RECIPES, INV_SIZE, HOTBAR_SIZE, countItem, canCraft, itemName,
  addItem as addItemQty, removeItem as removeItemQty, hasRoom } from '../game/items.js'
const hasRoomFor = (inv, id) => hasRoom(inv, id, 1)
import { iconDataUrl, lookDataUrl } from '../render/sprites.js'
import { STRATEGIES, getStrategy, setStrategy } from '../net/net.js'
import { input } from '../core/input.js'
import { Creator } from './creator.js'
import { profiles, STAT_LABELS, formatDuration } from '../game/profile.js'
import { randomLook } from '../render/look.js'
import { ORDERS, COMPANION_COST, COMPANION_MAX, traderStock } from '../game/npc.js'
import { buyPrice, sellPrice, ITEMS as ALL_ITEMS } from '../game/items.js'

export const el = id => document.getElementById(id)
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]))

const iconCache = new Map()
function icon(id) {
  if (!iconCache.has(id)) iconCache.set(id, iconDataUrl(id, 3))
  return iconCache.get(id)
}

/* ================================================================== */
/* Menus                                                              */
/* ================================================================== */

export class Menu {
  constructor(app) {
    this.app = app
    this.root = el('menu')
    this.watcher = null
    this.profile = app.profile
  }

  show(name, data) {
    this.stopWatcher()
    this.stopCreator()
    this.current = name
    this.root.classList.remove('hidden')
    const fns = {
      home: () => this.home(),
      host: () => this.host(),
      join: () => this.join(data),
      browse: () => this.browse(),
      help: () => this.help(),
      wait: () => this.wait(data),
      profiles: () => this.profileList(),
      creator: () => this.creator(),
      stats: () => this.stats(),
      recap: () => this.recap(data)
    }
    ;(fns[name] || fns.home)()
  }

  hide() {
    this.stopWatcher()
    this.stopCreator()
    this.root.classList.add('hidden')
  }

  stopCreator() {
    if (this.crt) { this.crt.stop(); this.crt = null }
  }

  stopWatcher() {
    if (this.watcher) { this.watcher.stop(); this.watcher = null }
  }

  render(html) {
    this.root.innerHTML = `<div class="card">${html}</div>`
  }

  banner() {
    return `<div class="brand"><h1>Steelrift</h1><p>Survie en monde ouvert</p></div><div class="rule"></div>`
  }

  identity() {
    const p = this.app.profile
    const st = p.stats || { parties: 0, meilleurJour: 0 }
    return `
      <div class="profile-card">
        <img class="avatar" alt="" src="${lookDataUrl(p.look, 4)}" />
        <div class="profile-info">
          <b>${esc(p.name)}</b>
          <small>${st.parties} partie${st.parties > 1 ? 's' : ''} · record ${st.meilleurJour} jour${st.meilleurJour > 1 ? 's' : ''}</small>
        </div>
        <button class="mini" data-go="profiles" title="Changer de profil">&#8942;</button>
      </div>
      <div class="row" style="margin-bottom:12px">
        <button class="grow" data-go="creator">Personnaliser</button>
        <button class="grow" data-go="stats">Statistiques</button>
      </div>`
  }

  bindIdentity() { /* la carte de profil n a pas de champ a lier */ }

  home() {
    this.render(`
      ${this.banner()}
      ${this.identity()}
      <div class="rule"></div>
      <button class="primary" data-go="solo">Jouer hors-ligne <span class="k"></span></button>
      <button data-go="host">Creer une partie <span class="k">multijoueur</span></button>
      <button data-go="join">Rejoindre avec un code <span class="k">5 lettres</span></button>
      <button data-go="browse">Parties publiques <span class="k">liste</span></button>
      <button data-go="help">Commandes <span class="k">?</span></button>
      <div class="rule"></div>
      <div class="row">
        <span class="eyebrow" style="margin:0">Relais</span>
        <select id="strategy" class="grow">
          ${STRATEGIES.map(s => `<option value="${s.id}"${s.id === getStrategy() ? ' selected' : ''}>${s.label}</option>`).join('')}
        </select>
      </div>
      <p class="hint">Le multijoueur est pair-a-pair : personne n heberge de serveur. Si la connexion ne s etablit pas, essayez un autre relais.</p>
    `)
    this.bindIdentity()
    el('strategy').onchange = e => setStrategy(e.target.value)
    this.root.querySelectorAll('[data-go]').forEach(b => {
      b.onclick = () => {
        const go = b.dataset.go
        if (go === 'solo') this.app.startSolo()
        else this.show(go)
      }
    })
  }

  host() {
    this.render(`
      ${this.banner()}
      <div class="eyebrow">Creer une partie</div>
      <label class="field">
        <span class="eyebrow">Nom de la partie</span>
        <input id="gname" maxlength="24" value="${esc(this.profile.name)} — camp" />
      </label>
      <label class="field">
        <span class="eyebrow">Graine du monde (vide = aleatoire)</span>
        <input id="gseed" maxlength="18" placeholder="ex : foret-93" />
      </label>
      <label class="check">
        <input type="checkbox" id="gpub" checked />
        <span>Partie publique<small>Visible par tous dans la liste des parties.</small></span>
      </label>
      <p class="hint">Vous serez l <b>hote</b> : le monde tourne sur votre machine. Les autres joueurs vous rejoignent avec le code affiche en jeu.</p>
      <button class="primary" id="go">Lancer la partie</button>
      <button data-back>Retour</button>
    `)
    el('go').onclick = () => this.app.startHost({
      title: el('gname').value.trim().slice(0, 24) || 'Camp sans nom',
      seed: el('gseed').value.trim(),
      pub: el('gpub').checked
    })
    this.back()
  }

  join(prefill) {
    this.render(`
      ${this.banner()}
      <div class="eyebrow">Rejoindre avec un code</div>
      <input id="code" class="code-input" maxlength="5" autocomplete="off" spellcheck="false" value="${esc(prefill || '')}" placeholder="-----" />
      <div class="status" id="st"></div>
      <button class="primary" id="go">Rejoindre</button>
      <button data-back>Retour</button>
      <p class="hint">Le code est affiche en haut a droite de l ecran de l hote. Un lien <b>?code=XXXXX</b> fonctionne aussi.</p>
    `)
    const inp = el('code')
    inp.focus()
    inp.oninput = () => { inp.value = inp.value.toUpperCase().replace(/[^A-Z0-9]/g, '') }
    inp.onkeydown = e => { if (e.key === 'Enter') el('go').click() }
    el('go').onclick = () => {
      const code = inp.value.trim().toUpperCase()
      if (code.length < 4) { el('st').textContent = 'Entrez le code complet.'; el('st').className = 'status bad'; return }
      this.app.startJoin(code)
    }
    this.back()
  }

  browse() {
    this.render(`
      ${this.banner()}
      <div class="eyebrow">Parties publiques</div>
      <div class="games" id="games"><div class="empty"><span class="dots"><span></span><span></span><span></span></span><br/>Recherche des parties en cours…</div></div>
      <button id="refresh">Actualiser</button>
      <button data-back>Retour</button>
      <p class="hint">Les parties s annoncent entre joueurs, sans serveur central. Comptez quelques secondes avant qu une partie apparaisse.</p>
    `)
    const paint = list => {
      const box = el('games')
      if (!box) return
      if (!list.length) {
        box.innerHTML = `<div class="empty">Aucune partie publique pour l instant.<br/>Creez la votre, ou entrez un code prive.</div>`
        return
      }
      box.innerHTML = list.map(gm => `
        <div class="game" data-code="${esc(gm.code)}">
          <span class="nm">${esc(gm.title || 'Partie')}</span>
          <span class="pc">${gm.players || 1}/${gm.max || 8}</span>
          <span class="cd">${esc(gm.code)}</span>
        </div>`).join('')
      box.querySelectorAll('.game').forEach(row => {
        row.onclick = () => this.app.startJoin(row.dataset.code)
      })
    }
    this.app.watchLobby(paint).then(w => { this.watcher = w })
    el('refresh').onclick = () => this.show('browse')
    this.back()
  }

  help() {
    const line = (k, v) => `<div class="row" style="margin-bottom:6px"><span style="color:var(--amber);min-width:118px">${k}</span><span style="color:var(--dim)">${v}</span></div>`
    this.render(`
      ${this.banner()}
      <div class="eyebrow">Commandes</div>
      ${line('ZQSD / WASD', 'se deplacer')}
      ${line('Maj', 'courir (consomme l energie)')}
      ${line('Clic gauche', 'frapper, recolter, construire')}
      ${line('E', 'boire, alimenter le feu')}
      ${line('1 – 6', 'barre rapide')}
      ${line('I', 'sac')}
      ${line('C', 'etabli')}
      ${line('T', 'discuter')}
      ${line('Echap', 'menu / quitter la partie')}
      <div class="rule"></div>
      <p class="hint">Survivre : mangez des <b>baies</b>, buvez au bord de l eau, taillez du <b>bois</b> et de la <b>pierre</b>, fabriquez une hache puis une pioche. La nuit, les <b>desseches</b> sortent : allumez un feu de camp, il eclaire, rechauffe et permet de griller la viande.</p>
      <button data-back>Retour</button>
    `)
    this.back()
  }

  wait(msg) {
    this.render(`
      ${this.banner()}
      <div class="eyebrow">Connexion</div>
      <p class="hint" style="font-size:13px"><span class="dots"><span></span><span></span><span></span></span> ${esc(msg || 'Etablissement de la liaison…')}</p>
      <div class="status" id="st"></div>
      <button data-back>Annuler</button>
    `)
    this.back()
  }

  /* --- profils ---------------------------------------------------- */

  profileList() {
    const list = profiles.all()
    const active = this.app.profile
    this.render(`
      ${this.banner()}
      <div class="eyebrow">Profils</div>
      <div class="games">
        ${list.map(p => `
          <div class="game profile-row${p.id === active.id ? ' on' : ''}" data-id="${p.id}">
            <img class="avatar sm" alt="" src="${lookDataUrl(p.look, 3)}" />
            <span class="nm">${esc(p.name)}<br/><small class="pc">${p.stats.parties} partie(s) · record ${p.stats.meilleurJour} j</small></span>
            <button class="mini danger" data-del="${p.id}" title="Supprimer">&times;</button>
          </div>`).join('')}
      </div>
      <div class="row" style="margin-bottom:8px">
        <input id="newname" class="grow" maxlength="14" placeholder="Nom du nouveau profil" />
        <button id="add" style="width:auto;white-space:nowrap">Creer</button>
      </div>
      <div class="rule"></div>
      <div class="eyebrow">Transferer un profil</div>
      <p class="hint">Aucun serveur n heberge vos profils. Ce code les deplace entre le navigateur, l application Windows et le telephone.</p>
      <button id="expo">Copier mon code de profil</button>
      <div class="row" style="margin-bottom:8px">
        <input id="impo" class="grow" placeholder="Coller un code SR1.…" />
        <button id="impbtn" style="width:auto">Importer</button>
      </div>
      <div class="status" id="st"></div>
      <button data-back>Retour</button>
    `)

    this.root.querySelectorAll('.profile-row').forEach(row => {
      row.onclick = e => {
        if (e.target.closest('[data-del]')) return
        this.app.switchProfile(row.dataset.id)
        this.show('home')
      }
    })
    this.root.querySelectorAll('[data-del]').forEach(b => {
      b.onclick = () => {
        if (profiles.all().length <= 1) { this.status('Gardez au moins un profil.', true); return }
        profiles.remove(b.dataset.del)
        this.app.reloadProfile()
        this.show('profiles')
      }
    })
    el('add').onclick = () => {
      const n = el('newname').value.trim().slice(0, 14)
      this.app.profile = profiles.create(n || 'Survivant', randomLook())
      this.show('profiles')
    }
    el('expo').onclick = () => {
      const code = profiles.exportCode(this.app.profile)
      navigator.clipboard?.writeText(code)
        .then(() => this.status('Code copie. Collez-le sur l autre appareil.'))
        .catch(() => this.status(code))
    }
    el('impbtn').onclick = () => {
      try {
        this.app.profile = profiles.importCode(el('impo').value)
        this.show('profiles')
      } catch (err) {
        this.status(err.message, true)
      }
    }
    this.back()
  }

  /* --- createur de personnage -------------------------------------- */

  creator() {
    const p = this.app.profile
    this.render(`
      ${this.banner()}
      <label class="field">
        <span class="eyebrow">Nom du survivant</span>
        <input id="pname" maxlength="14" value="${esc(p.name)}" placeholder="Sans nom" />
      </label>
      <div id="crt"></div>
      <div class="rule"></div>
      <button class="primary" data-back>Valider</button>
    `)
    const host = el('crt')
    this.crt = new Creator(this.root, p.look, look => {
      this.app.profile.look = look
      this.app.saveProfile()
    })
    host.innerHTML = this.crt.html()
    this.crt.bind()
    const n = el('pname')
    n.oninput = () => {
      this.app.profile.name = n.value.trim().slice(0, 14) || 'Survivant'
      this.app.saveProfile()
    }
    this.back()
  }

  /* --- statistiques ------------------------------------------------ */

  stats() {
    const p = this.app.profile
    this.render(`
      ${this.banner()}
      <div class="profile-card">
        <img class="avatar" alt="" src="${lookDataUrl(p.look, 4)}" />
        <div class="profile-info"><b>${esc(p.name)}</b><small>Temps de jeu : ${formatDuration(p.stats.secondes)}</small></div>
      </div>
      <table class="stats">
        ${STAT_LABELS.map(([k, label]) =>
          `<tr><td>${label}</td><td>${(p.stats[k] || 0).toLocaleString('fr-FR')}</td></tr>`).join('')}
      </table>
      <div class="rule"></div>
      <button data-back>Retour</button>
    `)
    this.back()
  }

  /* --- resume de fin de partie ------------------------------------- */

  recap(sum) {
    const s = sum || {}
    const line = (l, v) => `<tr><td>${l}</td><td>${v}</td></tr>`
    this.render(`
      <div class="brand"><h1>Partie finie</h1><p>Resume de la session</p></div>
      <div class="rule"></div>
      <table class="stats">
        ${line('Jours survecus', s.jours || 0)}
        ${line('Creatures abattues', s.creatures || 0)}
        ${line('Ressources recoltees', s.recoltes || 0)}
        ${line('Objets fabriques', s.fabrications || 0)}
        ${line('Constructions posees', s.constructions || 0)}
        ${line('Morts', s.morts || 0)}
        ${line('Duree', formatDuration(s.secondes || 0))}
      </table>
      <div class="rule"></div>
      <button class="primary" data-back>Continuer</button>
    `)
    const b = this.root.querySelector('[data-back]')
    if (b) b.onclick = () => this.show('home')
  }

  status(text, bad) {
    const s = el('st')
    if (!s) return
    s.textContent = text
    s.className = 'status' + (bad ? ' bad' : '')
  }

  back() {
    const b = this.root.querySelector('[data-back]')
    if (b) b.onclick = () => {
      this.app.abortConnect()
      if (this.app.game) this.app.pause()
      else this.show('home')
    }
  }
}

/* ================================================================== */
/* HUD                                                                */
/* ================================================================== */

export class Hud {
  constructor(app) {
    this.app = app
    this.root = el('hud')
    this.root.innerHTML = `
      <div class="vitals">
        <div class="vital"><span class="lbl">PV</span><div class="gauge g-hp"><i id="g-hp"></i></div></div>
        <div class="vital"><span class="lbl">FA</span><div class="gauge g-food"><i id="g-food"></i></div></div>
        <div class="vital"><span class="lbl">SO</span><div class="gauge g-water"><i id="g-water"></i></div></div>
        <div class="vital"><span class="lbl">EN</span><div class="gauge g-energy"><i id="g-energy"></i></div></div>
      </div>
      <canvas id="minimap" width="132" height="132" class="hidden"></canvas>
      <div class="topright">
        <div class="chip" id="day">Jour 1</div>
        <div class="chip" id="clock">06:00</div>
        <div class="chip hidden" id="armor"></div>
        <div class="chip hidden" id="weather"></div>
        <div class="chip live hidden" id="codechip"></div>
        <div class="chip hidden" id="peers"></div>
      </div>
      <div id="log"></div>
      <div id="chatwrap" class="hidden"><input id="chatinput" maxlength="120" placeholder="Message… (Entree pour envoyer)" /></div>
      <div id="hotbar"></div>`
    this.hot = el('hotbar')
    this.hot.innerHTML = Array.from({ length: HOTBAR_SIZE }, (_, i) =>
      `<div class="slot" data-i="${i}"><span class="idx">${i + 1}</span></div>`).join('')
    this.hot.onclick = e => {
      const s = e.target.closest('.slot')
      if (s && this.app.game) { this.app.game.me.hot = +s.dataset.i; this.app.game.dirty = true }
    }
    el('codechip').onclick = () => this.app.copyCode()
    this.map = el('minimap')
    this.mapOn = localStorage.getItem('sr_map') !== '0'
    this.map.classList.toggle('hidden', !this.mapOn)
    this.map.onclick = () => this.toggleMap()
    this.lastSig = ''
  }

  toggleMap() {
    this.mapOn = !this.mapOn
    this.map.classList.toggle('hidden', !this.mapOn)
    try { localStorage.setItem('sr_map', this.mapOn ? '1' : '0') } catch (e) { /* ignore */ }
  }

  show() { this.root.classList.remove('hidden') }
  hide() { this.root.classList.add('hidden') }

  setRoom(code, isHost) {
    const chip = el('codechip')
    if (!code) { chip.classList.add('hidden'); el('peers').classList.add('hidden'); return }
    chip.classList.remove('hidden')
    chip.innerHTML = (isHost ? 'CODE ' : 'PARTIE ') + '<b>' + esc(code) + '</b>'
    el('peers').classList.remove('hidden')
  }

  setPeers(n) {
    const p = el('peers')
    p.textContent = n + (n > 1 ? ' survivants' : ' survivant')
  }

  frame(game) {
    const p = game.me
    el('g-hp').style.width = Math.max(0, p.hp) + '%'
    el('g-food').style.width = Math.max(0, p.food) + '%'
    el('g-water').style.width = Math.max(0, p.water) + '%'
    el('g-energy').style.width = Math.max(0, p.energy) + '%'
    el('clock').textContent = game.clockLabel() + (game.darkness() > 0.5 ? ' \u2022 nuit' : '')
    el('day').textContent = 'Jour ' + game.day()
    const weather = el('weather')
    if (game.rain > 0.5) { weather.classList.remove('hidden'); weather.textContent = 'Pluie' }
    else if (game.isHordeNight()) { weather.classList.remove('hidden'); weather.textContent = 'HORDE' }
    else weather.classList.add('hidden')

    const prot = Math.round((1 - game.armorFactor()) * 100)
    const armor = el('armor')
    if (prot > 0) { armor.classList.remove('hidden'); armor.textContent = 'Armure ' + prot + '%' }
    else armor.classList.add('hidden')

    const sig = p.hot + '|' + p.inv.slice(0, HOTBAR_SIZE).map(s => s ? s.id + s.n : '-').join(',')
    if (sig !== this.lastSig) {
      this.lastSig = sig
      const cells = this.hot.children
      for (let i = 0; i < HOTBAR_SIZE; i++) {
        const c = cells[i]
        if (!c) continue
        const s = p.inv[i]
        c.className = 'slot' + (i === p.hot ? ' sel' : '')
        c.innerHTML = `<span class="idx">${i + 1}</span>` +
          (s ? `<img alt="${esc(itemName(s.id))}" src="${icon(s.id)}" />${s.n > 1 ? `<span class="n">${s.n}</span>` : ''}` : '')
      }
    }

    const log = el('log')
    const items = game.messages.concat(game.chat.slice(-3))
    const html = items.map(m => `<div class="${m.kind}">${esc(m.text)}</div>`).join('')
    if (html !== this.lastLog) { log.innerHTML = html; this.lastLog = html }
  }
}

/* ================================================================== */
/* Sac et etabli                                                      */
/* ================================================================== */

export class Sheet {
  constructor(app) {
    this.app = app
    this.root = el('panel')
    this.tab = 'inv'
    this.open = false
  }

  openNpc(kind) {
    this.tab = kind === 'trade' ? 'trade' : kind === 'orders' ? 'orders' : 'talk'
    this.open = true
    this.root.classList.remove('hidden')
    this.paint()
  }

  openChestPanel() {
    this.tab = 'chest'
    this.open = true
    this.root.classList.remove('hidden')
    this.paint()
  }

  toggle(tab) {
    if (this.open && this.tab === tab) return this.close()
    this.sel = null
    this.tab = tab
    this.open = true
    this.root.classList.remove('hidden')
    this.paint()
  }

  close() {
    this.open = false
    this.sel = null
    this.root.classList.add('hidden')
    if (this.app.game) this.app.game.openChest = null
  }

  paint() {
    if (!this.open) return
    const g = this.app.game
    const p = g.me
    const chestKey = g.openChest
    const chest = chestKey ? g.structures.get(chestKey) : null
    if (this.tab === 'chest' && !chest) this.tab = 'inv'

    const npc = g.talking
    if ((this.tab === 'trade' || this.tab === 'talk' || this.tab === 'orders') && !npc) this.tab = 'inv'

    let title, body
    if (this.tab === 'trade') { title = npc.name; body = this.tradeHtml(g, p, npc) }
    else if (this.tab === 'talk') { title = npc.name; body = this.talkHtml(g, p, npc) }
    else if (this.tab === 'orders') { title = npc.name; body = this.ordersHtml(g, p, npc) }
    else if (this.tab === 'chest') { title = 'Coffre'; body = this.chestHtml(g, p, chestKey, chest) }
    else if (this.tab === 'craft') { title = 'Etabli'; body = this.craftHtml(g, p) }
    else { title = 'Sac'; body = this.invHtml(p) }

    this.root.innerHTML = `<div class="sheet">
      <h2>${title}</h2>
      <div class="tabs">
        <button data-t="inv" aria-pressed="${this.tab === 'inv'}">Sac (I)</button>
        <button data-t="craft" aria-pressed="${this.tab === 'craft'}">Etabli (C)</button>
        ${chest ? `<button data-t="chest" aria-pressed="${this.tab === 'chest'}">Coffre</button>` : ''}
        ${npc && this.tab === 'trade' ? '<button data-t="trade" aria-pressed="true">Troc</button>' : ''}
        ${npc && this.tab === 'talk' ? '<button data-t="talk" aria-pressed="true">Parler</button>' : ''}
        ${npc && this.tab === 'orders' ? '<button data-t="orders" aria-pressed="true">Ordres</button>' : ''}
      </div>
      ${body}
      <div class="rule"></div>
      <button data-close>Fermer (Echap)</button>
    </div>`

    this.root.querySelectorAll('[data-t]').forEach(b => { b.onclick = () => this.toggle(b.dataset.t) })
    const closeBtn = this.root.querySelector('[data-close]')
    if (closeBtn) closeBtn.onclick = () => this.close()
    this.root.onclick = e => { if (e.target === this.root) this.close() }

    // Selection puis echange : une seule mecanique, identique au doigt et a
    // la souris. Le clic droit et Maj+clic n existent pas sur mobile.
    this.root.querySelectorAll('[data-i]').forEach(c => {
      c.onclick = () => {
        const i = +c.dataset.i
        if (this.sel === null || this.sel === undefined || this.sel === i) {
          this.sel = g.me.inv[i] ? i : null
        } else {
          const inv = g.me.inv
          const t = inv[i]
          inv[i] = inv[this.sel]
          inv[this.sel] = t
          this.sel = null
          g.dirty = true
        }
        this.paint()
      }
    })
    this.root.querySelectorAll('[data-act]').forEach(b => {
      b.onclick = () => {
        const i = this.sel
        if (i === null || i === undefined) return
        const act = b.dataset.act
        if (act === 'hand') {
          const inv = g.me.inv
          const dst = g.me.hot
          const t = inv[dst]
          inv[dst] = inv[i]
          inv[i] = t
          g.dirty = true
        } else if (act === 'use') g.consumeSlot(i)
        else if (act === 'drop') g.dropSlot(i)
        this.sel = null
        this.paint()
      }
    })
    this.root.querySelectorAll('.recipe:not(.no)').forEach(r => {
      r.onclick = () => { g.craft(r.dataset.r); this.paint() }
    })

    this.root.querySelectorAll('[data-buy]').forEach(b => {
      b.onclick = () => { this.doBuy(g, b.dataset.buy | 0); this.paint() }
    })
    this.root.querySelectorAll('[data-sell]').forEach(b => {
      b.onclick = () => { this.doSell(g, b.dataset.sell); this.paint() }
    })
    this.root.querySelectorAll('[data-order]').forEach(b => {
      b.onclick = () => {
        g.request('order', { id: g.talking.id, mode: b.dataset.order, hx: Math.round(g.me.x), hy: Math.round(g.me.y) })
        g.talking.mode = b.dataset.order
        g.log(g.talking.name + ' : ' + b.textContent.trim(), 'good')
        this.paint()
      }
    })
    const rec = this.root.querySelector('[data-recruit]')
    if (rec) rec.onclick = () => { this.doRecruit(g); this.close() }

    this.root.querySelectorAll('[data-take]').forEach(c => {
      c.onclick = () => {
        g.request('chesttake', { key: g.openChest, slot: +c.dataset.take })
        setTimeout(() => this.paint(), 120)
      }
    })
    this.root.querySelectorAll('[data-put]').forEach(c => {
      c.onclick = () => {
        const i = +c.dataset.put
        const slot = g.me.inv[i]
        if (!slot) return
        g.request('chestput', { key: g.openChest, item: slot.id, n: slot.n })
        g.me.inv[i] = null
        g.dirty = true
        setTimeout(() => this.paint(), 120)
      }
    })
  }

  /* --- commerce ------------------------------------------------- */

  stockOf(g, npc) {
    if (!this.stock) this.stock = new Map()
    let st = this.stock.get(npc.id)
    if (!st) {
      st = traderStock(g.seed, npc.vid, npc.idx)
      this.stock.set(npc.id, st)
    }
    return st
  }

  doBuy(g, i) {
    const npc = g.talking
    const st = this.stockOf(g, npc)
    const offer = st[i]
    if (!offer || offer.qty <= 0) return
    const cost = buyPrice(offer.id)
    if (countItem(g.me.inv, 'coin') < cost) { g.log('Pas assez de pieces.', 'warn'); return }
    if (!hasRoomFor(g.me.inv, offer.id)) { g.log('Inventaire plein.', 'warn'); return }
    removeItemQty(g.me.inv, 'coin', cost)
    addItemQty(g.me.inv, offer.id, 1)
    offer.qty--
    g.dirty = true
    g.log('Achete : ' + itemName(offer.id) + ' (' + cost + ' pieces)', 'good')
  }

  doSell(g, id) {
    if (countItem(g.me.inv, id) <= 0) return
    const gain = sellPrice(id)
    removeItemQty(g.me.inv, id, 1)
    addItemQty(g.me.inv, 'coin', gain)
    g.dirty = true
    g.log('Vendu : ' + itemName(id) + ' (+' + gain + ' pieces)', 'good')
  }

  doRecruit(g) {
    const npc = g.talking
    let owned = 0
    for (const n of g.npcs.values()) if (n.kind === 'comp' && n.owner === g.myId) owned++
    if (owned >= COMPANION_MAX) { g.log('Vous avez deja ' + COMPANION_MAX + ' compagnons.', 'warn'); return }
    if (countItem(g.me.inv, 'coin') < COMPANION_COST) { g.log('Il faut ' + COMPANION_COST + ' pieces.', 'warn'); return }
    removeItemQty(g.me.inv, 'coin', COMPANION_COST)
    g.request('recruit', { id: npc.id })
    g.dirty = true
    g.log(npc.name + ' se joint a vous.', 'good')
  }

  tradeHtml(g, p, npc) {
    const st = this.stockOf(g, npc)
    const purse = countItem(p.inv, 'coin')
    const sellables = [...new Set(p.inv.filter(Boolean).map(s => s.id))]
      .filter(id => id !== 'coin')
    return `
      <p class="hint">${esc(npc.name)}, ${esc(npc.job)}. Bourse : <b>${purse} pieces</b>.</p>
      <div class="eyebrow">A vendre</div>
      <div>${st.map((o, i) => {
        const cost = buyPrice(o.id)
        const can = o.qty > 0 && purse >= cost
        return `<div class="recipe${can ? '' : ' no'}" ${can ? `data-buy="${i}"` : ''}>
          <img alt="" src="${icon(o.id)}" />
          <span class="t"><b>${esc(itemName(o.id))}</b><small>${o.qty > 0 ? o.qty + ' en stock' : 'epuise'}</small></span>
          <span class="cd">${cost}</span></div>`
      }).join('')}</div>
      <div class="rule"></div>
      <div class="eyebrow">Il vous rachete</div>
      <div>${sellables.length ? sellables.map(id =>
        `<div class="recipe" data-sell="${id}">
          <img alt="" src="${icon(id)}" />
          <span class="t"><b>${esc(itemName(id))}</b><small>vous en avez ${countItem(p.inv, id)}</small></span>
          <span class="cd">+${sellPrice(id)}</span></div>`).join('')
        : '<p class="hint">Rien a lui proposer.</p>'}</div>`
  }

  talkHtml(g, p, npc) {
    const purse = countItem(p.inv, 'coin')
    return `
      <p class="hint" style="font-size:13px">&laquo; ${esc(npc.line)} &raquo;</p>
      <p class="hint">${esc(npc.name)}, ${esc(npc.job)} du village.</p>
      <div class="rule"></div>
      <button ${purse >= COMPANION_COST ? '' : 'disabled'} data-recruit>
        Engager comme compagnon <span class="k">${COMPANION_COST} pieces</span></button>
      <p class="hint">Bourse : ${purse} pieces. Un compagnon vous suit, se bat et
      recolte sur ordre. Trois au maximum.</p>`
  }

  ordersHtml(g, p, npc) {
    return `
      <p class="hint">${esc(npc.name)} attend vos instructions.</p>
      <div>${ORDERS.map(o =>
        `<div class="recipe${npc.mode === o.id ? ' on' : ''}" data-order="${o.id}">
          <span class="t"><b>${esc(o.name)}</b><small>${esc(o.hint)}</small></span>
          ${npc.mode === o.id ? '<span class="cd">actuel</span>' : ''}</div>`).join('')}</div>
      <p class="hint">Les ordres de recolte se font autour de vous : le compagnon
      rapporte son butin a vos pieds.</p>`
  }

  chestHtml(g, p, key, chest) {
    const cell = (s, attr) => `<div class="cell" ${attr} title="${s ? esc(itemName(s.id)) : ''}">
      ${s ? `<img alt="" src="${icon(s.id)}" />${s.n > 1 ? `<span class="n">${s.n}</span>` : ''}` : ''}
    </div>`
    const chestCells = (chest.items || []).map((s, i) => cell(s, `data-take="${i}"`)).join('')
    const invCells = p.inv.map((s, i) => cell(s, s ? `data-put="${i}"` : '')).join('')
    return `<div class="eyebrow">Contenu du coffre — cliquez pour prendre</div>
      <div class="grid">${chestCells}</div>
      <div class="rule"></div>
      <div class="eyebrow">Votre sac — cliquez pour deposer</div>
      <div class="grid">${invCells}</div>
      <p class="hint">Le coffre est partage : tous les joueurs de la partie y ont acces.</p>`
  }

  invHtml(p) {
    const sel = this.sel
    const cells = []
    for (let i = 0; i < INV_SIZE; i++) {
      const s = p.inv[i]
      const cls = 'cell' + (i === sel ? ' sel' : '')
      cells.push(`<div class="${cls}" data-i="${i}" title="${s ? esc(itemName(s.id)) : ''}">
        ${s ? `<img alt="" src="${icon(s.id)}" />${s.n > 1 ? `<span class="n">${s.n}</span>` : ''}` : ''}
        ${i < HOTBAR_SIZE ? `<span class="idx">${i + 1}</span>` : ''}
      </div>`)
    }
    const cur = sel !== null && sel !== undefined ? p.inv[sel] : null
    const def = cur ? ALL_ITEMS[cur.id] : null
    return `<div class="grid">${cells.join('')}</div>
      ${cur ? `
        <div class="actions">
          <button data-act="hand">Mettre en main</button>
          <button data-act="use" ${def && def.eat ? '' : 'disabled'}>Consommer</button>
          <button data-act="drop">Jeter</button>
        </div>
        <p class="hint"><b>${esc(itemName(cur.id))}</b> x${cur.n} selectionne. Touchez une
        autre case pour l y deplacer.</p>`
        : '<p class="hint">Touchez un objet pour le selectionner, puis une case libre pour le deplacer. Les six premieres cases forment la barre rapide.</p>'}`
  }

  craftHtml(g, p) {
    const nearFire = !!g.nearFire(p.x, p.y, 40)
    return `<div>${RECIPES.map(r => {
      const ok = canCraft(p.inv, r) && (!r.fire || nearFire)
      const need = Object.entries(r.need)
        .map(([id, n]) => `${itemName(id)} ${countItem(p.inv, id)}/${n}`).join('  ·  ')
      return `<div class="recipe${ok ? '' : ' no'}" data-r="${r.id}">
        <img alt="" src="${icon(r.out[0])}" />
        <span class="t"><b>${esc(itemName(r.out[0]))}${r.out[1] > 1 ? ' x' + r.out[1] : ''}</b>
        <small>${esc(need)}${r.fire ? '  ·  pres d un feu allume' : ''}</small></span>
      </div>`
    }).join('')}</div>`
  }
}

/* ================================================================== */
/* Commandes tactiles                                                 */
/* ================================================================== */

export function setupTouch(app) {
  const wrap = el('touch')
  wrap.innerHTML = `
    <div id="tzone"></div>
    <div id="stick" class="hidden"><div id="knob"></div></div>
    <div id="aimring" class="hidden"></div>
    <div class="tsmall">
      <button id="t-inv">SAC</button>
      <button id="t-craft">FAB</button>
      <button id="t-menu">ESC</button>
    </div>
    <div class="tbtns">
      <button class="tbtn" id="t-e">E</button>
    </div>`

  const zone = el('tzone')
  const stick = el('stick')
  const knob = el('knob')
  const ring = el('aimring')

  let moveId = null
  let aimId = null
  let origin = { x: 0, y: 0 }
  const RADIUS = 52

  const endMove = () => {
    moveId = null
    input.stick.active = false
    input.stick.x = 0
    input.stick.y = 0
    stick.classList.add('hidden')
    knob.style.transform = ''
  }

  const endAim = () => {
    aimId = null
    input.aim.active = false
    ring.classList.add('hidden')
  }

  const setMove = (cx, cy) => {
    let dx = cx - origin.x
    let dy = cy - origin.y
    const d = Math.hypot(dx, dy)
    if (d > RADIUS) { dx = (dx / d) * RADIUS; dy = (dy / d) * RADIUS }
    knob.style.transform = `translate(${dx}px, ${dy}px)`
    // zone morte : on ne bouge pas pour un simple appui
    const mag = Math.hypot(dx, dy)
    if (mag < 8) { input.stick.x = 0; input.stick.y = 0; return }
    input.stick.x = dx / RADIUS
    input.stick.y = dy / RADIUS
  }

  const setAim = (cx, cy) => {
    input.aim.x = cx
    input.aim.y = cy
    input.aim.active = true
    ring.classList.remove('hidden')
    ring.style.transform = `translate(${cx}px, ${cy}px)`
  }

  const uiOpen = () =>
    !el('panel').classList.contains('hidden') || !el('menu').classList.contains('hidden')

  zone.addEventListener('pointerdown', e => {
    input.touch = true
    if (uiOpen()) return
    zone.setPointerCapture(e.pointerId)
    // moitie gauche : deplacement. Le reste : viser et frapper.
    if (e.clientX < innerWidth * 0.45 && moveId === null) {
      moveId = e.pointerId
      origin = { x: e.clientX, y: e.clientY }
      stick.style.left = e.clientX + 'px'
      stick.style.top = e.clientY + 'px'
      stick.classList.remove('hidden')
      input.stick.active = true
      setMove(e.clientX, e.clientY)
    } else if (aimId === null) {
      aimId = e.pointerId
      input.aim.fresh = true
      setAim(e.clientX, e.clientY)
    }
  })

  zone.addEventListener('pointermove', e => {
    if (e.pointerId === moveId) setMove(e.clientX, e.clientY)
    else if (e.pointerId === aimId) setAim(e.clientX, e.clientY)
  })

  const release = e => {
    if (e.pointerId === moveId) endMove()
    if (e.pointerId === aimId) endAim()
  }
  zone.addEventListener('pointerup', release)
  zone.addEventListener('pointercancel', release)
  addEventListener('blur', () => { endMove(); endAim() })

  el('t-e').onclick = () => {
    if (!app.game) return
    const r = app.game.interact()
    if (r === 'chest') app.sheet.openChestPanel()
    else if (r) app.sheet.openNpc(r)
  }
  el('t-inv').onclick = () => app.sheet.toggle('inv')
  el('t-craft').onclick = () => app.sheet.toggle('craft')
  el('t-menu').onclick = () => app.pause()
}

export function toast(text) {
  const d = document.createElement('div')
  d.className = 'chip'
  d.style.cssText = 'position:fixed;left:50%;top:16px;transform:translateX(-50%);z-index:40'
  d.textContent = text
  document.body.appendChild(d)
  setTimeout(() => d.remove(), 1800)
}
