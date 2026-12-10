![FLOKO WAR — A Roblox Military Shooter](assets/floko-war-cover.png)

# FLOKO WAR

Jeu FPS Roblox compétitif et coopératif développé avec **Rojo** et **Rokit** :
- **Match à Mort par Équipe (MME)** & **Mêlée Générale (FFA)** contre joueurs et bots IA en tenue Nike Tech.
- **Défense Tasty Crousty (Mode Vagues / Tycoon)** : protège le **Tasty Crousty** au centre de la map contre les vagues de **Flokos**, achète des armes sur les murs et améliore ta base sur les pads Tycoon au sol (barricades 3 niveaux + barbelés, jusqu'à 4 tourelles automatiques, friteuses génératrices d'argent passif, réparation et amélioration d'armes).
- **Double économie & Farm** : Cash de partie (`$`) en Défense Tasty Crousty + **Floko Coins** persistants (`DataStoreService`) gagnés dans tous les modes pour débloquer des skins d'armes dans l'**Arsenal 3D**.
- **Arsenal 3D & Progression** : aperçu 3D rotatif (`ViewportFrame`), vignettes 3D de la classe équipée (`[1]`, `[2]`, `[G]`), grades XP (niveaux 1 à 55) et maîtrise par arme.

## Afficher la couverture dans Roblox Studio

1. Dans Roblox Studio, ouvre **View → Asset Manager → Images** et importe `assets/floko-war-cover.png`.
2. Copie son **Asset ID** (ex. `rbxassetid://1234567890`).
3. Colle-le dans `src/shared/GameConfig.luau` dans `GameConfig.Branding.CoverImageId`.

## Structure du projet

- `assets/floko-war-cover.png` → couverture officielle **FLOKO WAR**
- `src/server/` → synchronisé dans `ServerScriptService.Server`
- `src/client/` → synchronisé dans `StarterPlayer.StarterPlayerScripts.Client`
- `src/shared/` → synchronisé dans `ReplicatedStorage.Shared`
- `default.project.json` → configuration Rojo (`floko-war`)
- `rokit.toml` → version Rojo (`7.7.1`)

## Démarrer en local

1. Installer les outils (première fois) :
   ```powershell
   rokit install
   rojo plugin install
   ```
2. Lancer Rojo :
   ```powershell
   rojo serve
   ```
3. Dans **Roblox Studio** : **Plugins → Rojo → Connect**, puis **Play (F5)**.

## Commandes

- `Z Q S D` / `W A S D` : se déplacer (`Shift` : sprint / stabiliser la lunette sniper)
- `C` / `Ctrl` : glissade (*Slide*) ; `C` / `Ctrl`, `Espace` ou `Clic droit` pour *Slide Cancel*
- `Clic gauche` / `Clic droit` : tirer / viser (*Iron Sight* ou *Lunette Mil-Dot*)
- `R` : recharger
- `1` / `2` (ou molette) : arme principale / arme secondaire
- `G` : lancer une grenade (maintenir pour cuire)
- `E` : acheter une arme / munitions sur un mur en mode Tasty Crousty
- `M` : ouvrir l'Arsenal 3D
- `Tab` : tableau des scores
