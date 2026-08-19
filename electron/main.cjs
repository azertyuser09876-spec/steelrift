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
