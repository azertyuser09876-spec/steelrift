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
