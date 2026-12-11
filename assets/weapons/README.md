# Import 3D Roblox Studio (`WeaponModels`)

Tous les fichiers `.glb` de ce dossier sont déjà **nettoyés, orientés** (`-Z` devant, `+Y` haut), **calibrés** pour la visée à la mire et **nommés** pour les skins.

### Étapes rapides dans Roblox Studio
1. Ouvre **Avatar → Import 3D** (ou **Home → Import 3D**) dans Roblox Studio.
2. Sélectionne les 11 fichiers `.glb` (`M4A1.glb`, `AK47.glb`, `HK33.glb`, `HONEY_BADGER.glb`, `SKS.glb`, `MAC10.glb`, `STERLING.glb`, `BARRETT50.glb`, `SHOTGUN.glb`, `G34.glb`, `KARAMBIT.glb`) et importe-les dans le `Workspace`.
3. Ouvre **View → Command Bar**, colle tout le contenu de `SetupWeaponModels_CommandBar.luau` et appuie sur **Entrée**.
   - Le script va déplacer les 11 modèles dans `ReplicatedStorage.WeaponModels` et appliquer automatiquement tous les attributs `SkinSlot` (`Primary`, `Accent`, `Steel`, `Tritium`, `Glass`) et `Role` (`Body`, `Bolt`, `Magazine`, `IronSight`).
4. Publie le jeu (**File → Publish to Roblox**).
   - Tous les joueurs verront les modèles `.glb` importés d'origine, sans dépendre d'`EditableMesh`.
