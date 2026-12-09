# Floko War

Jeu FPS Roblox style Call of Duty développé avec **Rojo** et **Rokit**, incluant les modes **Match à Mort par Équipe (MME)** et **Mêlée Générale (FFA)** contre des bots IA en tenue Nike Tech, un **Arsenal** multi-catégories, des grenades, des modèles d'armes avec *iron sight* jouable et une lunette sniper Mil-Dot.

## Structure du projet

- `src/server/` → synchronisé dans `ServerScriptService.Server`
- `src/client/` → synchronisé dans `StarterPlayer.StarterPlayerScripts.Client`
- `src/shared/` → synchronisé dans `ReplicatedStorage.Shared`
- `default.project.json` → configuration de synchronisation Rojo (`floko-war`)
- `rokit.toml` → fige la version de Rojo (`7.7.1`)

## Démarrer en local

1. Installer les outils du projet (première fois) :
   ```powershell
   rokit install
   rojo plugin install
   ```
2. Lancer le serveur Rojo :
   ```powershell
   rojo serve
   ```
3. Ouvrir **Roblox Studio**, ouvrir votre place, aller dans **Plugins → Rojo → Connect**, puis appuyer sur **Play (F5)**.

## Commandes

- `Z Q S D` / `W A S D` : se déplacer (`Shift` pour sprinter ou stabiliser la lunette sniper)
- `C` / `Ctrl` : glissade (*Slide*) ; rappuyer sur `C` / `Ctrl`, `Espace` ou `Clic droit` pour effectuer un *Slide Cancel*
- `Clic gauche` / `Clic droit` : tirer / viser (*Iron Sight* ou *Lunette*)
- `R` : recharger
- `1` / `2` (ou molette) : arme principale / arme secondaire
- `G` : lancer une grenade (maintenir pour cuire la grenade)
- `M` : ouvrir l'Arsenal en partie (changement de classe au prochain respawn)
- `Tab` : tableau des scores
