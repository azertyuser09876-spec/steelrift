<#
    ============================================================
      STEELRIFT - survie 2D en monde ouvert
      Script d'installation + envoi vers GitHub
    ============================================================

    UTILISATION
      1. Creez un depot VIDE sur GitHub (sans README, sans .gitignore).
      2. Placez ce fichier dans un dossier vide.
      3. Ouvrez PowerShell dans ce dossier et lancez :

         powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1 -RepoUrl https://github.com/VOUS/VOTRE-DEPOT.git

      4. Sur GitHub : Settings > Pages > Source = "GitHub Actions".
      5. Onglet Actions > "Build & Deploy" > Run workflow.

    OPTIONS
      -RepoUrl <url>   URL du depot (demandee si absente)
      -Branch  <nom>   branche cible (defaut : main)
      -NoPush          ecrit seulement les fichiers, sans toucher a git
#>

[CmdletBinding()]
param(
    [string]$RepoUrl = '',
    [string]$Branch  = 'main',
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$enc  = New-Object System.Text.UTF8Encoding($false)   # UTF-8 sans BOM
$script:count = 0
$script:bytes = 0

function W {
    param([string]$Rel, [string]$Text)
    $full = Join-Path $root $Rel
    $dir  = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $Text = $Text -replace "`r`n", "`n"
    if (-not $Text.EndsWith("`n")) { $Text = $Text + "`n" }
    [System.IO.File]::WriteAllText($full, $Text, $enc)
    $script:count++
    $script:bytes += $Text.Length
    Write-Host ('  + ' + $Rel.PadRight(30) + ('{0,7:N0}' -f $Text.Length) + ' o') -ForegroundColor DarkGray
}

Write-Host ''
Write-Host '  STEELRIFT' -ForegroundColor Yellow
Write-Host '  Ecriture des fichiers du projet...' -ForegroundColor Gray
Write-Host ''

W '.gitignore' @'
*.log
.DS_Store
.vite/
android/
build/icon.png
dist/
ios/
node_modules/
release/
'@

W '.github/workflows/deploy.yml' @'
name: Build & Deploy

on:
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: read
  pages: write
  id-token: write

concurrency:
  group: pages
  cancel-in-progress: true

jobs:
  build:
    runs-on: ubuntu-latest
    env:
      ELECTRON_SKIP_BINARY_DOWNLOAD: '1'
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: '20'
      - run: npm install --no-audit --no-fund
      - run: npm run build
      - run: npm run assets
      - uses: actions/configure-pages@v5
      - uses: actions/upload-pages-artifact@v3
        with:
          path: dist

  deploy:
    needs: build
    runs-on: ubuntu-latest
    environment:
      name: github-pages
      url: ${{ steps.deployment.outputs.page_url }}
    steps:
      - id: deployment
        uses: actions/deploy-pages@v4
'@

W '.github/workflows/build-apps.yml' @'
name: Build EXE & APK

on:
  workflow_dispatch:
  push:
    tags: ['v*']

permissions:
  contents: write

jobs:
  windows:
    name: Windows (.exe)
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: '22'
      - run: npm install --no-audit --no-fund
      - run: npm run build
      - run: npm run assets
      - run: npx electron-builder --win portable --publish never
        env:
          GH_TOKEN: ${{ github.token }}
      - uses: actions/upload-artifact@v4
        with:
          name: Steelrift-Windows
          path: release/*.exe
          if-no-files-found: error

  android:
    name: Android (.apk)
    runs-on: ubuntu-latest
    env:
      ELECTRON_SKIP_BINARY_DOWNLOAD: '1'
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: '22'
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '21'
      - run: npm install --no-audit --no-fund
      - run: npm run build
      - name: Generer le projet Android
        run: npx cap add android
      - name: Icones du lanceur
        run: npm run assets
      - run: npx cap sync android
      - name: Compiler l APK
        run: |
          cd android
          chmod +x gradlew
          ./gradlew assembleDebug --no-daemon --stacktrace
      - name: Renommer l APK
        run: |
          mkdir -p release
          cp android/app/build/outputs/apk/debug/app-debug.apk release/Steelrift-android.apk
      - uses: actions/upload-artifact@v4
        with:
          name: Steelrift-Android
          path: release/*.apk
          if-no-files-found: error

  release:
    name: Publier la version
    needs: [windows, android]
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/download-artifact@v4
        with:
          path: downloads
      - name: Rassembler les fichiers
        run: |
          mkdir -p out
          find downloads -type f \( -name '*.exe' -o -name '*.apk' \) -exec cp {} out/ \;
          ls -lh out
      - name: Creer la version GitHub
        env:
          GH_TOKEN: ${{ github.token }}
        run: |
          TAG="v1.0.${{ github.run_number }}"
          gh release create "$TAG" out/* \
            --title "Steelrift $TAG" \
            --notes "Jeu de survie 2D en monde ouvert.

          - **Windows** : telechargez le \`.exe\`, aucune installation. Windows SmartScreen affichera un avertissement (executable non signe) : *Informations complementaires* puis *Executer quand meme*.
          - **Android** : telechargez le \`.apk\`, autorisez l installation depuis cette source. Version de debogage, non publiee sur le Play Store.
          - **Navigateur** : jouable directement sur GitHub Pages.

          Le multijoueur est pair-a-pair : creez une partie, partagez le code a 5 lettres." \
            || gh release upload "$TAG" out/* --clobber
'@

W 'README.md' @'
# Steelrift

**Jeu de survie 2D en monde ouvert.** Pixel art, jouable hors-ligne ou à
plusieurs. Aucun serveur de jeu à héberger : le multijoueur est pair-à-pair
(WebRTC), l'un des joueurs fait office d'hôte depuis son appareil.

[![Jouer](https://img.shields.io/badge/Jouer%20maintenant-navigateur-f0a830?style=for-the-badge)](https://azertyuser09876-spec.github.io/steelrift/)
[![Windows](https://img.shields.io/badge/T%C3%A9l%C3%A9charger-Windows%20.exe-4fc7d4?style=for-the-badge&logo=windows)](https://github.com/azertyuser09876-spec/steelrift/releases/latest)
[![Android](https://img.shields.io/badge/T%C3%A9l%C3%A9charger-Android%20.apk-7bc25a?style=for-the-badge&logo=android)](https://github.com/azertyuser09876-spec/steelrift/releases/latest)

---

## Installer

### Navigateur — rien à installer

Ouvrez **[azertyuser09876-spec.github.io/steelrift](https://azertyuser09876-spec.github.io/steelrift/)**.
Fonctionne sur ordinateur comme sur mobile.

### Windows — un seul fichier

1. Ouvrez la page **[Releases](https://github.com/azertyuser09876-spec/steelrift/releases/latest)**.
2. Téléchargez `Steelrift-x.y.z-windows-x64.exe`.
3. Double-cliquez. Aucune installation, aucun dossier créé.

Windows affichera un avertissement SmartScreen, car l'exécutable n'est pas
signé : cliquez sur **Informations complémentaires** puis **Exécuter quand
même**.

### Android — APK

1. Ouvrez la page **[Releases](https://github.com/azertyuser09876-spec/steelrift/releases/latest)** depuis votre téléphone.
2. Téléchargez `Steelrift-android.apk`.
3. À l'ouverture, autorisez l'installation depuis cette source
   (*Paramètres → Applications → Accès spécial → Installer des applis inconnues*).

APK de débogage, signé avec la clé de développement Android : il n'est pas
publié sur le Play Store, mais il s'installe normalement.

### Depuis les sources

```bash
git clone https://github.com/azertyuser09876-spec/steelrift.git
cd steelrift
npm install
npm run dev
```

---

## Jouer

| | |
| --- | --- |
| **Hors-ligne** | Un clic. Pas de réseau, le monde tourne en local. |
| **Créer une partie** | Vous devenez l'hôte. Un code à 5 lettres s'affiche en haut à droite ; cliquez dessus pour copier un lien d'invitation. |
| **Rejoindre** | Avec le code, ou directement via un lien `…/?code=XXXXX`. |
| **Parties publiques** | Les hôtes s'annoncent entre eux dans un salon commun, sans serveur central. |

Un profil créé dans le navigateur se transfère vers l'application Windows ou le
téléphone : **Profils → Copier mon code de profil**, puis collez le code sur
l'autre appareil.

## Commandes

| Touche | Action |
| --- | --- |
| ZQSD / WASD / flèches | se déplacer |
| Maj | courir |
| Clic gauche / Espace | frapper, récolter, construire |
| E | interagir : boire, alimenter le feu, ouvrir un coffre, dormir |
| 1 – 6 | barre rapide |
| I | sac · **C** établi · **M** carte · **T** discuter · **Échap** pause |

**Sur mobile**, tout se joue au doigt : posez le pouce sur la moitié gauche de
l'écran pour faire apparaître un joystick là où vous touchez, et **touchez
n'importe où ailleurs pour frapper à cet endroit** — maintenez pour enchaîner.
Un seul bouton subsiste, `E`, pour interagir.

Dans le sac, touchez un objet pour le sélectionner, puis une autre case pour
l'y déplacer. Trois boutons apparaissent : **Mettre en main**, **Consommer**,
**Jeter**.

## Survivre

Récoltez du **bois**, de la **pierre** et du **silex**, taillez une hache puis
une pioche. Mangez des baies et des champignons, buvez au bord de l'eau.

À la nuit tombée les **desséchés** sortent. Un feu de camp éclaire, réchauffe et
permet de griller la viande. Les **loups** chassent de jour comme de nuit ; les
**sangliers** ne chargent que si on les provoque, mais ils frappent fort — et
leur peau sert à coudre un gilet.

Le **minerai de fer** se trouve dans la roche et dans les gros blocs isolés. Il
se fond près d'un feu et ouvre le palier des outils en fer. Un **lit** définit
votre point de réapparition et permet de passer la nuit quand tout le monde est
couché ; un **coffre** met les réserves en commun.

Il **pleut** environ un tiers du temps : la pluie désaltère à découvert, mais
dévore le bois des feux de camp — abritez-vous sous un arbre ou entre quatre
murs. Et **toutes les cinq nuits**, la horde arrive : deux fois plus de
créatures, presque toutes des desséchés. Vous êtes prévenu au crépuscule.

Les **villages** parsèment le monde : puits, maisons, étals et lampadaires.
Leurs habitants ont un nom, un métier et une réplique ; deux d'entre eux
tiennent un étal et **troquent** contre des pièces. Pour 55 pièces, un
villageois devient **compagnon** — il vous suit, vous défend, et obéit aux
ordres : rester en poste, couper du bois, extraire la pierre, cueillir,
chasser. Trois compagnons au maximum.

Une **minicarte** en bas à droite montre le terrain alentour, les autres
joueurs, les créatures et vos constructions, avec un repère vers votre lit.
Touche `M` ou un clic dessus pour la masquer.

## Personnalisation

Huit teintes de peau, huit coiffures, quatorze couleurs de cheveux, douze hauts,
huit pantalons, six paires de chaussures, barbe et lunettes en option — plus de
deux millions d'apparences. L'aperçu du créateur utilise le moteur de rendu du
jeu : ce que vous voyez est exactement ce qui apparaîtra en partie.

Chaque profil garde ses statistiques : parties jouées, record de jours
survécus, créatures abattues, ressources récoltées, temps de jeu.

## Développement

```bash
npm run dev        # serveur local
npm run build      # génère dist/
npm run assets     # régénère les planches PNG et les icônes
npm run electron   # lance la version bureau
npm run dist:win   # construit le .exe (sous Windows)
npm run android:add && npm run android:apk   # construit l'APK
```

L'onglet **Actions → Build EXE & APK → Run workflow** compile les deux binaires
et publie une release. Le workflow **Build & Deploy** met à jour GitHub Pages à
chaque `push` sur `main`.

## Architecture

```
src/
  core/rng.js         bruit et aléatoire déterministes (monde identique partout)
  core/input.js       clavier, souris, tactile
  world/world.js      biomes et ressources procéduraux
  render/look.js      couches d'apparence des personnages
  render/sprites.js   tout le pixel art, dessiné en code
  render/renderer.js  rendu canvas, tri en profondeur, éclairage nocturne
  game/items.js       objets et recettes
  game/game.js        simulation et synchronisation réseau
  game/profile.js     profils locaux, statistiques, export/import
  net/net.js          WebRTC (Trystero) + salon public
  ui/ui.js            menus, HUD, sac, établi, coffre
  ui/creator.js       créateur de personnage
electron/main.cjs     enveloppe bureau (protocole app://)
scripts/assets.mjs    exporte le pixel art en PNG + génère les icônes
assets/               planches PNG (voir assets/README.md)
```

Le monde n'est jamais transmis : il est régénéré à l'identique à partir de la
graine. Seules les modifications — récoltes, constructions, créatures, objets au
sol, coffres — circulent sur le réseau, soit environ 400 octets par instantané,
douze fois par seconde.

## Assets

Tout le pixel art est produit par le projet : chaque sprite est une carte de
pixels dans `src/render/sprites.js`, les terrains sont texturés par du bruit
déterministe, les icônes sont encodées en PNG par `scripts/assets.mjs`
(encodeur maison, aucune dépendance native).

`npm run assets` exporte le tout dans `assets/` sous forme de planches
éditables. Le jeu, lui, ne charge aucune image : il redessine tout au démarrage,
donc zéro requête et zéro temps de chargement.

![Décors](assets/props@4x.png)
![Objets](assets/items@4x.png)

## Licence

MIT.
'@

W 'index.html' @'
<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover" />
<meta name="theme-color" content="#080c15" />
<meta name="description" content="Steelrift : jeu de survie 2D en monde ouvert, jouable hors-ligne ou en multijoueur pair-a-pair." />
<title>Steelrift — Survie en monde ouvert</title>
</head>
<body>
  <canvas id="cv"></canvas>
  <div id="hud" class="hidden"></div>
  <div id="touch" class="hidden"></div>
  <div id="panel" class="hidden"></div>
  <div id="death" class="hidden"><div>Vous etes mort<small id="respawn"></small></div></div>
  <div id="menu"></div>
  <script type="module" src="/src/main.js"></script>
</body>
</html>
'@

W 'package.json' @'
{
  "name": "steelrift-survival",
  "productName": "Steelrift",
  "version": "1.0.0",
  "private": true,
  "type": "module",
  "main": "electron/main.cjs",
  "author": "Steelrift",
  "description": "Jeu de survie 2D en monde ouvert, solo ou multijoueur pair-a-pair.",
  "scripts": {
    "dev": "vite",
    "build": "vite build",
    "preview": "vite preview --port 4173",
    "electron": "npm run build && electron .",
    "dist:win": "npm run build && npm run assets && electron-builder --win portable --publish never",
    "dist:linux": "npm run build && npm run assets && electron-builder --linux AppImage --publish never",
    "android:add": "npm run build && cap add android",
    "android:apk": "npm run build && cap sync android && cd android && ./gradlew assembleDebug",
    "assets": "node scripts/assets.mjs"
  },
  "devDependencies": {
    "@capacitor/android": "^8.5.0",
    "@capacitor/cli": "^8.5.0",
    "@capacitor/core": "^8.5.0",
    "electron": "^43.4.0",
    "electron-builder": "^26.15.3",
    "trystero": "^0.20.0",
    "vite": "^5.4.0"
  },
  "build": {
    "appId": "com.steelrift.game",
    "productName": "Steelrift",
    "copyright": "Steelrift",
    "asar": true,
    "compression": "maximum",
    "directories": {
      "output": "release",
      "buildResources": "build"
    },
    "files": [
      "dist/**/*",
      "electron/**/*",
      "package.json"
    ],
    "win": {
      "target": [
        {
          "target": "portable",
          "arch": [
            "x64"
          ]
        }
      ],
      "icon": "build/icon.png"
    },
    "portable": {
      "artifactName": "Steelrift-${version}-windows-x64.exe"
    },
    "linux": {
      "target": [
        "AppImage"
      ],
      "category": "Game",
      "icon": "build/icon.png",
      "artifactName": "Steelrift-${version}-linux-x86_64.AppImage"
    }
  }
}
'@

W 'vite.config.js' @'
import { defineConfig } from 'vite'

// base relative : le jeu fonctionne aussi bien sur github.io/<repo>/
// qu'ouvert depuis un simple dossier local.
export default defineConfig({
  base: './',
  build: {
    target: 'es2020',
    outDir: 'dist',
    assetsDir: 'a',
    chunkSizeWarningLimit: 900
  },
  server: { host: true }
})
'@

W 'capacitor.config.json' @'
{
  "appId": "com.steelrift.game",
  "appName": "Steelrift",
  "webDir": "dist",
  "android": {
    "backgroundColor": "#080c15",
    "allowMixedContent": false,
    "webContentsDebuggingEnabled": false
  },
  "server": {
    "androidScheme": "https"
  }
}
'@

W 'electron/main.cjs' @'
// Enveloppe bureau (Windows / Linux / macOS).
//
// Le jeu construit est servi via un protocole "app://" plutot qu en file://,
// car les modules ES et les contextes securises (WebRTC, stockage) sont
// bloques sur file://. C est le schema recommande par Electron.

const { app, BrowserWindow, protocol, net, shell } = require('electron')
const path = require('node:path')
const { pathToFileURL } = require('node:url')

const DIST = path.join(__dirname, '..', 'dist')

protocol.registerSchemesAsPrivileged([{
  scheme: 'app',
  privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true, corsEnabled: true }
}])

let win = null

function createWindow() {
  win = new BrowserWindow({
    width: 1280,
    height: 760,
    minWidth: 800,
    minHeight: 520,
    title: 'Steelrift',
    backgroundColor: '#080c15',
    autoHideMenuBar: true,
    show: false,
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
      backgroundThrottling: false,
      spellcheck: false
    }
  })

  win.setMenuBarVisibility(false)
  win.once('ready-to-show', () => win.show())
  win.loadURL('app://steelrift/index.html')

  // F11 : plein ecran, Ctrl+Maj+I : outils de developpement
  win.webContents.on('before-input-event', (event, i) => {
    if (i.type !== 'keyDown') return
    if (i.key === 'F11') {
      win.setFullScreen(!win.isFullScreen())
      event.preventDefault()
    }
    if (i.control && i.shift && i.key.toLowerCase() === 'i') {
      win.webContents.toggleDevTools()
      event.preventDefault()
    }
  })

  // Les liens externes s ouvrent dans le navigateur, jamais dans le jeu
  win.webContents.setWindowOpenHandler(({ url }) => {
    shell.openExternal(url)
    return { action: 'deny' }
  })

  win.on('closed', () => { win = null })
}

app.whenReady().then(() => {
  protocol.handle('app', request => {
    const { pathname } = new URL(request.url)
    const rel = decodeURIComponent(pathname === '/' ? '/index.html' : pathname)
    const file = path.join(DIST, rel)
    if (!file.startsWith(DIST)) return new Response('Interdit', { status: 403 })
    return net.fetch(pathToFileURL(file).toString())
  })

  createWindow()

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow()
  })
})

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit()
})
'@

W 'scripts/assets.mjs' @'
// Genere tous les assets du projet, en Node, sans dependance native.
//
//   assets/*.png     planches de pixel art (tuiles, personnages, creatures,
//                    decors, objets) exportees depuis le code du jeu lui-meme
//   build/icon.png   icone de l application de bureau
//   android/.../res  icones du lanceur Android (si le projet natif existe)
//
// Les planches sont produites en executant le vrai code de rendu du jeu sur
// un mini-canvas ecrit ici : ce qui est exporte est donc, au pixel pres, ce
// qui s affiche en jeu. Encodeur PNG maison (zlib de Node).

import zlib from 'node:zlib'
import fs from 'node:fs'
import path from 'node:path'
import { pathToFileURL } from 'node:url'

/* ================================================================== */
/* Encodeur PNG                                                       */
/* ================================================================== */

const CRC = (() => {
  const t = new Int32Array(256)
  for (let n = 0; n < 256; n++) {
    let c = n
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1
    t[n] = c
  }
  return t
})()

const crc32 = buf => {
  let c = -1
  for (let i = 0; i < buf.length; i++) c = CRC[(c ^ buf[i]) & 0xff] ^ (c >>> 8)
  return (c ^ -1) >>> 0
}

function chunk(type, data) {
  const len = Buffer.alloc(4)
  len.writeUInt32BE(data.length)
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data])
  const crc = Buffer.alloc(4)
  crc.writeUInt32BE(crc32(body))
  return Buffer.concat([len, body, crc])
}

function encodePNG(w, h, rgba) {
  const stride = w * 4
  const raw = Buffer.alloc((stride + 1) * h)
  for (let y = 0; y < h; y++) {
    raw[y * (stride + 1)] = 0
    rgba.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride)
  }
  const ihdr = Buffer.alloc(13)
  ihdr.writeUInt32BE(w, 0)
  ihdr.writeUInt32BE(h, 4)
  ihdr[8] = 8
  ihdr[9] = 6
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0))
  ])
}

/* ================================================================== */
/* Mini-canvas : juste ce dont le code de rendu du jeu a besoin        */
/* ================================================================== */

function parseColor(s) {
  if (typeof s !== 'string') return [0, 0, 0, 255]
  if (s[0] === '#') {
    const h = s.length === 4
      ? s[1] + s[1] + s[2] + s[2] + s[3] + s[3]
      : s.slice(1)
    return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16), 255]
  }
  const m = s.match(/rgba?\(([^)]+)\)/)
  if (m) {
    const v = m[1].split(',').map(x => parseFloat(x))
    return [v[0] | 0, v[1] | 0, v[2] | 0, Math.round((v[3] ?? 1) * 255)]
  }
  return [0, 0, 0, 255]
}

class Ctx {
  constructor(cv) {
    this.cv = cv
    this.fillStyle = '#000000'
    this.strokeStyle = '#000000'
    this.globalAlpha = 1
    this.imageSmoothingEnabled = false
    this._ellipse = null
  }
  _blend(x, y, c) {
    const cv = this.cv
    if (x < 0 || y < 0 || x >= cv.width || y >= cv.height) return
    const a = (c[3] / 255) * this.globalAlpha
    if (a <= 0) return
    const i = ((y | 0) * cv.width + (x | 0)) * 4
    const d = cv.data
    const da = d[i + 3] / 255
    const oa = a + da * (1 - a)
    for (let k = 0; k < 3; k++) {
      d[i + k] = Math.round((c[k] * a + d[i + k] * da * (1 - a)) / (oa || 1))
    }
    d[i + 3] = Math.round(oa * 255)
  }
  fillRect(x, y, w, h) {
    const c = parseColor(this.fillStyle)
    for (let j = 0; j < Math.round(h); j++) {
      for (let i = 0; i < Math.round(w); i++) this._blend(Math.round(x) + i, Math.round(y) + j, c)
    }
  }
  clearRect(x, y, w, h) {
    for (let j = 0; j < Math.round(h); j++) {
      for (let i = 0; i < Math.round(w); i++) {
        const px = Math.round(x) + i
        const py = Math.round(y) + j
        if (px < 0 || py < 0 || px >= this.cv.width || py >= this.cv.height) continue
        this.cv.data.fill(0, (py * this.cv.width + px) * 4, (py * this.cv.width + px) * 4 + 4)
      }
    }
  }
  beginPath() { this._ellipse = null }
  ellipse(cx, cy, rx, ry) { this._ellipse = [cx, cy, rx, ry] }
  arc(cx, cy, r) { this._ellipse = [cx, cy, r, r] }
  fill() {
    if (!this._ellipse) return
    const [cx, cy, rx, ry] = this._ellipse
    const c = parseColor(this.fillStyle)
    for (let y = Math.floor(cy - ry); y <= Math.ceil(cy + ry); y++) {
      for (let x = Math.floor(cx - rx); x <= Math.ceil(cx + rx); x++) {
        const nx = (x + 0.5 - cx) / rx
        const ny = (y + 0.5 - cy) / ry
        if (nx * nx + ny * ny <= 1) this._blend(x, y, c)
      }
    }
  }
  drawImage(src, sx, sy, sw, sh, dx, dy, dw, dh) {
    if (dx === undefined) { dx = sx; dy = sy; dw = src.width; dh = src.height; sx = 0; sy = 0; sw = src.width; sh = src.height }
    else if (dw === undefined) { dw = sw; dh = sh; sw = src.width; sh = src.height; sx = 0; sy = 0 }
    for (let y = 0; y < Math.round(dh); y++) {
      const py = sy + Math.floor((y * sh) / dh)
      for (let x = 0; x < Math.round(dw); x++) {
        const px = sx + Math.floor((x * sw) / dw)
        if (px < 0 || py < 0 || px >= src.width || py >= src.height) continue
        const i = (py * src.width + px) * 4
        this._blend(Math.round(dx) + x, Math.round(dy) + y,
          [src.data[i], src.data[i + 1], src.data[i + 2], src.data[i + 3]])
      }
    }
  }
  save() {} restore() {} translate() {} scale() {} stroke() {} fillText() {} moveTo() {} lineTo() {}
  createRadialGradient() { return { addColorStop() {} } }
  createLinearGradient() { return { addColorStop() {} } }
}

class Canvas {
  constructor(w = 1, h = 1) { this._w = w; this._h = h; this.data = Buffer.alloc(w * h * 4) }
  get width() { return this._w }
  set width(v) { this._w = v | 0; this.data = Buffer.alloc(this._w * this._h * 4) }
  get height() { return this._h }
  set height(v) { this._h = v | 0; this.data = Buffer.alloc(this._w * this._h * 4) }
  getContext() { return this._ctx || (this._ctx = new Ctx(this)) }
  toDataURL() { return 'data:image/png;base64,' + encodePNG(this._w, this._h, this.data).toString('base64') }
  png() { return encodePNG(this._w, this._h, this.data) }
}

globalThis.document = { createElement: tag => (tag === 'canvas' ? new Canvas() : {}) }

const blank = (w, h) => new Canvas(w, h)

function scaleUp(src, n) {
  const out = new Canvas(src.width * n, src.height * n)
  out.getContext().drawImage(src, 0, 0, src.width, src.height, 0, 0, out.width, out.height)
  return out
}

/* ================================================================== */
/* Planches                                                           */
/* ================================================================== */

const root = process.cwd()
let written = 0

function write(rel, buf) {
  const full = path.join(root, rel)
  fs.mkdirSync(path.dirname(full), { recursive: true })
  fs.writeFileSync(full, buf)
  written++
  console.log('  + ' + rel.padEnd(42) + String(buf.length).padStart(7) + ' o')
}

// Assemble une grille de sprites, exporte en 1x (source) et 4x (lisible).
function sheet(name, cells, cols) {
  const cw = Math.max(...cells.map(c => c.img.width))
  const ch = Math.max(...cells.map(c => c.img.height))
  const rows = Math.ceil(cells.length / cols)
  const out = blank(cw * cols, ch * rows)
  const g = out.getContext()
  cells.forEach((c, i) => {
    const x = (i % cols) * cw + Math.floor((cw - c.img.width) / 2)
    const y = Math.floor(i / cols) * ch + (ch - c.img.height)
    g.drawImage(c.img, x, y)
  })
  write(`assets/${name}.png`, out.png())
  write(`assets/${name}@4x.png`, scaleUp(out, 4).png())
  return { cw, ch, cols, rows, cells: cells.map(c => c.name) }
}

/* ================================================================== */
/* Icone de l application                                             */
/* ================================================================== */

const hex = c => [parseInt(c.slice(1, 3), 16), parseInt(c.slice(3, 5), 16), parseInt(c.slice(5, 7), 16), 255]
const NIGHT = hex('#0b101c')
const EDGE = hex('#2f3f5a')
const RED = hex('#e8503a')
const ORANGE = hex('#f5992f')
const YELLOW = hex('#ffdb6b')
const LOG = hex('#8a6236')
const LOG_D = hex('#5c4022')
const EMBER = hex('#3d2a18')

const FLAME = [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 8, 8, 7, 5]

function drawIcon(background) {
  const S = 32
  const cv = blank(S, S)
  const put = (x, y, c) => cv.getContext()._blend(x, y, c)
  const bar = (x, y, w, c) => { for (let i = 0; i < w; i++) put(x + i, y, c) }

  if (background) {
    for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) put(x, y, NIGHT)
    for (let i = 0; i < S; i++) { put(i, 0, EDGE); put(i, S - 1, EDGE); put(0, i, EDGE); put(S - 1, i, EDGE) }
    for (const [x, y] of [[0, 0], [S - 1, 0], [0, S - 1], [S - 1, S - 1]]) {
      cv.data.fill(0, (y * S + x) * 4, (y * S + x) * 4 + 4)
    }
  }

  FLAME.forEach((hw, i) => {
    const y = 4 + i
    const x0 = 16 - hw
    const x1 = 16 + hw - 1
    for (let x = x0; x <= x1; x++) {
      const d = Math.min(x - x0, x1 - x)
      put(x, y, d < 1 ? RED : d < 3 ? ORANGE : YELLOW)
    }
  })

  bar(5, 24, 22, LOG)
  bar(4, 25, 24, LOG_D)
  bar(6, 26, 20, LOG)
  bar(8, 27, 16, EMBER)
  put(9, 24, LOG_D); put(20, 24, LOG_D); put(13, 26, LOG_D)
  return cv
}

function foreground(size, glyph) {
  const out = blank(size, size)
  const inner = scaleUp(glyph, Math.max(1, Math.round((size * 0.62) / glyph.width)))
  const off = Math.round((size - inner.width) / 2)
  out.getContext().drawImage(inner, off, off)
  return out
}

/* ================================================================== */
/* Execution                                                          */
/* ================================================================== */

const src = pathToFileURL(path.join(root, 'src/render/sprites.js')).href
const { buildAssets, buildPlayerSet, SHIRTS, assets } = await import(src)

console.log('Generation des assets…')
buildAssets()

// --- terrain
const TILE_NAMES = ['eau profonde', 'eau', 'sable', 'prairie', 'steppe', 'roche', 'neige']
write('assets/tileset.png', assets.tiles.png())
write('assets/tileset@4x.png', scaleUp(assets.tiles, 4).png())

// --- personnages : 8 tenues x 6 poses
const chars = []
SHIRTS.forEach((_, i) => {
  const set = buildPlayerSet(i, i % 4, (i * 3) % 5)
  for (const dir of ['down', 'up', 'side']) {
    chars.push({ name: `tenue${i}-${dir}-0`, img: set[dir][0] })
    chars.push({ name: `tenue${i}-${dir}-1`, img: set[dir][1] })
  }
})
sheet('characters', chars, 6)

// --- creatures
const mobs = []
for (const dir of ['down', 'up', 'side']) {
  mobs.push({ name: `desseche-${dir}-0`, img: assets.mobs.husk[dir][0] })
  mobs.push({ name: `desseche-${dir}-1`, img: assets.mobs.husk[dir][1] })
}
mobs.push({ name: 'gluant-0', img: assets.mobs.slime.down[0] })
mobs.push({ name: 'gluant-1', img: assets.mobs.slime.down[1] })
sheet('mobs', mobs, 6)

// --- decors
const props = []
for (const [k, v] of Object.entries(assets.props)) {
  if (Array.isArray(v)) v.forEach((img, i) => props.push({ name: `${k}-${i}`, img }))
  else props.push({ name: k, img: v })
}
sheet('props', props, 5)

// --- objets
sheet('items', Object.entries(assets.icons).map(([name, img]) => ({ name, img })), 5)

// --- icones de l application
const square = drawIcon(true)
const glyph = drawIcon(false)
write('assets/icon.png', scaleUp(square, 8).png())
write('build/icon.png', scaleUp(square, 16).png())

const res = 'android/app/src/main/res'
if (fs.existsSync(path.join(root, res))) {
  const DPI = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
  const FG = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }
  for (const [dpi, size] of Object.entries(DPI)) {
    const out = blank(size, size)
    out.getContext().drawImage(square, 0, 0, 32, 32, 0, 0, size, size)
    write(`${res}/mipmap-${dpi}/ic_launcher.png`, out.png())
    write(`${res}/mipmap-${dpi}/ic_launcher_round.png`, out.png())
    write(`${res}/mipmap-${dpi}/ic_launcher_foreground.png`, foreground(FG[dpi], glyph).png())
  }
  write(`${res}/values/ic_launcher_background.xml`, Buffer.from(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">#0B101C</color>\n</resources>\n', 'utf8'))
} else {
  console.log('  (pas de projet android/ : icones du lanceur ignorees)')
}

// --- notice
write('assets/README.md', Buffer.from(`# Assets

Planches de pixel art du jeu, **exportees depuis le code** par
\`npm run assets\` (script \`scripts/assets.mjs\`).

| Fichier | Contenu |
| --- | --- |
| \`tileset.png\` | ${TILE_NAMES.length} terrains x 4 variantes, tuiles de 16 px |
| \`characters.png\` | 8 tenues x 3 orientations x 2 images |
| \`mobs.png\` | desseche (3 orientations x 2 images), gluant (2 images) |
| \`props.png\` | arbres, rochers, buissons, cactus, feu de camp, murs, coffre |
| \`items.png\` | icones d objets et de ressources |
| \`icon.png\` | icone de l application |

Les versions \`@4x\` sont la uniquement pour etre regardees : elles ne sont pas
utilisees par le jeu.

## Modifier l art

La source fait autorite : \`src/render/sprites.js\`. Chaque sprite y est une
carte de pixels (une lettre = une couleur de palette). Modifiez-la, relancez
\`npm run assets\`, et les planches suivent.

Le jeu ne charge aucun fichier image au demarrage : il redessine tout depuis
ces cartes de pixels. Zero requete reseau, zero temps de chargement.
`, 'utf8'))

console.log(`\n${written} fichiers generes.`)
'@

W 'src/main.js' @'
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
'@

W 'src/style.css' @'
/* Steelrift - interface "plaque d'acier rivetee" : bords durs, rivets,
   ambre de lanterne sur bleu nuit. Aucune police externe : tout marche
   hors-ligne. */

:root {
  --void: #080c15;
  --panel: #131b2b;
  --panel-2: #1b2538;
  --edge: #2f3f5a;
  --edge-hi: #4a5f84;
  --ink: #e6ecf5;
  --dim: #8493ad;
  --amber: #f0a830;
  --amber-dk: #a86f14;
  --rust: #c2542f;
  --teal: #4fc7d4;
  --moss: #7bc25a;
  --mono: ui-monospace, "Cascadia Mono", "SFMono-Regular", Menlo, Consolas, monospace;
  --disp: "Arial Narrow", "Roboto Condensed", "Segoe UI", system-ui, sans-serif;
}

* { box-sizing: border-box; margin: 0; padding: 0; }

html, body {
  height: 100%;
  overflow: hidden;
  background: var(--void);
  color: var(--ink);
  font-family: var(--mono);
  font-size: 13px;
  -webkit-user-select: none;
  user-select: none;
  -webkit-tap-highlight-color: transparent;
  overscroll-behavior: none;
}

canvas { display: block; image-rendering: pixelated; touch-action: none; }

/* barres de defilement assorties a l'interface */
* { scrollbar-width: thin; scrollbar-color: var(--edge) transparent; }
::-webkit-scrollbar { width: 10px; height: 10px; }
::-webkit-scrollbar-track { background: transparent; }
::-webkit-scrollbar-thumb { background: var(--edge); border: 2px solid transparent; background-clip: content-box; }
::-webkit-scrollbar-thumb:hover { background: var(--edge-hi); background-clip: content-box; }
img { image-rendering: pixelated; }

#cv { position: fixed; inset: 0; width: 100%; height: 100%; }

.hidden { display: none !important; }

/* ---------------- menus ---------------- */

#menu {
  position: fixed; inset: 0;
  display: grid; place-items: center;
  padding: 18px;
  background:
    radial-gradient(120% 90% at 50% 0%, rgba(8,12,21,0.35), rgba(8,12,21,0.88) 70%);
  overflow-y: auto;
  z-index: 20;
}

.card {
  width: min(470px, 100%);
  padding: 22px 20px 18px;
  background: linear-gradient(180deg, rgba(27,37,56,0.97), rgba(15,21,34,0.97));
  border: 2px solid var(--edge);
  box-shadow: 0 0 0 1px rgba(0,0,0,0.6), 0 18px 40px rgba(0,0,0,0.55);
}

.brand { text-align: center; margin-bottom: 4px; }

.brand h1 {
  font-family: var(--disp);
  font-size: clamp(38px, 11vw, 62px);
  font-weight: 700;
  letter-spacing: 0.16em;
  text-transform: uppercase;
  color: var(--amber);
  line-height: 0.9;
  text-shadow: 3px 3px 0 #6b3f06, 6px 6px 0 rgba(0,0,0,0.45);
}

.brand p {
  margin-top: 10px;
  font-size: 10px;
  letter-spacing: 0.42em;
  text-transform: uppercase;
  color: var(--dim);
}

.rule {
  height: 2px;
  margin: 16px 0;
  background: repeating-linear-gradient(90deg, var(--edge) 0 6px, transparent 6px 12px);
}

.eyebrow {
  font-size: 10px;
  letter-spacing: 0.24em;
  text-transform: uppercase;
  color: var(--dim);
  margin-bottom: 7px;
}

button, .btn {
  display: block; width: 100%;
  padding: 11px 13px;
  margin-bottom: 8px;
  font: inherit;
  font-size: 13px;
  text-align: left;
  color: var(--ink);
  background: linear-gradient(180deg, var(--panel-2), #111926);
  border: 2px solid var(--edge);
  cursor: pointer;
  transition: background .1s, transform .06s, border-color .1s;
}

button:hover, .btn:hover { border-color: var(--amber-dk); background: linear-gradient(180deg, #24314a, #151d2d); }
button:active { transform: translateY(2px); }
button:focus-visible, input:focus-visible, select:focus-visible { outline: 2px solid var(--amber); outline-offset: 1px; }
button[disabled] { opacity: .45; cursor: not-allowed; }

button.primary {
  color: #1a1204;
  background: linear-gradient(180deg, #f7bf55, var(--amber));
  border-color: #7d5209;
  font-weight: 700;
  letter-spacing: 0.08em;
  text-transform: uppercase;
}
button.primary:hover { background: linear-gradient(180deg, #ffd071, #f3ae32); }

button .k {
  float: right;
  color: var(--dim);
  font-size: 11px;
}

.row { display: flex; gap: 8px; align-items: center; }
.row > * { margin-bottom: 0; }
.grow { flex: 1; }

input, select {
  width: 100%;
  padding: 10px 11px;
  font: inherit;
  color: var(--ink);
  background: #0c1220;
  border: 2px solid var(--edge);
}
input::placeholder { color: #5a6a86; }

.code-input {
  font-family: var(--disp);
  font-size: 30px;
  letter-spacing: 0.34em;
  text-align: center;
  text-transform: uppercase;
  color: var(--amber);
  padding: 12px 0 12px 0.34em;
}

label.field { display: block; margin-bottom: 12px; }
label.field .eyebrow { margin-bottom: 5px; }

.check {
  display: flex; gap: 10px; align-items: center;
  padding: 10px 12px; margin-bottom: 10px;
  border: 2px solid var(--edge); background: #0c1220;
  cursor: pointer;
}
.check input { width: 16px; height: 16px; accent-color: var(--amber); }
.check small { display: block; color: var(--dim); font-size: 11px; }

.hint { color: var(--dim); font-size: 11px; line-height: 1.55; margin: 8px 0 12px; }
.hint b { color: var(--ink); }

.status { color: var(--amber); font-size: 12px; min-height: 18px; margin: 6px 0 10px; }
.status.bad { color: var(--rust); }

/* liste des parties publiques */

.games { max-height: 46vh; overflow-y: auto; margin-bottom: 10px; }
.game {
  display: flex; align-items: center; gap: 10px;
  padding: 10px 12px; margin-bottom: 6px;
  background: #0e1524; border: 2px solid var(--edge);
  cursor: pointer;
}
.game:hover { border-color: var(--amber-dk); }
.game .nm { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.game .cd { color: var(--amber); letter-spacing: 0.16em; }
.game .pc { color: var(--dim); font-size: 11px; }
.empty { padding: 26px 12px; text-align: center; color: var(--dim); font-size: 12px; line-height: 1.6; }

.swatches { display: flex; flex-wrap: wrap; gap: 6px; }
.sw {
  width: 26px; height: 26px; padding: 0; margin: 0;
  border: 2px solid var(--edge); cursor: pointer;
}
.sw[aria-pressed="true"] { border-color: var(--ink); box-shadow: 0 0 0 2px var(--amber); }

/* spinner de connexion */

.dots span {
  display: inline-block; width: 6px; height: 6px; margin-right: 4px;
  background: var(--amber);
  animation: blink 1s infinite steps(1);
}
.dots span:nth-child(2) { animation-delay: .25s }
.dots span:nth-child(3) { animation-delay: .5s }
@keyframes blink { 0%,49% { opacity: 1 } 50%,100% { opacity: .18 } }

/* ---------------- HUD ---------------- */

/* le HUD doit rester au-dessus du capteur tactile, sinon la barre rapide
   et la minicarte deviennent intouchables au doigt */
#hud { position: fixed; inset: 0; pointer-events: none; z-index: 14; }

.vitals {
  position: absolute; top: 12px; left: 12px;
  display: grid; gap: 4px;
  padding: 8px 10px;
  background: rgba(11, 16, 28, 0.78);
  border: 2px solid var(--edge);
}
.vital { display: flex; align-items: center; gap: 6px; }
.vital .lbl { width: 14px; font-size: 10px; color: var(--dim); text-align: center; }
.gauge {
  width: 118px; height: 11px;
  background: #0a0f1a; border: 2px solid var(--edge);
  overflow: hidden;
}
.gauge i { display: block; height: 100%; width: 100%; transition: width .18s linear; }
.g-hp i { background: linear-gradient(180deg, #e0714a, var(--rust)); }
.g-food i { background: linear-gradient(180deg, #9dd873, var(--moss)); }
.g-water i { background: linear-gradient(180deg, #7fe0ea, var(--teal)); }
.g-energy i { background: linear-gradient(180deg, #ffd071, var(--amber)); }

.topright {
  position: absolute; top: 12px; right: 12px;
  text-align: right; display: grid; gap: 5px; justify-items: end;
}
.chip {
  padding: 5px 9px;
  background: rgba(11,16,28,0.82);
  border: 2px solid var(--edge);
  font-size: 11px; letter-spacing: 0.1em;
}
.chip b { color: var(--amber); letter-spacing: 0.2em; }
.chip.live { pointer-events: auto; cursor: pointer; }

#minimap {
  position: absolute; right: 12px; bottom: 14px;
  width: 132px; height: 132px;
  background: rgba(11, 16, 28, 0.85);
  border: 2px solid var(--edge);
  image-rendering: pixelated;
  pointer-events: auto; cursor: pointer;
}

#hotbar {
  position: absolute; left: 50%; bottom: 14px;
  transform: translateX(-50%);
  display: flex; gap: 5px;
  pointer-events: auto;
}
.slot {
  position: relative;
  width: 46px; height: 46px;
  background: rgba(11,16,28,0.86);
  border: 2px solid var(--edge);
  display: grid; place-items: center;
  cursor: pointer;
}
.slot.sel { border-color: var(--amber); box-shadow: 0 0 0 2px rgba(240,168,48,0.28); }
.slot img { width: 32px; height: 32px; }
.slot .n { position: absolute; right: 2px; bottom: 1px; font-size: 10px; color: #ffe9b8; text-shadow: 1px 1px 0 #000; }
.slot .idx { position: absolute; left: 3px; top: 1px; font-size: 9px; color: var(--dim); }

#log {
  position: absolute; left: 12px; bottom: 74px;
  display: grid; gap: 3px; max-width: 46vw;
}
#log div {
  padding: 3px 7px;
  background: rgba(9,13,22,0.78);
  border-left: 3px solid var(--edge);
  font-size: 11px;
}
#log .good { border-left-color: var(--moss); }
#log .warn { border-left-color: var(--amber); }
#log .bad { border-left-color: var(--rust); }
#log .chat { border-left-color: var(--teal); }

#chatwrap { position: absolute; left: 12px; bottom: 74px; width: min(420px, 70vw); pointer-events: auto; }
#chatwrap input { background: rgba(9,13,22,0.95); }

#death {
  position: fixed; inset: 0;
  display: grid; place-items: center;
  background: rgba(60,10,10,0.42);
  z-index: 15;
}
#death div {
  font-family: var(--disp);
  font-size: clamp(28px, 8vw, 54px);
  letter-spacing: 0.2em; text-transform: uppercase;
  color: #ffd9cf;
  text-shadow: 3px 3px 0 #5d1a10;
  text-align: center;
}
#death small { display: block; font-family: var(--mono); font-size: 13px; letter-spacing: 0.1em; margin-top: 12px; color: #ffb9a7; }

/* ---------------- panneaux (sac / etabli) ---------------- */

#panel {
  position: fixed; inset: 0;
  display: grid; place-items: center;
  padding: 16px;
  background: rgba(6,9,16,0.72);
  z-index: 18;
  overflow-y: auto;
}
.sheet {
  width: min(560px, 100%);
  padding: 16px;
  background: linear-gradient(180deg, rgba(27,37,56,0.98), rgba(15,21,34,0.98));
  border: 2px solid var(--edge);
  box-shadow: 0 18px 40px rgba(0,0,0,0.6);
}
.sheet h2 {
  font-family: var(--disp); font-size: 22px; font-weight: 700;
  letter-spacing: 0.2em; text-transform: uppercase; color: var(--amber);
  margin-bottom: 12px;
}
.tabs { display: flex; gap: 6px; margin-bottom: 12px; }
.tabs button { width: auto; flex: 1; text-align: center; margin: 0; }
.tabs button[aria-pressed="true"] { border-color: var(--amber); color: var(--amber); }

.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(52px, 1fr));
  gap: 5px;
}
.cell {
  aspect-ratio: 1;
  position: relative;
  background: #0c1220; border: 2px solid var(--edge);
  display: grid; place-items: center; cursor: pointer;
}
.cell:hover { border-color: var(--amber-dk); }
.cell.sel { border-color: var(--amber); box-shadow: 0 0 0 2px rgba(240, 168, 48, 0.28); }
.cell.sel::after {
  content: ""; position: absolute; inset: 0;
  border: 1px dashed rgba(240, 168, 48, 0.5);
}
.actions { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 10px; }
.actions button { width: auto; flex: 1 1 30%; margin: 0; text-align: center; font-size: 12px; }
.cell img { width: 30px; height: 30px; }
.cell .n { position: absolute; right: 2px; bottom: 1px; font-size: 10px; color: #ffe9b8; text-shadow: 1px 1px 0 #000; }

.recipe {
  display: flex; align-items: center; gap: 10px;
  padding: 8px 10px; margin-bottom: 6px;
  background: #0c1220; border: 2px solid var(--edge); cursor: pointer;
}
.recipe.no { opacity: .48; cursor: not-allowed; }
.recipe:not(.no):hover { border-color: var(--amber-dk); }
.recipe img { width: 30px; height: 30px; }
.recipe .t { flex: 1; }
.recipe .t b { display: block; font-weight: 400; color: var(--ink); }
.recipe .t small { color: var(--dim); font-size: 11px; }

/* ---------------- tactile ---------------- */

#touch { position: fixed; inset: 0; z-index: 12; pointer-events: none; }

/* capteur plein ecran : moitie gauche = deplacement, reste = viser/frapper */
#tzone { position: absolute; inset: 0; pointer-events: auto; touch-action: none; }

#stick {
  position: absolute; left: 0; top: 0;
  width: 116px; height: 116px; margin: -58px 0 0 -58px;
  border-radius: 50%;
  border: 2px solid var(--edge); background: rgba(11,16,28,0.42);
  pointer-events: none;
}
#knob {
  position: absolute; left: 50%; top: 50%;
  width: 46px; height: 46px; margin: -23px 0 0 -23px; border-radius: 50%;
  background: rgba(240,168,48,0.72); border: 2px solid #7d5209;
}

/* reticule affiche sous le doigt qui vise */
#aimring {
  position: absolute; left: 0; top: 0;
  width: 44px; height: 44px; margin: -22px 0 0 -22px;
  border: 2px solid rgba(240,168,48,0.85); border-radius: 50%;
  pointer-events: none;
  box-shadow: 0 0 0 2px rgba(0,0,0,0.35), inset 0 0 0 2px rgba(0,0,0,0.25);
}
#aimring::after {
  content: ""; position: absolute; left: 50%; top: 50%;
  width: 6px; height: 6px; margin: -3px 0 0 -3px;
  background: rgba(240,168,48,0.9);
}

.tbtns { position: absolute; right: 16px; bottom: 22px; display: grid; gap: 8px; justify-items: end; pointer-events: auto; }
.tbtn {
  width: 66px; height: 66px; margin: 0; border-radius: 50%;
  display: grid; place-items: center; text-align: center;
  font-size: 13px; letter-spacing: 0.06em;
  background: rgba(19,27,43,0.9);
}
.tsmall { position: absolute; right: 16px; top: 96px; display: grid; gap: 6px; pointer-events: auto; }
.tsmall button { width: 46px; height: 40px; margin: 0; text-align: center; font-size: 11px; }

@media (max-width: 620px) {
  .gauge { width: 92px; }
  .slot { width: 40px; height: 40px; }
  .slot img { width: 28px; height: 28px; }
  #log { max-width: 62vw; bottom: 68px; }
  #minimap { width: 92px; height: 92px; right: 10px; bottom: 96px; }
}

@media (prefers-reduced-motion: reduce) {
  * { animation-duration: 0.01ms !important; transition-duration: 0.01ms !important; }
}

/* ---------------- profils, createur, statistiques ---------------- */

.profile-card {
  display: flex; align-items: center; gap: 12px;
  padding: 10px 12px; margin-bottom: 12px;
  background: #0c1220; border: 2px solid var(--edge);
}
.profile-card .profile-info { flex: 1; min-width: 0; }
.profile-card b { display: block; font-size: 14px; }
.profile-card small { color: var(--dim); font-size: 11px; }

.avatar {
  width: 48px; height: 60px;
  object-fit: contain;
  background: linear-gradient(180deg, #101828, #0a0f1a);
  border: 2px solid var(--edge);
}
.avatar.sm { width: 30px; height: 38px; }

button.mini {
  width: 30px; height: 30px; margin: 0; padding: 0;
  text-align: center; font-size: 14px; line-height: 1;
  flex: 0 0 auto;
}
button.mini.danger:hover { border-color: var(--rust); color: var(--rust); }

.game.profile-row { align-items: center; }
.game.profile-row.on { border-color: var(--amber); }
.game.profile-row .nm { line-height: 1.35; }

.creator { display: flex; gap: 14px; align-items: flex-start; }
.preview {
  flex: 0 0 auto;
  background: linear-gradient(180deg, #16203a, #0a0f1a);
  border: 2px solid var(--edge);
  padding: 6px;
  position: relative;
}
.preview canvas { display: block; image-rendering: pixelated; }
.preview-ctl { display: flex; gap: 4px; margin-top: 4px; }
.preview-ctl button { width: 50%; margin: 0; padding: 5px; text-align: center; font-size: 14px; }
.preview-ctl button[aria-pressed="true"] { border-color: var(--amber); color: var(--amber); }
.creator-opts { flex: 1; min-width: 0; }
.creator-opts .eyebrow { margin: 10px 0 5px; }
.creator-opts .eyebrow:first-child { margin-top: 0; }

.chips { display: flex; flex-wrap: wrap; gap: 5px; }
.chip-btn {
  width: auto; margin: 0; padding: 6px 10px;
  font-size: 11px; letter-spacing: 0.06em; text-transform: uppercase;
}
.chip-btn[aria-pressed="true"] { border-color: var(--amber); color: var(--amber); }

table.stats { width: 100%; border-collapse: collapse; font-size: 12px; }
table.stats td { padding: 7px 10px; border-bottom: 1px solid var(--edge); }
table.stats td:first-child { color: var(--dim); }
table.stats td:last-child { text-align: right; color: var(--amber); }
table.stats tr:last-child td { border-bottom: none; }

@media (max-width: 560px) {
  .creator { flex-direction: column; align-items: stretch; }
  .preview { align-self: center; }
}

.recipe.on { border-color: var(--amber); }
.recipe .cd { color: var(--amber); font-size: 12px; min-width: 34px; text-align: right; }
'@

W 'src/core/rng.js' @'
// Aleatoire deterministe : la meme graine produit exactement le meme monde
// sur toutes les machines. Aucun terrain n'a donc besoin de transiter par le reseau.

export function hashSeed(str) {
  let h = 2166136261 >>> 0
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i)
    h = Math.imul(h, 16777619)
  }
  return h >>> 0
}

export function mulberry32(a) {
  let s = a >>> 0
  return function () {
    s = (s + 0x6d2b79f5) | 0
    let t = Math.imul(s ^ (s >>> 15), 1 | s)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

export function hash2(x, y, seed) {
  let h = (seed ^ Math.imul(x | 0, 374761393) ^ Math.imul(y | 0, 668265263)) | 0
  h = Math.imul(h ^ (h >>> 13), 1274126177)
  h ^= h >>> 16
  return (h >>> 0) / 4294967296
}

const smooth = t => t * t * (3 - 2 * t)

export function noise2(x, y, seed) {
  const x0 = Math.floor(x)
  const y0 = Math.floor(y)
  const fx = smooth(x - x0)
  const fy = smooth(y - y0)
  const a = hash2(x0, y0, seed)
  const b = hash2(x0 + 1, y0, seed)
  const c = hash2(x0, y0 + 1, seed)
  const d = hash2(x0 + 1, y0 + 1, seed)
  const top = a + (b - a) * fx
  const bot = c + (d - c) * fx
  return top + (bot - top) * fy
}

export function fbm(x, y, seed, octaves = 4) {
  let amp = 1
  let freq = 1
  let sum = 0
  let norm = 0
  for (let i = 0; i < octaves; i++) {
    sum += amp * noise2(x * freq, y * freq, (seed + i * 9176) | 0)
    norm += amp
    amp *= 0.5
    freq *= 2
  }
  return sum / norm
}

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'

export function makeCode(len = 5) {
  let s = ''
  const buf = new Uint32Array(len)
  crypto.getRandomValues(buf)
  for (let i = 0; i < len; i++) s += CODE_ALPHABET[buf[i] % CODE_ALPHABET.length]
  return s
}

export const clamp = (v, a, b) => (v < a ? a : v > b ? b : v)
export const lerp = (a, b, t) => a + (b - a) * t
'@

W 'src/core/input.js' @'
// Entrees : clavier (AZERTY + QWERTY + fleches), souris, et manette tactile.

export const input = {
  keys: new Set(),
  axis: { x: 0, y: 0 },
  stick: { x: 0, y: 0, active: false },
  aim: { x: 0, y: 0, active: false, fresh: false },
  mouse: { x: 0, y: 0, down: false, right: false },
  pressed: new Set(),
  typing: false,
  touch: false
}

const MOVE = {
  up: ['keyw', 'keyz', 'arrowup'],
  down: ['keys', 'arrowdown'],
  left: ['keya', 'keyq', 'arrowleft'],
  right: ['keyd', 'arrowright']
}

const held = dirs => dirs.some(c => input.keys.has(c))

export function initInput(canvas, onKey) {
  addEventListener('keydown', e => {
    const code = e.code.toLowerCase()
    if (input.typing) {
      if (code === 'escape' || code === 'enter') onKey(code, e)
      return
    }
    if (!e.repeat) {
      input.pressed.add(code)
      onKey(code, e)
    }
    input.keys.add(code)
    if (code.startsWith('arrow') || code === 'space' || code === 'tab') e.preventDefault()
  })

  addEventListener('keyup', e => input.keys.delete(e.code.toLowerCase()))
  addEventListener('blur', () => input.keys.clear())

  canvas.addEventListener('contextmenu', e => e.preventDefault())

  canvas.addEventListener('pointermove', e => {
    const r = canvas.getBoundingClientRect()
    input.mouse.x = e.clientX - r.left
    input.mouse.y = e.clientY - r.top
  })

  canvas.addEventListener('pointerdown', e => {
    if (e.pointerType === 'touch') {
      input.touch = true
      return
    }
    const r = canvas.getBoundingClientRect()
    input.mouse.x = e.clientX - r.left
    input.mouse.y = e.clientY - r.top
    if (e.button === 0) input.mouse.down = true
    if (e.button === 2) input.mouse.right = true
  })

  addEventListener('pointerup', e => {
    if (e.button === 0) input.mouse.down = false
    if (e.button === 2) input.mouse.right = false
  })

  addEventListener('touchstart', () => { input.touch = true }, { passive: true, once: true })
}

export function updateAxis() {
  if (input.stick.active) {
    input.axis.x = input.stick.x
    input.axis.y = input.stick.y
    return
  }
  let x = (held(MOVE.right) ? 1 : 0) - (held(MOVE.left) ? 1 : 0)
  let y = (held(MOVE.down) ? 1 : 0) - (held(MOVE.up) ? 1 : 0)
  if (x && y) {
    const inv = Math.SQRT1_2
    x *= inv
    y *= inv
  }
  input.axis.x = x
  input.axis.y = y
}

export function consume(code) {
  if (input.pressed.has(code)) {
    input.pressed.delete(code)
    return true
  }
  return false
}

export function endFrame() {
  input.pressed.clear()
}
'@

W 'src/world/world.js' @'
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
'@

W 'src/render/look.js' @'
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
'@

W 'src/render/sprites.js' @'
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
'@

W 'src/render/renderer.js' @'
import { TILE, RESOURCES } from '../world/world.js'
import { assets, buildPlayerSet, VARIANTS } from './sprites.js'
import { hash2, clamp } from '../core/rng.js'
import { STRUCTS } from '../game/game.js'
import { T } from '../world/world.js'

// Couleur d un terrain sur la minicarte.
const MINI = ['#12305a', '#2a6ba0', '#d9c48b', '#4f8f45', '#9d9a58', '#6e7484', '#e2eaf2']
const MINI_SPAN = 128   // cases visibles de part et d autre

export class Renderer {
  constructor(canvas) {
    this.canvas = canvas
    this.ctx = canvas.getContext('2d', { alpha: false })
    this.light = document.createElement('canvas')
    this.lctx = this.light.getContext('2d')
    this.scale = 3
    this.cam = { x: 0, y: 0 }
    this.shake = 0
    this.resize()
  }

  // La minicarte est reconstruite deux fois par seconde seulement :
  // 16 000 lectures de tuiles par image seraient inutiles.
  buildMinimap(game, force) {
    const now = game.worldTime
    if (!force && this.miniAt !== undefined && now - this.miniAt < 0.5) return
    this.miniAt = now
    if (!this.mini) {
      this.mini = document.createElement('canvas')
      this.mini.width = MINI_SPAN
      this.mini.height = MINI_SPAN
    }
    const g = this.mini.getContext('2d')
    const cx = Math.floor(game.me.x / TILE) - MINI_SPAN / 2
    const cy = Math.floor(game.me.y / TILE) - MINI_SPAN / 2
    this.miniOrigin = { cx, cy }
    const img = g.createImageData(MINI_SPAN, MINI_SPAN)
    const d = img.data
    for (let y = 0; y < MINI_SPAN; y++) {
      for (let x = 0; x < MINI_SPAN; x++) {
        const t = game.world.tile(cx + x, cy + y)
        const hex = MINI[t] || '#000000'
        const i = (y * MINI_SPAN + x) * 4
        d[i] = parseInt(hex.slice(1, 3), 16)
        d[i + 1] = parseInt(hex.slice(3, 5), 16)
        d[i + 2] = parseInt(hex.slice(5, 7), 16)
        d[i + 3] = 255
      }
    }
    g.putImageData(img, 0, 0)
  }

  // Dessine la minicarte dans un canvas du HUD.
  drawMinimap(game, target) {
    this.buildMinimap(game)
    const g = target.getContext('2d')
    const S = target.width / MINI_SPAN
    g.imageSmoothingEnabled = false
    g.clearRect(0, 0, target.width, target.height)
    g.drawImage(this.mini, 0, 0, target.width, target.height)

    const { cx, cy } = this.miniOrigin
    const put = (wx, wy, color, size) => {
      const x = (wx / TILE - cx) * S
      const y = (wy / TILE - cy) * S
      if (x < 0 || y < 0 || x > target.width || y > target.height) return
      g.fillStyle = color
      g.fillRect(Math.round(x) - size, Math.round(y) - size, size * 2, size * 2)
    }

    for (const st of game.structures.values()) {
      const c = st.type === 'campfire' ? (st.fuel > 0 ? '#f5992f' : '#6b4a2c')
        : st.type === 'bed' ? '#c04a7a' : st.type === 'chest' ? '#e0bb54' : '#8a6236'
      put(st.tx * TILE + 8, st.ty * TILE + 8, c, 2)
    }
    for (const m of game.mobs.values()) put(m.x, m.y, '#d0453f', 1)
    for (const n of game.npcs.values()) {
      put(n.x, n.y, n.kind === 'trader' ? '#f0a830' : n.kind === 'comp' ? '#5fd1e0' : '#e8dcc8', 1)
    }
    for (const p of game.players.values()) {
      if (p.id === game.myId) continue
      put(p.x, p.y, '#5fd1e0', 2)
    }

    // le joueur, avec une fleche vers son lit
    put(game.me.x, game.me.y, '#ffffff', 2)
    if (game.home) {
      const hx = game.home.tx * TILE + 8
      const hy = game.home.ty * TILE + 8
      const dx = hx - game.me.x
      const dy = hy - game.me.y
      const d = Math.hypot(dx, dy) || 1
      const r = Math.min(d / TILE * S, target.width / 2 - 6)
      g.fillStyle = '#c04a7a'
      g.fillRect(
        Math.round(target.width / 2 + (dx / d) * r) - 1,
        Math.round(target.height / 2 + (dy / d) * r) - 1, 3, 3)
    }

    g.strokeStyle = 'rgba(0,0,0,0.55)'
    g.strokeRect(0.5, 0.5, target.width - 1, target.height - 1)
  }

  resize() {
    const w = Math.max(320, Math.floor(innerWidth))
    const h = Math.max(240, Math.floor(innerHeight))
    this.canvas.width = w
    this.canvas.height = h
    this.light.width = w
    this.light.height = h
    this.scale = clamp(Math.round(Math.min(w / 400, h / 260)), 2, 5)
    this.ctx.imageSmoothingEnabled = false
  }

  screenToWorld(sx, sy) {
    return { x: sx / this.scale + this.cam.x, y: sy / this.scale + this.cam.y }
  }

  draw(game, dt) {
    const g = this.ctx
    const s = this.scale
    const w = this.canvas.width
    const h = this.canvas.height
    const vw = w / s
    const vh = h / s

    const p = game.me
    let cx = p.x - vw / 2
    let cy = p.y - vh / 2
    this.cam.x += (cx - this.cam.x) * Math.min(1, dt * 8)
    this.cam.y += (cy - this.cam.y) * Math.min(1, dt * 8)
    if (this.shake > 0) this.shake -= dt
    const ox = Math.round(this.cam.x) - (this.shake > 0 ? Math.round((Math.random() - 0.5) * 4) : 0)
    const oy = Math.round(this.cam.y) - (this.shake > 0 ? Math.round((Math.random() - 0.5) * 4) : 0)

    g.setTransform(1, 0, 0, 1, 0, 0)
    g.imageSmoothingEnabled = false
    g.fillStyle = '#0b101c'
    g.fillRect(0, 0, w, h)
    g.setTransform(s, 0, 0, s, -ox * s, -oy * s)

    const t0x = Math.floor(ox / TILE) - 1
    const t0y = Math.floor(oy / TILE) - 1
    const t1x = t0x + Math.ceil(vw / TILE) + 3
    const t1y = t0y + Math.ceil(vh / TILE) + 3

    // ---- terrain
    const atlas = assets.tiles
    for (let ty = t0y; ty < t1y; ty++) {
      for (let tx = t0x; tx < t1x; tx++) {
        const type = game.world.tile(tx, ty)
        const v = (hash2(tx, ty, 1337) * VARIANTS) | 0
        g.drawImage(atlas, v * TILE, type * TILE, TILE, TILE, tx * TILE, ty * TILE, TILE, TILE)
      }
    }

    // ---- objets tries par profondeur
    const list = []
    this.lamps = []
    for (let ty = t0y; ty < t1y; ty++) {
      for (let tx = t0x; tx < t1x; tx++) {
        const st = game.structures.get(tx + ',' + ty)
        if (st) { list.push({ y: ty * TILE + 16, kind: 'struct', o: st }); continue }
        const r = game.resourceAt(tx, ty)
        if (r) {
          list.push({ y: ty * TILE + 16, kind: 'res', r, tx, ty })
          const def = RESOURCES[r]
          if (def && def.light) this.lamps.push([tx * TILE + 8, ty * TILE + 2, def.light])
        }
      }
    }
    for (const d of game.drops.values()) list.push({ y: d.y, kind: 'drop', o: d })
    for (const m of game.mobs.values()) list.push({ y: m.y, kind: 'mob', o: m })
    for (const pl of game.players.values()) list.push({ y: pl.y, kind: 'player', o: pl })
    for (const n of game.npcs.values()) list.push({ y: n.y, kind: 'npc', o: n })
    list.sort((a, b) => a.y - b.y)

    const bob = Math.sin(game.worldTime * 3)
    for (const it of list) {
      if (it.kind === 'res') this.drawResource(g, it.r, it.tx, it.ty)
      else if (it.kind === 'struct') this.drawStruct(g, it.o, game)
      else if (it.kind === 'drop') this.drawDrop(g, it.o, bob)
      else if (it.kind === 'mob') this.drawMob(g, it.o)
      else if (it.kind === 'npc') this.drawNpc(g, it.o, game)
      else this.drawPlayer(g, it.o, game)
    }

    // ---- particules et textes flottants
    for (const q of game.particles) {
      g.globalAlpha = clamp(q.t * 2.5, 0, 1)
      g.fillStyle = q.color
      g.fillRect(Math.round(q.x), Math.round(q.y), 2, 2)
    }
    g.globalAlpha = 1

    g.font = '7px monospace'
    g.textAlign = 'center'
    for (const f of game.floats) {
      g.globalAlpha = clamp(f.t * 1.6, 0, 1)
      g.fillStyle = '#000'
      g.fillText(f.text, Math.round(f.x) + 1, Math.round(f.y) + 1)
      g.fillStyle = f.color
      g.fillText(f.text, Math.round(f.x), Math.round(f.y))
    }
    g.globalAlpha = 1

    // ---- curseur de visee / case ciblee
    if (game.aim) {
      const tx = Math.floor(game.aim.x / TILE)
      const ty = Math.floor(game.aim.y / TILE)
      const eq = game.equipped()
      g.strokeStyle = 'rgba(240,168,48,0.55)'
      g.lineWidth = 1
      g.strokeRect(tx * TILE + 0.5, ty * TILE + 0.5, TILE - 1, TILE - 1)
      if (eq) g.strokeRect(tx * TILE + 2.5, ty * TILE + 2.5, TILE - 5, TILE - 5)
    }

    if (game.rain > 0.5) this.drawRain(game, ox, oy, vw, vh)
    this.drawNight(game, s, ox, oy, w, h)
    g.setTransform(1, 0, 0, 1, 0, 0)
  }

  drawResource(g, type, tx, ty) {
    const set = assets.props[type]
    if (!set) return
    // certaines ressources ont plusieurs variantes : une foret d arbres
    // identiques se lit comme un mur uni
    const spr = Array.isArray(set)
      ? set[Math.floor(hash2(tx, ty, 4242) * set.length) % set.length]
      : set
    if (!spr) return
    const x = tx * TILE + (TILE - spr.width) / 2
    const y = ty * TILE + TILE - spr.height + 2
    g.drawImage(assets.shadow, tx * TILE, ty * TILE + TILE - 6)
    g.drawImage(spr, Math.round(x), Math.round(y))
  }

  drawStruct(g, s, game) {
    if (s.type === 'campfire') {
      const lit = s.fuel > 0
      const frames = assets.props.campfire
      const spr = lit ? frames[(game.worldTime * 8 | 0) % 2] : frames[1]
      g.globalAlpha = lit ? 1 : 0.65
      g.drawImage(spr, s.tx * TILE, s.ty * TILE + TILE - spr.height)
      g.globalAlpha = 1
      return
    }
    const spr = assets.props[s.type]
    if (!spr) return
    g.drawImage(spr, s.tx * TILE, s.ty * TILE + TILE - spr.height)
  }

  drawDrop(g, d, bob) {
    const spr = assets.icons[d.item]
    if (!spr) return
    const y = Math.round(d.y - 10 + bob)
    g.drawImage(assets.shadow, Math.round(d.x - 8), Math.round(d.y - 2), 16, 5)
    g.drawImage(spr, Math.round(d.x - spr.width / 2), y)
    if (d.n > 1) {
      g.font = '6px monospace'
      g.textAlign = 'center'
      g.fillStyle = '#000'
      g.fillText('x' + d.n, Math.round(d.x) + 1, y + 1)
      g.fillStyle = '#f0e3c0'
      g.fillText('x' + d.n, Math.round(d.x), y)
    }
  }

  frameOf(set, dir, anim, moving) {
    const key = dir === 0 ? 'down' : dir === 1 ? 'up' : 'side'
    const f = moving ? (Math.floor(anim) % 2) : 0
    return { img: set[key][f], flip: dir === 2 }
  }

  blit(g, img, x, y, flip, tint) {
    if (flip) {
      g.save()
      g.translate(Math.round(x) + img.width, Math.round(y))
      g.scale(-1, 1)
      g.drawImage(img, 0, 0)
      g.restore()
    } else {
      g.drawImage(img, Math.round(x), Math.round(y))
    }
    if (tint) {
      g.save()
      g.globalCompositeOperation = 'source-atop'
      g.globalAlpha = tint.a
      g.fillStyle = tint.c
      g.fillRect(Math.round(x) - 2, Math.round(y) - 2, img.width + 4, img.height + 4)
      g.restore()
    }
  }

  drawMob(g, m) {
    const set = assets.mobs[m.type]
    if (!set) return
    const { img, flip } = this.frameOf(set, m.dir, m.anim, true)
    g.drawImage(assets.shadow, Math.round(m.x - 8), Math.round(m.y - 2))
    g.globalAlpha = 1
    this.blit(g, img, m.x - img.width / 2, m.y - img.height + 4, flip)
    if (m.hurt > 0) {
      g.globalAlpha = clamp(m.hurt * 3, 0, 0.7)
      g.fillStyle = '#ff6a4a'
      g.fillRect(Math.round(m.x - img.width / 2), Math.round(m.y - img.height + 4), img.width, img.height)
      g.globalAlpha = 1
    }
  }

  drawPlayer(g, p, game) {
    if (p.ghost) return
    const set = buildPlayerSet(p.look)
    const { img, flip } = this.frameOf(set, p.dir, p.anim, p.moving)
    g.drawImage(assets.shadow, Math.round(p.x - 8), Math.round(p.y - 1))
    g.globalAlpha = p.dead ? 0.35 : 1
    this.blit(g, img, p.x - img.width / 2, p.y - img.height + 4, flip)
    g.globalAlpha = 1

    if (p.hurt > 0) {
      g.globalAlpha = clamp(p.hurt * 2.6, 0, 0.7)
      g.fillStyle = '#ff6a4a'
      g.fillRect(Math.round(p.x - img.width / 2), Math.round(p.y - img.height + 4), img.width, img.height)
      g.globalAlpha = 1
    }

    if (p.swing > 0) {
      const t = 1 - p.swing / 0.3
      const a = (p.swingDir ?? 0) - 0.7 + t * 1.4
      const r = 12 + t * 8
      g.strokeStyle = 'rgba(255,236,190,0.85)'
      g.lineWidth = 2
      g.beginPath()
      g.arc(p.x, p.y - 6, r, a - 0.5, a + 0.5)
      g.stroke()
    }

    if (!p.local) {
      g.font = '6px monospace'
      g.textAlign = 'center'
      const label = p.name.slice(0, 14)
      g.fillStyle = 'rgba(0,0,0,0.55)'
      g.fillRect(Math.round(p.x) - label.length * 2 - 2, Math.round(p.y) - img.height - 4, label.length * 4 + 4, 8)
      g.fillStyle = '#f0e3c0'
      g.fillText(label, Math.round(p.x), Math.round(p.y) - img.height + 2)
    }
  }

  // Averse : des traits deterministes qui defilent, sans particules a stocker.
  drawRain(game, ox, oy, vw, vh) {
    const g = this.ctx
    const t = game.worldTime
    g.strokeStyle = 'rgba(170,205,240,0.55)'
    g.lineWidth = 1
    g.beginPath()
    const count = 130
    for (let i = 0; i < count; i++) {
      const seed = i * 7919
      const px = ((seed % 977) / 977) * vw
      const speed = 150 + (seed % 60)
      const py = ((((seed % 613) / 613) * vh) + t * speed) % (vh + 20) - 10
      const x = ox + px
      const y = oy + py
      g.moveTo(x, y)
      g.lineTo(x - 1.5, y + 6)
    }
    g.stroke()
    g.fillStyle = 'rgba(30,50,80,0.14)'
    g.fillRect(ox, oy, vw, vh)
  }

  // Les habitants utilisent les memes sprites que les joueurs, avec un
  // marqueur au-dessus de la tete selon leur role.
  drawNpc(g, n, game) {
    const set = buildPlayerSet(n.look)
    const { img, flip } = this.frameOf(set, n.dir, n.anim || 0, n.moving)
    g.drawImage(assets.shadow, Math.round(n.x - 8), Math.round(n.y - 1))
    this.blit(g, img, n.x - img.width / 2, n.y - img.height + 4, flip)

    const top = Math.round(n.y) - img.height
    const mark = n.kind === 'trader' ? '\u25C6' : n.kind === 'comp' ? '\u25B2' : ''
    if (mark) {
      g.font = '7px monospace'
      g.textAlign = 'center'
      g.fillStyle = n.kind === 'trader' ? '#f0a830' : '#5fd1e0'
      g.fillText(mark, Math.round(n.x), top - 2)
    }
    g.font = '6px monospace'
    g.textAlign = 'center'
    const label = n.name.slice(0, 12)
    g.fillStyle = 'rgba(0,0,0,0.55)'
    g.fillRect(Math.round(n.x) - label.length * 2 - 2, top + 3, label.length * 4 + 4, 8)
    g.fillStyle = n.kind === 'comp' ? '#bfe9f2' : '#f0e3c0'
    g.fillText(label, Math.round(n.x), top + 9)
  }

  drawNight(game, s, ox, oy, w, h) {
    const dark = Math.min(1, game.darkness() + (game.rain > 0.5 ? 0.22 : 0))
    const lg = this.lctx
    lg.setTransform(1, 0, 0, 1, 0, 0)
    lg.clearRect(0, 0, w, h)
    if (dark <= 0.01) return

    const alpha = dark * 0.82
    lg.fillStyle = `rgba(6,10,26,${alpha})`
    lg.fillRect(0, 0, w, h)

    lg.globalCompositeOperation = 'destination-out'
    const punch = (wx, wy, radius, strength) => {
      const x = (wx - ox) * s
      const y = (wy - oy) * s
      const r = radius * s
      if (x < -r || y < -r || x > w + r || y > h + r) return
      const grad = lg.createRadialGradient(x, y, 0, x, y, r)
      grad.addColorStop(0, `rgba(0,0,0,${strength})`)
      grad.addColorStop(0.55, `rgba(0,0,0,${strength * 0.6})`)
      grad.addColorStop(1, 'rgba(0,0,0,0)')
      lg.fillStyle = grad
      lg.beginPath()
      lg.arc(x, y, r, 0, Math.PI * 2)
      lg.fill()
    }

    const flick = 1 + Math.sin(game.worldTime * 9) * 0.04 + Math.sin(game.worldTime * 23) * 0.02
    for (const st of game.structures.values()) {
      if (st.type !== 'campfire' || st.fuel <= 0) continue
      punch(st.tx * TILE + 8, st.ty * TILE + 8, STRUCTS.campfire.light * flick, 0.98)
    }
    // lampadaires des villages
    for (const [lx, ly, r] of (this.lamps || [])) punch(lx, ly, r, 0.9)
    for (const p of game.players.values()) {
      punch(p.x, p.y - 6, 30, 0.5)
      if (p.light) punch(p.x, p.y - 6, p.light * flick, 0.95)
    }

    lg.globalCompositeOperation = 'source-over'
    const g = this.ctx
    g.setTransform(1, 0, 0, 1, 0, 0)
    g.drawImage(this.light, 0, 0)
    g.setTransform(s, 0, 0, s, -ox * s, -oy * s)
  }
}
'@

W 'src/game/items.js' @'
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
'@

W 'src/game/game.js' @'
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
'@

W 'src/game/profile.js' @'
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
'@

W 'src/game/npc.js' @'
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
'@

W 'src/net/net.js' @'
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
'@

W 'src/ui/ui.js' @'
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
'@

W 'src/ui/creator.js' @'
// Createur de personnage : un apercu anime dessine avec les memes sprites
// que le jeu, et des reglages pour chaque couche.

import {
  SKINS, HAIR_COLORS, SHIRTS, PANTS, SHOES, HAIRSTYLES,
  normalizeLook, randomLook, countCombos
} from '../render/look.js'
import { buildPlayerSet } from '../render/sprites.js'

const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]))

const PARTS = [
  { key: 'skin', label: 'Peau', colors: SKINS },
  { key: 'hairColor', label: 'Cheveux', colors: HAIR_COLORS },
  { key: 'shirt', label: 'Haut', colors: SHIRTS },
  { key: 'pants', label: 'Pantalon', colors: PANTS },
  { key: 'shoes', label: 'Chaussures', colors: SHOES }
]

export class Creator {
  constructor(root, look, onChange) {
    this.root = root
    this.look = normalizeLook(look)
    this.onChange = onChange
    this.dir = 0
    this.walking = true
    this.t = 0
    this.raf = null
  }

  html() {
    return `
      <div class="creator">
        <div class="preview">
          <canvas id="cr-cv" width="132" height="176"></canvas>
          <div class="preview-ctl">
            <button id="cr-turn" title="Tourner">&#8635;</button>
            <button id="cr-walk" title="Animer" aria-pressed="${this.walking}">&#9654;</button>
          </div>
        </div>
        <div class="creator-opts">
          <div class="eyebrow">Coiffure</div>
          <div class="chips" id="cr-hair">
            ${HAIRSTYLES.map((h, i) =>
              `<button class="chip-btn" data-hair="${i}" aria-pressed="${i === this.look.hair}">${esc(h.name)}</button>`).join('')}
          </div>
          ${PARTS.map(p => `
            <div class="eyebrow">${p.label}</div>
            <div class="swatches" data-part="${p.key}">
              ${p.colors.map((c, i) =>
                `<button class="sw" data-i="${i}" aria-pressed="${i === this.look[p.key]}" style="background:${c}" title="${p.label} ${i + 1}"></button>`).join('')}
            </div>`).join('')}
          <div class="eyebrow">Details</div>
          <div class="chips">
            <button class="chip-btn" data-flag="beard" aria-pressed="${!!this.look.beard}">Barbe</button>
            <button class="chip-btn" data-flag="glasses" aria-pressed="${!!this.look.glasses}">Lunettes</button>
            <button class="chip-btn" id="cr-rand">Au hasard</button>
          </div>
          <p class="hint" style="margin-bottom:0">${countCombos().toLocaleString('fr-FR')} apparences possibles.</p>
        </div>
      </div>`
  }

  bind() {
    const q = sel => this.root.querySelectorAll(sel)

    q('[data-hair]').forEach(b => {
      b.onclick = () => {
        this.look.hair = +b.dataset.hair
        q('[data-hair]').forEach(x => x.setAttribute('aria-pressed', x === b))
        this.changed()
      }
    })

    q('[data-part]').forEach(row => {
      row.onclick = e => {
        const b = e.target.closest('.sw')
        if (!b) return
        this.look[row.dataset.part] = +b.dataset.i
        row.querySelectorAll('.sw').forEach(x => x.setAttribute('aria-pressed', x === b))
        this.changed()
      }
    })

    q('[data-flag]').forEach(b => {
      b.onclick = () => {
        const k = b.dataset.flag
        this.look[k] = this.look[k] ? 0 : 1
        b.setAttribute('aria-pressed', !!this.look[k])
        this.changed()
      }
    })

    const rand = this.root.querySelector('#cr-rand')
    if (rand) rand.onclick = () => {
      this.look = randomLook()
      this.refreshControls()
      this.changed()
    }

    const turn = this.root.querySelector('#cr-turn')
    if (turn) turn.onclick = () => { this.dir = (this.dir + 1) % 4 }

    const walk = this.root.querySelector('#cr-walk')
    if (walk) walk.onclick = () => {
      this.walking = !this.walking
      walk.setAttribute('aria-pressed', this.walking)
    }

    this.canvas = this.root.querySelector('#cr-cv')
    this.start()
  }

  refreshControls() {
    const q = sel => this.root.querySelectorAll(sel)
    q('[data-hair]').forEach(b => b.setAttribute('aria-pressed', +b.dataset.hair === this.look.hair))
    q('[data-part]').forEach(row => {
      row.querySelectorAll('.sw').forEach(b =>
        b.setAttribute('aria-pressed', +b.dataset.i === this.look[row.dataset.part]))
    })
    q('[data-flag]').forEach(b => b.setAttribute('aria-pressed', !!this.look[b.dataset.flag]))
  }

  changed() {
    if (this.onChange) this.onChange(normalizeLook(this.look))
  }

  start() {
    this.stop()
    const cv = this.canvas
    if (!cv) return
    const g = cv.getContext('2d')
    let last = performance.now()
    const loop = now => {
      try { this.frame(g, cv, now, last); last = now } catch (err) { this.error = err }
      this.raf = requestAnimationFrame(loop)
    }
    this.raf = requestAnimationFrame(loop)
  }

  frame(g, cv, now, last) {
    {
      const dt = Math.min(0.05, (now - last) / 1000)
      if (this.walking) this.t += dt * 6
      g.imageSmoothingEnabled = false
      g.clearRect(0, 0, cv.width, cv.height)

      // sol : un disque d'ombre, comme en jeu
      g.fillStyle = 'rgba(0,0,0,0.3)'
      g.beginPath()
      g.ellipse(cv.width / 2, 150, 30, 11, 0, 0, Math.PI * 2)
      g.fill()

      const set = buildPlayerSet(this.look)
      const key = this.dir === 0 ? 'down' : this.dir === 1 ? 'side' : this.dir === 2 ? 'up' : 'side'
      const frame = this.walking ? ((Math.floor(this.t) % 2) + 2) % 2 : 0
      const img = set[key][frame] || set[key][0]
      if (!img) { this.diag = { key, frame, t: this.t, dirs: Object.keys(set) }; return }
      const S = 9
      const x = Math.round((cv.width - img.width * S) / 2)
      const y = Math.round(154 - img.height * S)
      if (this.dir === 3) {
        g.save()
        g.translate(x + img.width * S, y)
        g.scale(-1, 1)
        g.drawImage(img, 0, 0, img.width * S, img.height * S)
        g.restore()
      } else {
        g.drawImage(img, x, y, img.width * S, img.height * S)
      }
    }
  }

  stop() {
    if (this.raf) cancelAnimationFrame(this.raf)
    this.raf = null
  }
}
'@

W 'assets/README.md' @'
# Assets

Planches de pixel art du jeu, **exportees depuis le code** par
`npm run assets` (script `scripts/assets.mjs`).

| Fichier | Contenu |
| --- | --- |
| `tileset.png` | 7 terrains x 4 variantes, tuiles de 16 px |
| `characters.png` | 8 tenues x 3 orientations x 2 images |
| `mobs.png` | desseche (3 orientations x 2 images), gluant (2 images) |
| `props.png` | arbres, rochers, buissons, cactus, feu de camp, murs, coffre |
| `items.png` | icones d objets et de ressources |
| `icon.png` | icone de l application |

Les versions `@4x` sont la uniquement pour etre regardees : elles ne sont pas
utilisees par le jeu.

## Modifier l art

La source fait autorite : `src/render/sprites.js`. Chaque sprite y est une
carte de pixels (une lettre = une couleur de palette). Modifiez-la, relancez
`npm run assets`, et les planches suivent.

Le jeu ne charge aucun fichier image au demarrage : il redessine tout depuis
ces cartes de pixels. Zero requete reseau, zero temps de chargement.
'@

WB 'assets/characters.png' @'
iVBORw0KGgoAAAANSUhEUgAAAEgAAAC0CAYAAAA3vWolAAACO0lEQVR42u3YQUrDQBQG4LmFIIibrly4tysv4c5DeAUP4F3cehuX3iISoWJD3sy80EYjX2Cg
IX+Gmb8pJV8pP479zdUwN0pwbCFfKkcqHy0munFL+ex+qwV9vL0cjdaCsvk1CpquqVVQT74cgrvLi+/g4XO0oGx+jYKma2kV1Jsv0xZbrWbz5y4os5Yl+aMb
Xp8fvkZvQb35aLOnyk/XlCmola+2uuV87V8slR8vvj/tZ0f0jf2l/HjMZWsFpfJbLyjK135imbwnqCNfogVtOX/Sgu7uH4e5seV8dr9dBUXn0eQ9+bXnz5TZ
k1+8gdamfmv+pV9WtaTd9e0wjui8ll1yzznnr+Wi6617cAfuwB24A3fgDtyBO3AH7vAE4Q7cgTtwB+7AHbgDd+AO3IE7cAfuwB24A3fgDtyBO3AH7sAduAN3
4A7cgTtwB+7AHbgDd+AO3IE7cAfuwB24A3fgDtyBO3AH7sAduAN34A7cgTtwB+7AHbgDd+AO3IE7cAfuwB24A3d4WcUduAN34A7cgTtwB+7AHbgDd+AO3IE7
cAfuwB24wxOEO3AH7sAduAN34A7cgTtwB+7AHbgDd+AO3OEJwh24A3fgDtyBO3AH7sAduAN34A7cgTtwB+7AHbgDd+AO3IE7cAfuwB24A3fgDtyBO3AH7sAd
uAN34A7cgTtwB+7AHbgDd+AO3IE7cIeXVdyBO3AH7sAduAN34A7cgTtwB+7AHbgDd+AO3IE7cAfuwB24A3fgjn/DHZ/HkG8NGv7kNAAAAABJRU5ErkJggg==
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/characters@4x.png' @'
iVBORw0KGgoAAAANSUhEUgAAASAAAALQCAYAAAAw+a0EAAAZGUlEQVR42u3asU3sUBBA0e0CCQmRbERAzkY0QUYRtEAB9EJKN4R04R9DsNZ+78ybeT6WnLHs
9ejNQbI4HC68Tg93S+R9CL7066/Uf0i+uvc7QPr1AwhA+vUDCEAWQL9+APU9MNEPqF9/p/7u+wsg/foBBCALoF8/gACkXz+A5gXo5+tj0z36AHXvt8C1+ree
p9EAVesHEID0AwhA+gEEIAABCED6ATQOoL9feLy9+XWvBa79fPQB6t4PoFr9W8/LaICq9wMIQPoBBCD9AAIQgAAEIP0AygNo60up0S+1uvcDaGx/t/MyWz+A
AAQgAAEIQAACEIAABCAAAaguQJ/vL2fv6gBV749eWP3XXeBLz081gEb3AwhA+gEEIP0AAhCAAAQgAAEoD6Dsl1r69e+p/5B8de93gPTrBxCA9OsHEIAsgH79
AMoL/n47hd7RLxH1699yXbs3G6B2/RZAP4AABCD9+gEEIAugH0AAApB+/RP0Z/8jYrd+B0i/fgABSL9+AAHIAdKvH0AA0q/fS2gvoS2AfgABCED69QMIQBZA
P4AA1OcBsh9Iv34AAcgC6NcPIAdIv34AAcgC6AcQgNavp+fXJfLWr39P/d33F0D69QMIQBZAv34AAUi/fgu8X4CiPx898Gr95t97/t3ArNZvAQBk/gACkAUw
fwAByAIAyPwBBKCs3uiFMv+55z/7H6x0kCwAgMwfQACyAOYPIABZAACZP4DSADrePy7n7ujPZ/fO9jzmn/t92X3R3z/6eSwAgMwfQACyAOYPIABZAACZP4Dy
ADo93C2Rt379e+o/JF/d+x0g/foBBCD9+gEEIAugXz+A+h6Y6AfUr79Tf/f9BZB+/QACkAXQrx9AANKvH0DzAvTz9bHpHn2Auvdb4Fr9W8/TaICq9QMIQPoB
BCD9AAIQgAAEIP0AGgfQ3y883t78utcC134++gB17wdQrf6t52U0QNX7AQQg/QACkH4AAQhAAAKQfgDlAbT1pdTol1rd+wE0tr/beZmtH0AAAhCAAAQgAAEI
QAACEIAAVBegz/eXs3d1gKr3Ry+s/usu8KXnpxpAo/sBBCD9AAKQfgABCEAAAhCAAJQHUPZLLf3699R/SL669ztA+vUDCED69QMIQBZAv34A5QV/v51C7+iX
iPr1b7mu3ZsNULt+C6AfQAACkH79AAKQBdAPIAABSL/+Cfqz/xGxW78DpF8/gACkXz+AAOQA6dcPIADp1+8ltJfQFkA/gAAEIP36AQQgC6AfQADq8wDZD6Rf
P4AAZAH06weQA6RfP4AAZAH0AwhA69fT8+sSeevXv6f+7vsLIP36AQQgC6BfP4AApF+/Bd4vQNGfjx54tX7z7z3/bmBW67cAADJ/AAHIApg/gABkAQBk/gAC
UFZv9EKZ/9zzn/0PVjpIFgBA5g8gAFkA8wcQgCwAgMwfQGkAHe8fl3N39Oeze2d7HvPP/b7svujvH/08FgBA5g8gAFkA8wcQgCwAgMwfQHkAnR7ulshbv/49
9R+Sr+79DpB+/QACkH79AAKQBdCvH0B9D0z0A+rX36m/+/4CSL9+AAHIAujXDyAA6dcPoHkB+vn62HSPPkDd+y1wrf6t52k0QNX6AQQg/QACkH4AAQhAAAKQ
fgCNA+jvFx5vb37da4FrPx99gLr3A6hW/9bzMhqg6v0AApB+AAFIP4AABCAAAUg/gPIA2vpSavRLre79ABrb3+28zNYPIAABCEAAAhCAAAQgAAEIQACqC9Dn
+8vZuzpA1fujF1b/dRf40vNTDaDR/QACkH4AAUg/gAAEIAABCEAAygMo+6WWfv176j8kX937HSD9+gEEIP36AQQgC6BfP4Dygr/fTqF39EtE/fq3XNfuzQao
Xb8F0A8gAAFIv34AAcgC6AcQgACkX/8E/dn/iNit3wHSrx9AANKvH0AAcoD06wcQgPTr9xLaS2gLoB9AAAKQfv0AApAF0A8gAPV5gOwH0q8fQACyAPr1A8gB
0q8fQACyAPoBBKD16+n5dYm89evfU3/3/QWQfv0AApAF0K8fQADSr98C7xeg6M9HD7xav/n3nn83MKv1WwAAmT+AAGQBzB9AALIAADJ/AAEoqzd6ocx/7vnP
/gcrHSQLACDzBxCALID5AwhAFgBA5g+gNICO94/LuTv689m9sz2P+ed+X3Zf9PePfh4LACDzBxCALID5AwhAFgBA5g+gPIBOD3dL5K1f/576D8lX934HSL9+
AAFIv34AAcgC6NcPoL4HJvoB9evv1N99fwGkXz+AAGQB9OsHEID06wfQvAD9fH1sukcfoO79FrhW/9bzNBqgav0AApB+AAFIP4AABCAAAUg/gMYB9PcLj7c3
v+61wLWfjz5A3fsBVKt/63kZDVD1fgABSD+AAKQfQAACEIAApB9AeQBtfSk1+qVW934Aje3vdl5m6wcQgAAEIAABCEAAAhCAAAQgANUF6PP95exdHaDq/dEL
q/+6C3zp+akG0Oh+AAFIP4AApB9AAAIQgAAEIADlAZT9Uku//j31H5Kv7v0OkH79AAKQfv0AApAF0K8fQHnB32+n0Dv6JaJ+/Vuua/dmA9Su3wLoBxCAAKRf
P4AAZAH0AwhAANKvf4L+7H9E7NbvAOnXDyAA6dcPIAA5QPr1AwhA+vV7Ce0ltAXQDyAAAUi/fgAByALoBxCA+jxA9gPp1w8gAFkA/foB5ADp1w8gAFkA/QAC
0Pr19Py6RN769e+pv/v+Aki/fgAByALo1w8gAOnXb4H3C1D056MHXq3f/HvPvxuY1fotAIDMH0AAsgDmDyAAWQAAmT+AAJTVG71Q5j/3/Gf/g5UOkgUAkPkD
CEAWwPwBBCALACDzB1AaQMf7x+XcHf357N7Znsf8c78vuy/6+0c/jwUAkPkDCEAWwPwBBCALACDzB1AeQKeHuyXy1q9/T/2H5Kt7vwOkXz+AAKRfP4AAZAH0
6wdQ3wMT/YD69Xfq776/ANKvH0AAsgD69QMIQPr1A2hegH6+Pjbdow9Q934LXKt/63kaDVC1fgABSD+AAKQfQAACEIAApB9A4wD6+4XH25tf91rg2s9HH6Du
/QCq1b/1vIwGqHo/gACkH0AA0g8gAAEIQADSD6A8gLa+lBr9Uqt7P4DG9nc7L7P1AwhAAAIQgAAEIAABCEAAAhCA6gL0+f5y9q4OUPX+6IXVf90FvvT8VANo
dD+AAKQfQADSDyAAAQhAAAIQgPIAyn6ppV//nvoPyVf3fgdIv34AAUi/fgAByALo1w+gvODvt1PoHf0SUb/+Lde1e7MBatdvAfQDCEAA0q8fQACyAPoBBCAA
6dc/QX/2PyJ263eA9OsHEID06wcQgBwg/foBBCD9+r2E9hLaAugHEIAApF8/gABkAfQDCEB9HiD7gfTrBxCALIB+/QBygPTrBxCALIB+AAFo/Xp6fl0ib/36
99TffX8BpF8/gABkAfTrBxCA9Ou3wPsFKPrz0QOv1m/+veffDcxq/RYAQOYPIABZAPMHEIAsAIDMH0AAyuqNXijzn3v+s//BSgfJAgDI/AEEIAtg/gACkAUA
kPkDKA2g4/3jcu6O/nx272zPY/6535fdF/39o5/HAgDI/AEEIAtg/gACkAUAkPkDKA+g08PdEnnr17+n/kPy1b3fAdKvH0AA0q8fQACyAPr1A6jvgYl+QP36
O/V3318A6dcPIABZAP36AQQg/foBNC9AP18fm+7RB6h7vwWu1b/1PI0GqFo/gACkH0AA0g8gAAEIQADSD6BxAP39wuPtza97LXDt56MPUPd+ANXq33peRgNU
vR9AANIPIADpBxCAAAQgAOkHUB5AW19KjX6p1b0fQGP7u52X2foBBCAAAQhAAAIQgAAEIAABCEB1Afp8fzl7Vweoen/0wuq/7gJfen6qATS6H0AA0g8gAOkH
EIAABCAAAQhAeQBlv9TSr39P/Yfkq3u/A6RfP4AApF8/gABkAfTrB1Be8PfbKfSOfomoX/+W69q92QC167cA+gEEIADp1w8gAFkA/QACEID065+gP/sfEbv1
O0D69QMIQPr1AwhADpB+/QACkH79XkJ7CW0B9AMIQADSrx9AALIA+gEEoD4PkP1A+vUDCEAWQL9+ADlA+vUDCEAWQD+AALR+PT2/LpG3fv176u++vwDSrx9A
ALIA+vUDCED69Vvg/QIU/fnogVfrN//e8+8GZrV+CwAg8wcQgCyA+QMIQBYAQOYPIABl9UYvlPnPPf/Z/2Clg2QBAGT+AAKQBTB/AAHIAgDI/AGUBtDx/nE5
d0d/Prt3tucx/9zvy+6L/v7Rz2MBAGT+AAKQBTB/AAHIAgDI/AGUB9Dp4W6JvPXr31P/Ifnq3u8A6dcPIADp1w8gAFkA/foB1PfARD+gfv2d+rvvL4D06wcQ
gCyAfv0AApB+/QCaF6Cfr49N9+gD1L3fAtfq33qeRgNUrR9AANIPIADpBxCAAAQgAOkH0DiA/n7h8fbm170WuPbz0Qeoez+AavVvPS+jAareDyAA6QcQgPQD
CEAAAhCA9AMoD6CtL6VGv9Tq3g+gsf3dzsts/QACEIAABCAAAQhAAAIQgAAEoLoAfb6/nL2rA1S9P3ph9V93gS89P9UAGt0PIADpBxCA9AMIQAACEIAABKA8
gLJfaunXv6f+Q/LVvd8B0q8fQADSrx9AALIA+vUDKC/4++0Ueke/RNSvf8t17d5sgNr1WwD9AAIQgPTrBxCALIB+AAEIQPr1T9Cf/Y+I3fodIP36AQQg/foB
BCAHSL9+AAFIv34vob2EtgD6AQQgAOnXDyAAWQD9AAJQnwfIfiD9+gEEIAugXz+AHCD9+gEEIAugH0AAWr+enl+XyFu//j31d99fAOnXDyAAWQD9+gEEIP36
LfB+AYr+fPTAq/Wbf+/5dwOzWr8FAJD5AwhAFsD8AQQgCwAg8wcQgLJ6oxfK/Oee/+x/sNJBsgAAMn8AAcgCmD+AAGQBAGT+AEoD6Hj/uJy7oz+f3Tvb85h/
7vdl90V//+jnsQAAMn8AAcgCmD+AAGQBAGT+AMoD6PRwt0Te+vXvqf+QfHXvd4D06wcQgPTrBxCALIB+/QDqe2CiH1C//k793fcXQPr1AwhAFkC/fgABSL9+
AM0L0M/Xx6Z79AHq3m+Ba/VvPU+jAarWDyAA6QcQgPQDCEAAAhCA9ANoHEB/v/B4e/PrXgtc+/noA9S9H0C1+reel9EAVe8HEID0AwhA+gEEIAABCED6AZQH
0NaXUqNfanXvB9DY/m7nZbZ+AAEIQAACEIAABCAAAQhAAAJQXYA+31/O3tUBqt4fvbD6r7vAl56fagCN7gcQgPQDCED6AQQgAAEIQAACUB5A2S+19OvfU/8h
+ere7wDp1w8gAOnXDyAAWQD9+gGUF/z9dgq9o18i6te/5bp2bzZA7fotgH4AAQhA+vUDCEAWQD+AAAQg/fon6M/+R8Ru/Q6Qfv0AApB+/QACkAOkXz+AAKRf
v5fQXkJbAP0AAhCA9OsHEIAsgH4AAajPA2Q/kH79AAKQBdCvH0AOkH79AAKQBdAPIACtX0/Pr0vkrV//nvq77y+A9OsHEIAsgH79AAKQfv0WeL8ARX8+euDV
+s2/9/y7gVmt3wIAyPwBBCALYP4AApAFAJD5AwhAWb3RC2X+c89/9j9Y6SBZAACZP4AAZAHMH0AAsgAAMn8ApQF0vH9czt3Rn8/une15zD/3+7L7or9/9PNY
AACZP4AAZAHMH0AAsgAAMn8A5QF0erhbIm/9+vfUf0i+uvc7QPr1AwhA+vUDCEAWQL9+APU9MNEPqF9/p/7u+wsg/foBBCALoF8/gACkXz+A5gXo5+tj0z36
AHXvt8C1+reep9EAVesHEID0AwhA+gEEIAABCED6ATQOoL9feLy9+XWvBa79fPQB6t4PoFr9W8/LaICq9wMIQPoBBCD9AAIQgAAEIP0AygNo60up0S+1uvcD
aGx/t/MyWz+AAAQgAAEIQAACEIAABCAAAaguQJ/vL2fv6gBV749eWP3XXeBLz081gEb3AwhA+gEEIP0AAhCAAAQgAAEoD6Dsl1r69e+p/5B8de93gPTrBxCA
9OsHEIAsgH79AMoL/n47hd7RLxH1699yXbs3G6B2/RZAP4AABCD9+gEEIAugH0AAApB+/RP0Z/8jYrd+B0i/fgABSL9+AAHIAdKvH0AA0q/fS2gvoS2AfgAB
CED69QMIQBZAP4AA1OcBsh9Iv34AAcgC6NcPIAdIv34AAcgC6AcQgNavp+fXJfLWr39P/d33F0D69QMIQBZAv34AAUi/fgu8X4CiPx898Gr95t97/t3ArNZv
AQBk/gACkAUwfwAByAIAyPwBBKCs3uiFMv+55z/7H6x0kCwAgMwfQACyAOYPIABZAACZP4DSADrePy7n7ujPZ/fO9jzmn/t92X3R3z/6eSwAgMwfQACyAOYP
IABZAACZP4DyADo93C2Rt379e+o/JF/d+x0g/foBBCD9+gEEIAugXz+A+h6Y6AfUr79Tf/f9BZB+/QACkAXQrx9AANKvH0DzAvTz9bHpHn2Auvdb4Fr9W8/T
aICq9QMIQPoBBCD9AAIQgAAEIP0AGgfQ3y883t78utcC134++gB17wdQrf6t52U0QNX7AQQg/QACkH4AAQhAAAKQfgDlAbT1pdTol1rd+wE0tr/beZmtH0AA
AhCAAAQgAAEIQAACEIAAVBegz/eXs3d1gKr3Ry+s/usu8KXnpxpAo/sBBCD9AAKQfgABCEAAAhCAAJQHUPZLLf3699R/SL669ztA+vUDCED69QMIQBZAv34A
5QV/v51C7+iXiPr1b7mu3ZsNULt+C6AfQAACkH79AAKQBdAPIAABSL/+Cfqz/xGxW78DpF8/gACkXz+AAOQA6dcPIADp1+8ltJfQFkA/gAAEIP36AQQgC6Af
QADq8wDZD6RfP4AAZAH06weQA6RfP4AAZAH0AwhA69fT8+sSeevXv6f+7vsLIP36AQQgC6BfP4AApF+/Bd4vQNGfjx54tX7z7z3/bmBW67cAADJ/AAHIApg/
gABkAQBk/gACUFZv9EKZ/9zzn/0PVjpIFgBA5g8gAFkA8wcQgCwAgMwfQGkAHe8fl3N39Oeze2d7HvPP/b7svujvH/08FgBA5g8gAFkA8wcQgCwAgMwfQHkA
nR7ulshbv/499R+Sr+79DpB+/QACkH79AAKQBdCvH0B9D0z0A+rX36m/+/4CSL9+AAHIAujXDyAA6dcPoHkB+vn62HSPPkDd+y1wrf6t52k0QNX6AQQg/QAC
kH4AAQhAAAKQfgCNA+jvFx5vb37da4FrPx99gLr3A6hW/9bzMhqg6v0AApB+AAFIP4AABCAAAUg/gPIA2vpSavRLre79ABrb3+28zNYPIAABCEAAAhCAAAQg
AAEIQACqC9Dn+8vZuzpA1fujF1b/dRf40vNTDaDR/QACkH4AAUg/gAAEIAABCEAAygMo+6WWfv176j8kX937HSD9+gEEIP36AQQgC6BfP4Dygr/fTqF39EtE
/fq3XNfuzQaoXb8F0A8gAAFIv34AAcgC6AcQgACkX/8E/dn/iNit3wHSrx9AANKvH0AAcoD06wcQgPTr9xLaS2gLoB9AAAKQfv0AApAF0A8gAPV5gOwH0q8f
QACyAPr1A8gB0q8fQACyAPoBBKD16+n5dYm89evfU3/3/QWQfv0AApAF0K8fQADSr98C7xeg6M9HD7xav/n3nn83MKv1WwAAmT+AAGQBzB9AALIAADJ/AAEo
qzd6ocx/7vnP/gcrHSQLACDzBxCALID5AwhAFgBA5g+gNICO94/LuTv689m9sz2P+ed+X3Zf9PePfh4LACDzBxCALID5AwhAFgBA5g+gPIBOD3dL5K1f/576
D8lX934HSL9+AAFIv34AAcgC6NcPoL4HJvoB9evv1N99fwGkXz+AAGQB9OsHEID06wfQvAD9fH1sukcfoO79FrhW/9bzNBqgav0AApB+AAFIP4AABCAAAUg/
gMYB9PcLj7c3v+61wLWfjz5A3fsBVKt/63kZDVD1fgABSD+AAKQfQAACEIAApB9AeQBtfSk1+qVW934Aje3vdl5m6wcQgAAEIAABCEAAAhCAAAQgANUF6PP9
5exdHaDq/dELq/+6C3zp+akG0Oh+AAFIP4AApB9AAAIQgAAEIADlAZT9Uku//j31H5Kv7v0OkH79AAKQfv0AApAF0K8fQHnB32+n0Dv6JaJ+/Vuua/dmA9Su
3wLoBxCAAKRfP4AAZAH0AwhAANKvf4L+7H9E7NbvAOnXDyAA6dcPIAA5QPr1AwhA+vV7Ce0ltAXQDyAAAUi/fgAByALoBxCA+jxA9gPp1w8gAFkA/foB5ADp
1w8gAFkA/QAC0Pr19Py6RN769e+pv/v+Aki/fgAByALo1w8gAOnXb4H3C1D056MHXq3f/HvPvxuY1fotAIDMH0AAsgDmDyAAWQAAmT+AAJTVG71Q5j/3/Gf/
g5UOkgUAkPkDCEAWwPwBBCALACDzB1AaQMf7x+XcHf357N7Znsf8c78vuy/6+0c/jwUAkPkDCEAWwPwBBCALACDzB9B//75/dMLxG8iTNrsAAAAASUVORK5C
YII=
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/icon.png' @'
iVBORw0KGgoAAAANSUhEUgAAAQAAAAEACAYAAABccqhmAAAEwElEQVR42u3drQ3CQBiA4fMYJAKFxNQhSAiMgCZVWDZhA2ZjARZAlw04kiP303sueW3TfPR7
VFNCiJzheJkktVlIPYYoAUASACQBQBIAJAFAEgAkNQdA7AKL5VpSo0WBAIAEAABIAACABAAASAAAgAQASQCQBABJAJAEAEkAkAQASQCQBABJAJAEAEkAkAQA
SQCQBABJAJAEAEkAkAQAJfU675MyQwAIAAKAACAACAACgAAgAAgAAoAAIAAIAAKAACAACAACgAAgAAgAAoAAIAAIAAKAACAACAACgP6/4O/HkBQgACAAAAAA
AgAAACAAAAAAAgAAACAACAACgAAgAAgAAoAAIAAIAAKAACAACAACgAAgAAgAAoAAIAAIAMq/4IAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAhAgAAABAAAAAA
AQAAABAAAAAAAQAAABAAAAAAAQAAABAAAAAAAQAAABAA/IYAEAAEAOVf8Ol5SwoQABAAAAAAAQAAABAAAAAAAQAAABAAAAAAAQAAABAAAAAAAQAAABAAAAAA
AQAAABAAAAAAAQAAABAAAAAAAcAzAAAAAEAAsOD5FxwQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAwRAAAAAACAAAAIAAAAAACAAAAIAAAAAACAAAAIAAAAAAC
AAAAIAAAAAACAAAAAAAAAAAAFry9BQcEAAQAAABAAAAAAAQAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAMCC9xcgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAFhwQvQEBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEsMAAAAQAAAAAAEAAAAQAAAAAAEAAAAQAAAAAAEAAAAQAAAAAAEAAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAA
woJbcAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABALDAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAADBEAAABAue7X
XdHG0+Zrpe+v9eY+XwAAQAAAAAAEAAAAQAAAAAAEAAAAAAAAAAAAAAAAAAAAAADoDYDYAyDNOQB4CAQAAEgAAIAEAABIAACABAAASAAAgAQAHwSp60UhL8r0
nQ+CAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAXR22K3WcPwYBgAAAAAAIAAAAgAAAAAAIAAAAgAAAAAAIAAAAgAAAAEkAkAQASQCQ
BABJAJAEAEkAkAQASQCQBABJAJAEAEkAkAQASQCQBABJAJAEAEkAkAQASQCQBABJAJD0KwCxE7uApHoLqccQJQBIAoAkAEgCgCQASAKApNYA+AALIflZqip2
dgAAAABJRU5ErkJggg==
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/items.png' @'
iVBORw0KGgoAAAANSUhEUgAAADwAAAA8CAYAAAA6/NlyAAADKUlEQVR42u2avU4cQQyAeQ8egkg8QCooTqlIFzqU7iQKKpQmVYQEShUaaioa6jwBgg7RhoKO
vMDVE/kkI8vn35ndzZ0YSxZ7s57F33h+fL7d2uoynny/nRX6l18P/X9Mme1uF0u1fj8vrwvViBMc3HPw+PSsgEZhXWAA+vt8b6oEDYAPTy8lAm1F13IQYSPQ
j3sfC6r0eQV4cbXzBkivJWAOGYWWNAprQVM4TZsinAW+OPhQLI3CatAp4Owa9mA16EyENdBPn78uldtDG4WTPoc3Lm2jgodwSNrWuoYlUNFxAk1tzD7WtJag
6cMkHWqX9p5bLdbGZR1L63gOh4FrzuEuXTZAstM4ax9JUrR7XgorCWSDoKG1nF37EVh0gKalmg0fHNqegT08Olm1/72/UyTVHhbNmnh0KLDmvGU7KqwGnU0V
tUh50YJ7OHsyUzkM+3rxTbym0BSs/JmL1xI0dTzylbJ2jzBhI9G1gKNRbjnPM31d2Cmm9BSw0X1n9E2rNVPLnBYp2Npk3bOfIi19V+lvz/W7BATO06Ht1/br
JzgPX/yj0FH7bEWldoDMwp0GAIYRYIRFe6tPBqC2Tg5+wL0UdCbCaIvqAUed54OB56s1SFJZlsK76y2yJjGqCAuq9W2JMAJbgyRBhqPsAVNHERRhtTWWjXDN
lNZsm6Nr2Q0R4ZZNKwU7ZiqY3aVrZZTo9jJwly7vU6Q6l1XlnGS9ZwtsGVheEfEKfpG/TZvisnx6PgtXFXnNWKvwtxT9hsi/ReCVujEDl2C1X/4pdBSWQ9dE
WEorTWApuhKwBcuhORCOegR4tAiLDhtTO/OOx5QRxiUVBpYgpXc2sN1Saj/VGk5tWtl3NrL22m5s/QC38Wlo9hzu0qVLPvWLtqcrC0R+3dwVqpZNtN2S59dF
AVVTP6+9qnZEHEYHQCUAasMHh7ZnYL/Mf5TqXJdC0hTOg+ZOW85btk2wFBjOOA5J26QpzYE1aC1SXrTgHp6/mamswtZmQtbU1qCp494alvoNAtsCbEW61ena
vi5sK7AGPTVs+h2PWljvmFrbdzxagf9HrXuoQd0o6YV8R/4BOE84VRpwP/sAAAAASUVORK5CYII=
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/items@4x.png' @'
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
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/mobs.png' @'
iVBORw0KGgoAAAANSUhEUgAAAEgAAAAeCAYAAACPOlitAAABR0lEQVR42u2WMQ7CMAxFcwZGFpbOFIktCwKJlYGVgb1HYOEuXIRrcJugVgpKQxzboQ1K6y9Z
ovQlsh+hoJSTWlcmVApICbyKhMVDzUALS+K580YF3R9Nr7CGuHwOQX5PmCAKryz4OtYf0L6GGuLyOQT5vWCCqLwKmXRPxRB8TkHUE0TlewPvztuuqIKofE5B
bj8UQRg/2ROE/ShR+W7B6aKDBTXE4d0HuF+hxri8vef3ggmi8l1D0MDQAFx+TEFQP9Cp4PJZBI3JtwmxsT+KXF5BDZXMDypIHzYmVCXz3HlJgqBraHMKn3t/
jkwKnzwANtS/9k/9sKKSqtXatAVdx9iUNWPuH+Og+9gaiUQikUgk08712Ri3xAgghiKKw05aTmjwFKHFC1pUy69B3fdS+VmcntQSQXP4qnGHnZUcm/q2N7H6
lS81b2eCgbSRc5IxAAAAAElFTkSuQmCC
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/mobs@4x.png' @'
iVBORw0KGgoAAAANSUhEUgAAASAAAAB4CAYAAABSKS+uAAADVklEQVR42u3cMU4jQRCG0TkDIQmJY4xE5gSBREpASkDOEUi4CxfhGtxmiHFgazRT3VXt90mT
7a5/eqffSg52mha2P+zmyGcKzn77M+2fGld9vxfIfvsBBCD77QcQgFwA++0HUN0XJvoHtN/+Svur318A2W8/gADkAthvP4AAZL/9ABoXoK/vj1VP7xeo+n4X
ONf+te9Tb4Cy7QcQgOwHEIDsBxCAAAQgANkPoH4AHX/g7/P+33Nu4LlfH/0CVd8PoFz7174vvQHKvh9AALIfQACyH0AAAhCAAGQ/gPIAtPXTGqBq+wFUC6Ds
X0Jn3w8gANkPIADZDyAAAQhAALIfQHkBeni9P/lkByj7fgDVAmjp+5MNoN77AQQg+wEEIPsBBCAAAQhA9gPIl9C+hAbQCF9CT8FV3w8gANkPIADZDyAAAQhA
ALIfQP0Aenk7hD7RL1C1/Uv/A7S1z9YvWPX95z5v7fvSG6Ds+wEEIAABCEAAAhCAAAQgAAEIQO0AOv4Ljb7A0Reg+n4A9d2f/X0ZbT+AAGQ/gABkP4AABCAA
AQhAAAKQ/fb3uBBb750aV26/C2A/gAAEIPvtBxCAXAD7AQSgXvun6BfIfvsvaT+AvED22w8gALkA9gPIfi+Q/fYDKCtAh6e7OfKx3/5L2l/9/gLIfvsBBCAX
wH77AQQg++13gS8XoOjfH33g2fY7/9rnXw3MbPtdAAA5fwAByAVw/gACkAsAIOcPIAC12ht9oZz/2Oc/+j9YzUFyAQDk/AEEIBfA+QMIQC4AgJw/gJoBtLu5
nU890b+/9d7Rfh7n3/bzWu+L/vzeP48LACDnDyAAuQDOH0AAcgEA5PwB1A4gSZIkSZIkSZIkSZIkSZIkSZIkSZIkSZIkSZIkSZIkSZIkSZIkSZIkSZIkSZIk
SdLy3n8+5jWPE5QEIEkAkiQASaoPTDagqu2VAAQgAEkAApAEIAABSBoRnK0v+GiASgACEIAkAAFIAhCAACS1AOhqd/3vWXtBl/55o++XAAQgAEkAApAEIAAB
SOoBjseX1BKAACQByAMgCUAAkgDkAZAEIABJAPIASAIQgCQgtb6wwJEABCAASQACkAQgAAFIWt7+83Hu+Vz6fglAAAKQBCAASQACEICkDfoD69gbqdWXa5EA
AAAASUVORK5CYII=
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/props.png' @'
iVBORw0KGgoAAAANSUhEUgAAAFAAAABkCAYAAAAR+rcWAAAE6klEQVR42u3cv2scRxQH8PsrgoxxL4SCBIptkH0oJFazEOQIpZEPG9weuHAVLkWaQEAQ1KRJ
YwTG4Eq1RVIEkyJqUqVIiAuV+gdcPzNHJjy9zOz7MbN7d7r34Iulux1J+/Gbnb09aQeDTO29aABnoKzR6T7gaMd/fvQZ4GjH7xxPAGfQV1E4LSSF00JSOC0k
hesVksPjEDk8DpHD4xA5vE4RKdLtyd1ppIgUaXg0nEaKSJE+Hm9OI0WkSOvj0TS9IKaAOECMmALiADFiCogDxIgpIA6wGqJ02uYinba5SKdtLtJp2xki7jgO
K7UN7jgOK7UN7jgOK7UN7jgOK7WNd+CsO7AEUbv6ao6BmtV4pnhWROspjHQV1p7KzBRPezzkzgOlq28OUbr65hB7WX39lUi+fvjxJdBUQbS+Dta+HrbicYgW
ODPkZH8TcLSd/KxZBxzt+O8O7wCOdvy4WQccDd7Zr3+UIwa0r+7eKAJsNj8qAnw8vFUE2GyuiAApHgcoQoxwEdHagRHR2oER0dqBEbF06poAl6EDLXgiyGU5
BmKMR0+fs2B0GxGeFpHiaREpnhaR4nXVhckvFqYtnrr4WBjC/fBh2uKpi4+FIdz4MG3x1MXHwhD++69cmbr4WBiSGxc6S5OBl5eXl5eXl5eXl5eX17Wq5vg+
4Fi+xt7xY4hZWjgNJIXKAfYJCv+MYSZ4f+0+gdzn0m6TPtYl3vufNqAEUTWW675FAox4MRZE1X8ARaIdyCFiGGnafp5nX38PIaWAlw+3TYB4vAmwtAtr4FFE
KWq4eJrqwLHwijgdLx5bgldrFaZ4ESyHmtr5mLDjMdL3h1PjNe8tDzZGq1m48FzXpzG7X4yAJvV4284P11aS74fgx7sYfwUxFSte3+eCYUdz6WO8l5eX13Jd
ONi6CSVxwK2bcPT0jikOSADHzWoWK/WcA3oH+jFwrjuwbUp7B/oU7hdwkRaRb0+bop9L9au8tY6BX36yAtJ0jUcBpaAU7fyo4RGlpzFtUzigvHo+FIdD/G13
B3BqAHKIOTS2E2scA2sCBrDLd7+DBVGCl4JsA0uBmgFph2JAmoufD6bRTGOKRjG1gNzn2u7LApYeA1MdGAE1HZhCk3ahBCv1mLb7/oc4b1M44KXSdfdxYNkF
JQcoWVC6WkS0eBiIi/S0pdcpXPs0xgI43ZfxNrSlbaz/fYiXl1etOnmwAalIx+cWLen4yeEEUlloPCkit/Jb8RYCkcPjEKXnn1a8uUaU4uUQtSfxVry5RNTi
UUTrKyErHoeo/YPtmeDFWPFirHg5xBxep4h/n78GS+L487NjsCSOv/jzF7CE269O0RywA8Cd0WSaHBh9ngLG53Ng9HkKGJ/PgdHnq11QsFxUuI6AkjsWxW2K
Lu3nABd5CkegtfFJa9j3Rt7s7rRGCkhvm6IFDNcjcbSAo09Xr8QBFwWw1hSOcOF9kRLAML4EMIyXAhYfA+mV4BqAi9aBRavwMgNqEKv8igceO2q2wJL/vve9
VbAkjj94sAWW+JVbLy8vLy8vLy+v6oX/ZJ678cLbgw2w5Frj4Zs2cHe+CBjhpZ/mXwf0Dqw3hQf/3rxb+rVT25aOn8tqmn0Iqb1TDlgZMHfreS7XDjD3C+I0
3oEtgN+8PZym7WMHrNyBPoV9EcnjSREdsAVPglg6/RYV8APFDX/FTWOM0gAAAABJRU5ErkJggg==
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/props@4x.png' @'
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
A+3R/KrCg6yaAAAAAElFTkSuQmCC
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/tileset.png' @'
iVBORw0KGgoAAAANSUhEUgAAAEAAAABwCAYAAACuE3ZzAAAJI0lEQVR42r1Xr8ttVRCdv8FiNZhM5qdNDAYRTA9BRAwigkkELcJDiw8UjIrwwCwYDP4BNptg
EEwGEaNYTEfOhbnMN99aa2b2Od8Lm3vO2XvPzzVr5toTz762PXnvrS3/PvXSR5dftuL+fie+7895uVyk63Et5JMhQyaG7WdzACZ3mXEoiF1ZzFkaACZQGbHi
8CQgap+dU/ayJJnKQOWsyuCq85WuI2hFy7rGxYh2lR6B8UpAV/RZp26YwwqK1bku3FdJDpUARECHPKbOTLM3QVR3r3vWFOTPzhC6w2A7hfNqSRirv6PkMoH9
KmLO6ESQA1DkOsoqGJ4x+MRuEEl5Vbat1Fsn050AqrvxeYKczpQZE21ssjtrolOG5QxOO8Nq1ksSnApimZi2z7tekTv82VaNmhAQO9vp093utBpsy9liBHhk
MMlQd3lHkHAWuuzoxHYmxI/0evYXvZJpz7z7aNvX85/+uPlzZz39xpfyvTqP1m5DXtX9/Qzb278jO/3bftemBjGFbmzH0U6QVEKQru7dfF8iADmTv/k9lr0Y
MBWcLkJiFlGGu4jyZWcYNi2hCMH9Od9F78iRM8rOjjp1BPJIzqSej9jmvtkq4eXgoG+dQDIyZQ6fFfArB7CaruDHamrSHRiZxRLpys4dI8pQPGBdZ6vMdutR
Qf3M7HZl25FsTZbq190gT/UhDsl+QARMg7Lags5icoYmNidABFQs69HLQqs5oJofzmL1ZRKMjqC6j4ayZ1XvUTbqFiio0w5wJDC20qoYOs40eML4apBSybgE
YNK2qppiXaF6RsGrOlK3zMpR+C5q8exh5czpMsuzCVQVDFHLU39hEbGuDlFVN1K22G8/Pdzy+vmHDy+/f/767Yb21fI7LsN/0ZmuLLUfzyBd1bKOIiW4uxcD
shIUdKeSo2T6nqGsdy5G5fs3FohK3sTJjKoqqEqH/5rKUHbWncnKkAGdTExKDZVUvtcJQrbfujXcrUcWtGgkQlEnKJMar4JzRYCCMnIiOtAxHpWA6+lmrCoJ
lUQVyP3XFOQQw06gzuofOcUCr3gmf+smxn3blylyi8YpjjjSxrLjnQyvLhQImzgSf6t+r9h72k7ZuQpJzP5bcwDKqkJERSyrM0UnYzGYKCGT9io5oGJhRjAT
9lZdIDu7Okcg1MTAWdUBVup7muXMM4rMGFJX9dtqD522sC5xumzEMSvlg8olfreqZ69Cr5sZ1DpVoPLAVREtG5vpKLzSzirF1UCi9FTlEJE1RcklAMowlYUK
6uqddRj2R0vNEGoyVSP3NQCvfPHi9vqjVzf/9Wdf+/sLHz93eY6/8U48H8/l9/wdyUDy8rloE/qObEby9z1DxkdBeT8K9X3mcD6Lvsd3XznI+XzU63LRPkqW
v/uzscyzjCPB6h7aRxnNAUJoYPpUoFHwYsBMOYKyyZzKTit0sGzlfVZmGSkq4CqIVwSwDHcyGSOKjGd8guDMjGRlk5GDMs3Kz302ZWg2Lr6rGkUBjWWW5bD6
RmTLiJChEnHEjQCorCLnO7Dqlg7KkOIBVRIoyKq0fc+y8ahmmUIF7cr4jDBWPhnKCEldZMTM+7Oxno5aUoYTU9YhI2SQYm5WQqr1ITLNeqwaVFSdoWx2Fxuq
JiWkAo5QjJBsqDd2jEaEVcE5G1PVNAtAZSeylRGtZRiyGlUwY92gGmAU7FmXQB1I8U5lj1UXq1Gz09O7M39Gh3JA/Rdh9iCOM0R0rCfngFT8kGWxP1vd94or
WCKVTJsQWXYgt5RqElRtlHWIqlswhmflc4sEWY11ahTNCkwp+4eo+nWnmzBkoW4GA/DNV/e3zx++fFnff/fO5Xf/xla1z1aUvT9nmf4t/vrye+x+3HNfmK1Z
hrkS5TAysFLAvkVZSl8MAgqWn1MJQYm9FYDOYZVVtcdkVUFAZ9h5ZKPSm88ag1M87GcYEtC51VJBEM66UGCqb6z0TNVUhBorARRhZkxVbihT8U6+j5CEdCjd
VkWIGVXVroJ8t8RyIlR2FWco+dY1QKGj0wFQAGLJrHSbfAYFnpXoDQ7oGNAhrRUHUPuqMlrZq9pkPmOKSTuOq5qdBJBBt6OfzROdFmmst3dIK+9XkGZZYuhR
hKvsycnzwEASVAxfZbLjRFUOOVNMviK93PdRG6UloCY8xORVrVcszIzKzqpkTPgJjdijAEwYelrnVXa7KOokhAXcujCuho8uYXUYeoouNjl2gmYVWSniY8TC
ZOR6ZWRbIYxNe6xclD3WIaZqzOwELhrSKSv1t1bJiAFVf6CuJfDe+59saL359geXhfYefPY1PO97fhetfd/v+2/Ug3T6t/iLvjF7kB5/N+Y8EhS/5Xf2nJWi
4EWZOVA5WPGZBRDpcNn52ZDhUbDKdoUUhgCkLxrVQRrLNrrPvl8RgGCkYMyEqkAw43OwoxxVgl1kse++jEU0ZxYhJNcY4xC2nx1GGVsNOpKDEGfKSISE7LCC
ZFTGjFVIU+SI3lntq+BYt6aQURVXxHsKijk4KlAd8q1gH89ZbilZESMQZaw6qxxgmUeOskQsc4Cqs0xMOWMK3owjWGZVa1O9HwW2EzhjvVhlTTmr5DD270C6
KhFUUgq9Vw7o9PPOEFPdVRmtliLAPEBVZJqTaYitV1pSFaBJq62groi1oyvesy5ZVL2++t9QtUtUbpN2q9qqss8YSXUgikbb/K2aH5jD1dSn2l412d4IwEoN
VuNsFwUK6ugsgn5ndFb/Cu0I+aB/bRV8u2XTnVA7yYp8dgsBf/z9z5bXL7//tf3737ahPbWmd3Y97P6K/okuX9ZRxi7ngHXOnekUk+n+KH2+Z0eVVM7F72cG
wPXHwCvkxjPxGy0BZuwqNDtZqfR073YSdqME4oVuZs/M4l2uyn7r1H+nvo84OJE9TVAZgHxwhcnPRkkHwvt7LqsVOyxfykTSEYqyospqpS0eOava/K02iJAw
UeblggI3zdA0+CiZjIhvBAA5rkoit5IIxwkyKoenLRSVSXXXJgTWhRkzpHOvm8WzCNOY8jOJLaKJ6VADTHfIYuSpBiQ7q4dPoD05U2X86L49rqEGZYvBncF+
ZXAq54Aj4+VdDS/d4J5RpjY1lNXtdNaflEBn2lNnsp2xa/0PCQqjqqQD8x8AAAAASUVORK5CYII=
'@.Replace("`r",'').Replace("`n",'')

WB 'assets/tileset@4x.png' @'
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
'@.Replace("`r",'').Replace("`n",'')

Write-Host ''
Write-Host ("  $($script:count) fichiers ecrits ({0:N0} octets)." -f $script:bytes) -ForegroundColor Green

if ($NoPush) {
    Write-Host '  -NoPush : git ignore. Terminez avec "npm install" puis "npm run dev".' -ForegroundColor Yellow
    return
}

# ------------------------------------------------------------------
#  Envoi vers GitHub
# ------------------------------------------------------------------

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host ''
    Write-Host '  git est introuvable. Installez-le : https://git-scm.com/download/win' -ForegroundColor Red
    return
}

if ([string]::IsNullOrWhiteSpace($RepoUrl)) {
    Write-Host ''
    $RepoUrl = Read-Host '  URL du depot GitHub (ex : https://github.com/moi/steelrift.git)'
}
$RepoUrl = $RepoUrl.Trim()
if ([string]::IsNullOrWhiteSpace($RepoUrl)) {
    Write-Host '  Aucune URL fournie : envoi annule. Les fichiers sont ecrits.' -ForegroundColor Yellow
    return
}
if ($RepoUrl -notmatch '\.git$' -and $RepoUrl -match '^https?://') { $RepoUrl = $RepoUrl + '.git' }

Write-Host ''
Write-Host '  Envoi vers ' -NoNewline -ForegroundColor Gray
Write-Host $RepoUrl -ForegroundColor Yellow

if (-not (Test-Path (Join-Path $root '.git'))) {
    git init -b $Branch | Out-Null
} else {
    git checkout -B $Branch | Out-Null
}

if (-not (git config user.email)) { git config user.email 'steelrift@local' | Out-Null }
if (-not (git config user.name))  { git config user.name  'Steelrift' | Out-Null }

git add -A
git commit -m 'Steelrift : jeu de survie 2D, solo et multijoueur P2P' --allow-empty | Out-Null
git remote remove origin 2>$null | Out-Null
git remote add origin $RepoUrl
git push -u origin $Branch --force

if ($LASTEXITCODE -ne 0) {
    Write-Host ''
    Write-Host '  Le push a echoue. Verifiez que le depot existe et que vous etes authentifie' -ForegroundColor Red
    Write-Host '  (GitHub CLI : gh auth login, ou Git Credential Manager).' -ForegroundColor Red
    return
}

$page = ''
if ($RepoUrl -match 'github\.com[:/]([^/]+)/([^/]+?)(\.git)?$') {
    $page = 'https://' + $Matches[1] + '.github.io/' + $Matches[2] + '/'
}

Write-Host ''
Write-Host '  ------------------------------------------------------------' -ForegroundColor DarkGray
Write-Host '   Envoye. Il reste deux clics :' -ForegroundColor Green
Write-Host ''
Write-Host '   1. Settings > Pages > Source = "GitHub Actions"' -ForegroundColor Gray
Write-Host '   2. Actions > "Build & Deploy" > Run workflow' -ForegroundColor Gray
if ($page) {
    Write-Host ''
    Write-Host '   Le jeu sera en ligne ici :' -ForegroundColor Gray
    Write-Host ('   ' + $page) -ForegroundColor Yellow
}
Write-Host '  ------------------------------------------------------------' -ForegroundColor DarkGray
Write-Host ''
