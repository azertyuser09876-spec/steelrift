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
