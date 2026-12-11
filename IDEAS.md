# Boîte à Idées — Projet FPS Roblox

Ce fichier sert à noter **à la main** toutes nos idées d'améliorations, nouvelles mécaniques, armes, ajustements ou bugs.
Quand on veut que l'agent IA implémente des idées, il suffit de lui dire :
> *« Lis `IDEAS.md` et implémente les nouvelles idées cochées / prioritaires »*

---

## Comment écrire ici ?
- Ajoute une ligne avec `- [ ]` pour chaque nouvelle idée.
- Quand une idée est implémentée dans le jeu, elle passe en `- [x]`.
- Tu peux ajouter une priorité si besoin : `[Urgent]`, `[Moyen]`, `[Plus tard]`.
- Si vous éditez ce fichier directement sur GitHub (icône crayon ✏️), pensez à faire `git pull` en local avant de coder.

---

## Corrections & Ajustements
<!-- Note ici les retouches à faire sur l'existant : HUD, visuels, sensations, textes, équilibrage -->
<!-- Format conseillé : - [ ] [Zone] Ce qui ne va pas -> Ce qu'on veut à la place -->
- [x] [HUD] Trouver et valider un style de HUD qui nous plaît *(Refonte épurée FLOKO WAR inspirée de la couverture : acier/blanc craie/braise orange, quasi zéro cadre opaque)*
- [x] [Arsenal] Faire en sorte que les armes sélectionnées s'affichent dans l'arsenal *(Aperçu 3D rotatif `ViewportFrame` + 3 vignettes 3D de la classe équipée avec skins)*
-[] le début du mode zombie est difficile, alors que ça devrait être l'inverse, réquillibré la difficulté du mode zombie, quelques zombie dans le premmier niveau et plus on avance en "vague" plus il y a diverse zombie et en plus grande quantité, Au niveau 10 on a le boss zombie tasty crousty avec une barre de vie en gros en haut de l'écran comme dans minecraft avec l'ender dragon, il spawn seul mais à bcp de point de vie ce qui le rend difficile à battre.

## Armes & Équilibrage
<!-- Exemples : nouvelles armes, accessoires, skins, recul, dégâts, grenades -->
- [ ] *(Écris ton idée ici)*

## Mouvements & Gameplay
<!-- Exemples : double saut, crouch/accroupi, killstreaks, réanimation, régénération de vie auto -->
- [ ] *(Écris ton idée ici)*

## Modes de jeu & Map
<!-- Exemples : Match à mort par équipe (TDM), Domination, système de manches, tableau des scores (Tab), spawns dynamiques -->
- [x] [Système de farm] Ajouter une économie / progression de farm dans le jeu (gains par éliminations, vagues, améliorations) *(Double économie : Cash `$` de partie + Floko Coins persistants `DataStore`)*
- [x] [Mode Zombie / Tycoon] Mode survie par vagues où l'on démarre façon Tycoon : améliorer sa base et ses défenses entre les vagues pour protéger le **Tasty Crousty** contre les vagues de **Flockos** *(Bâtiment Tasty Crousty + pads Tycoon Barricades/Barbelés, 4 Tourelles auto, Friteuses farm passif, Réparation, Boost d'arme)*

## Interface (HUD), Effets visuels & Sons
<!-- Exemples : sons de tir/rechargement/hitmarker, killcam, minimap, menu de sélection de classe, animations -->
- [x] [Références HUD] Dossier [`idees-hud/`](./idees-hud/) créé le 11/12/2026 avec 12 captures de jeux Roblox (*Hypershot*, *Arsenal* et FPS tactique) pour s'en inspirer et concevoir notre propre HUD style Roblox *(Refonte Hybride Roblox Pro appliquée : thème lumineux avec relief 3D, score + killfeed en haut à droite hors boutons Roblox, avatar + barre de vie à traînée en bas à gauche, pile d'armes 3D en bas à droite, lobby façon Arsenal, grille Arsenal 3D et sélection d'équipe en losanges)*
- [x] Refaire le modele des armes et créer des catégories, pompe, pistolet mitrailleur, pistolets, grenades, intégrations de skins 
- [] Faire une annimation de mort, comme dans call of duty ou autre jeu de fps, un écran qui s'assombrit avec des taches de sang autour de l'écran comme une vignette.

## Bugs à corriger
<!-- Note ici ce qui ne marche pas bien pendant vos tests dans Roblox Studio -->
- [x] [Viewmodel / Main] La main n'est pas réaliste : elle apparaît à l'envers *(Bras Nike Tech gris orientés par `CFrame.lookAt` + montre tactique + gants/pouce/doigts articulés)*

## Idées en vrac
<!-- Tout ce qui vous passe par la tête sans réfléchir à la catégorie -->
- [ ] *(Idée libre ici)*

