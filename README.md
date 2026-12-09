# jeu rblox

Projet de jeu Roblox configuré avec **Rojo** et **Rokit**, prêt pour le développement local et la collaboration sur GitHub.

## Structure du projet

- `src/server/` → synchronisé dans `ServerScriptService.Server` (scripts serveur)
- `src/client/` → synchronisé dans `StarterPlayer.StarterPlayerScripts.Client` (scripts client)
- `src/shared/` → synchronisé dans `ReplicatedStorage.Shared` (modules partagés)
- `default.project.json` → configuration de synchronisation Rojo (laisse `Workspace` et `Lighting` libres pour vos décors 3D dans Studio)
- `rokit.toml` → fige la version de Rojo (`7.7.1`) pour toute l'équipe

## Démarrer en local

1. Installer les outils du projet (pour un nouveau collaborateur) :
   ```powershell
   rokit install
   rojo plugin install
   ```
2. Lancer le serveur Rojo :
   ```powershell
   rojo serve
   ```
3. Ouvrir **Roblox Studio**, ouvrir votre place (ou un Baseplate), aller dans **Plugins → Rojo → Connect**.

## Collaboration (Git + Team Create)

- **Code** : travailler sur des branches Git et fusionner via Pull Requests sur GitHub.
- **Décors 3D / Maps** : éditer directement dans Roblox Studio (Team Create).
- Ne pas connecter deux sessions Rojo en même temps sur la même place Team Create.
