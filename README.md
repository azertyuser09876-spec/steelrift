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
