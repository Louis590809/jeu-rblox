--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)

type WeaponId = WeaponConfig.WeaponId
type WeaponStats = WeaponConfig.WeaponStats
type CombatFeedbackPayload = WeaponConfig.CombatFeedbackPayload
type AmmoSyncPayload = WeaponConfig.AmmoSyncPayload

type WeaponAmmoState = {
	MagAmmo: number,
	ReserveAmmo: number,
}

type PlayerCombatState = {
	EquippedWeapon: WeaponId,
	AmmoByWeapon: { [WeaponId]: WeaponAmmoState },
	LastFireClock: number,
	EquipReadyClock: number,
	IsReloading: boolean,
	ReloadToken: number,
	Connections: { RBXScriptConnection },
}

local MAX_ORIGIN_DISTANCE_FROM_HEAD = 14.0
local FIRE_RATE_JITTER_TOLERANCE = 0.90
local MAX_ACCESSORY_PASSTHROUGH_STEPS = 4

local function ensureRemoteEvent(folder: Instance, name: string): RemoteEvent
	local existing = folder:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	local created = Instance.new("RemoteEvent")
	created.Name = name
	created.Parent = folder
	return created
end

local remotesFolder: Instance = ReplicatedStorage:FindFirstChild("Remotes") or (function(): Folder
	local folder = Instance.new("Folder")
	folder.Name = "Remotes"
	folder.Parent = ReplicatedStorage
	return folder
end)()

local shootRemote = ensureRemoteEvent(remotesFolder, "Shoot")
local reloadRemote = ensureRemoteEvent(remotesFolder, "Reload")
local switchWeaponRemote = ensureRemoteEvent(remotesFolder, "SwitchWeapon")
local combatFeedbackRemote = ensureRemoteEvent(remotesFolder, "CombatFeedback")
local ammoUpdateRemote = ensureRemoteEvent(remotesFolder, "AmmoUpdate")
local bulletFXRemote = ensureRemoteEvent(remotesFolder, "BulletFX")

local playerStates: { [Player]: PlayerCombatState } = {}

local function isFiniteVector3(vec: Vector3): boolean
	return vec.X == vec.X
		and vec.Y == vec.Y
		and vec.Z == vec.Z
		and math.abs(vec.X) < 1e6
		and math.abs(vec.Y) < 1e6
		and math.abs(vec.Z) < 1e6
end

local function buildFreshAmmoTable(): { [WeaponId]: WeaponAmmoState }
	return {
		M4A1 = {
			MagAmmo = WeaponConfig.Weapons.M4A1.MagazineSize,
			ReserveAmmo = WeaponConfig.Weapons.M4A1.MaxReserveAmmo,
		},
		MP5 = {
			MagAmmo = WeaponConfig.Weapons.MP5.MagazineSize,
			ReserveAmmo = WeaponConfig.Weapons.MP5.MaxReserveAmmo,
		},
		INTERVENTION = {
			MagAmmo = WeaponConfig.Weapons.INTERVENTION.MagazineSize,
			ReserveAmmo = WeaponConfig.Weapons.INTERVENTION.MaxReserveAmmo,
		},
	}
end

local function sendAmmoSync(player: Player, state: PlayerCombatState, reloadDuration: number): ()
	local currentId = state.EquippedWeapon
	local ammo = state.AmmoByWeapon[currentId]
	if ammo == nil then
		return
	end

	local payload: AmmoSyncPayload = {
		WeaponId = currentId,
		MagAmmo = ammo.MagAmmo,
		ReserveAmmo = ammo.ReserveAmmo,
		IsReloading = state.IsReloading,
		ReloadDuration = reloadDuration,
	}
	ammoUpdateRemote:FireClient(player, payload)
end

local function resetLoadoutForCharacter(player: Player, state: PlayerCombatState): ()
	state.ReloadToken += 1
	state.IsReloading = false
	state.EquippedWeapon = "M4A1"
	state.AmmoByWeapon = buildFreshAmmoTable()
	state.LastFireClock = 0
	state.EquipReadyClock = os.clock()
	sendAmmoSync(player, state, 0)
end

local function getAliveHumanoid(character: Model?): Humanoid?
	if character == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil and humanoid.Health > 0 then
		return humanoid
	end
	return nil
end

local function isFriendlyTarget(shooter: Player, shooterCharacter: Model, victimModel: Model): boolean
	local victimPlayer = Players:GetPlayerFromCharacter(victimModel)
	if victimPlayer == shooter then
		return true
	end

	if victimPlayer ~= nil then
		if not shooter.Neutral and not victimPlayer.Neutral then
			if shooter.Team ~= nil and victimPlayer.Team ~= nil and shooter.Team == victimPlayer.Team then
				return true
			end
			if shooter.TeamColor == victimPlayer.TeamColor and shooter.Team ~= nil then
				return true
			end
		end
	end

	local shooterTeamAttr = shooterCharacter:GetAttribute("Team")
	local victimTeamAttr = victimModel:GetAttribute("Team")
	if shooterTeamAttr ~= nil and victimTeamAttr ~= nil and shooterTeamAttr == victimTeamAttr then
		return true
	end

	return false
end

local function findTargetHumanoidModel(hitInstance: Instance): (Model?, Humanoid?)
	local current: Instance? = hitInstance
	while current ~= nil and current ~= Workspace do
		if current:IsA("Model") then
			local humanoid = current:FindFirstChildOfClass("Humanoid")
			if humanoid ~= nil then
				return current, humanoid
			end
		end
		current = current.Parent
	end
	return nil, nil
end

local function performPenetratingRaycast(
	shooterCharacter: Model,
	origin: Vector3,
	unitDirection: Vector3,
	range: number
): RaycastResult?
	local filterList: { Instance } = { shooterCharacter }
	local clientFxFolder = Workspace:FindFirstChild("FPS_ClientFX")
	if clientFxFolder ~= nil then
		table.insert(filterList, clientFxFolder)
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.FilterDescendantsInstances = filterList

	local currentOrigin = origin
	local remainingRange = range

	for _ = 1, MAX_ACCESSORY_PASSTHROUGH_STEPS do
		local result = Workspace:Raycast(currentOrigin, unitDirection * remainingRange, params)
		if result == nil then
			return nil
		end

		local hitPart = result.Instance
		local isAccessoryOrTool = hitPart:FindFirstAncestorOfClass("Accessory") ~= nil
			or hitPart:FindFirstAncestorOfClass("Tool") ~= nil

		if isAccessoryOrTool then
			table.insert(filterList, hitPart)
			params.FilterDescendantsInstances = filterList
			local traveled = (result.Position - currentOrigin).Magnitude
			remainingRange -= traveled
			if remainingRange <= 0.05 then
				return nil
			end
			currentOrigin = result.Position + unitDirection * 0.02
		else
			return result
		end
	end

	return nil
end

local function onShootRequested(player: Player, rawOrigin: unknown, rawDirection: unknown): ()
	if typeof(rawOrigin) ~= "Vector3" or typeof(rawDirection) ~= "Vector3" then
		return
	end

	local origin: Vector3 = rawOrigin
	local direction: Vector3 = rawDirection
	if not isFiniteVector3(origin) or not isFiniteVector3(direction) then
		return
	end
	if direction.Magnitude < 1e-4 then
		return
	end

	local state = playerStates[player]
	if state == nil or state.IsReloading then
		return
	end

	local character = player.Character
	local shooterHumanoid = getAliveHumanoid(character)
	if character == nil or shooterHumanoid == nil then
		return
	end

	local headPart = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
	if headPart == nil or not headPart:IsA("BasePart") then
		return
	end

	-- Validation anti-spoof de la position d'origine du tir
	if (origin - headPart.Position).Magnitude > MAX_ORIGIN_DISTANCE_FROM_HEAD then
		return
	end

	local stats: WeaponStats = WeaponConfig.Weapons[state.EquippedWeapon]
	local ammo = state.AmmoByWeapon[state.EquippedWeapon]
	if ammo == nil or ammo.MagAmmo <= 0 then
		return
	end

	local now = os.clock()
	if now < state.EquipReadyClock then
		return
	end

	local minInterval = WeaponConfig.GetFireInterval(stats) * FIRE_RATE_JITTER_TOLERANCE
	if (now - state.LastFireClock) < minInterval then
		return
	end

	-- Consommation autoritaire de la munition
	state.LastFireClock = now
	ammo.MagAmmo -= 1
	sendAmmoSync(player, state, 0)

	local unitDirection = direction.Unit
	local rayResult = performPenetratingRaycast(character, origin, unitDirection, stats.Range)

	local endPosition = if rayResult ~= nil then rayResult.Position else (origin + unitDirection * stats.Range)
	local hitNormal = if rayResult ~= nil then rayResult.Normal else nil
	local hitFlesh = false

	if rayResult ~= nil then
		local victimModel, victimHumanoid = findTargetHumanoidModel(rayResult.Instance)
		if victimModel ~= nil and victimHumanoid ~= nil and victimHumanoid.Health > 0 then
			hitFlesh = true
			if not isFriendlyTarget(player, character, victimModel) then
				local isHeadshot = (rayResult.Instance.Name == "Head")
				local rawDamage = if isHeadshot
					then stats.Damage * stats.HeadshotMultiplier
					else stats.Damage
				local finalDamage = math.max(1, math.round(rawDamage))

				local healthBefore = victimHumanoid.Health
				victimHumanoid:SetAttribute("LastAttackerUserId", player.UserId)
				victimHumanoid:TakeDamage(finalDamage)
				local wasEliminated = (healthBefore > 0 and victimHumanoid.Health <= 0)

				local victimPlayer = Players:GetPlayerFromCharacter(victimModel)
				local victimDisplayName = if victimPlayer ~= nil
					then victimPlayer.DisplayName
					else victimModel.Name

				local feedback: CombatFeedbackPayload = {
					Kind = if wasEliminated then "Kill" else "Hit",
					IsHeadshot = isHeadshot,
					Damage = finalDamage,
					VictimName = victimDisplayName,
				}
				combatFeedbackRemote:FireClient(player, feedback)
			end
		end
	end

	-- Réplication visuelle légère aux autres clients (effets créés côté client uniquement)
	for _, otherPlayer in Players:GetPlayers() do
		if otherPlayer ~= player then
			bulletFXRemote:FireClient(otherPlayer, origin, endPosition, hitNormal, hitFlesh)
		end
	end
end

local function onReloadRequested(player: Player): ()
	local state = playerStates[player]
	if state == nil or state.IsReloading then
		return
	end

	local character = player.Character
	if getAliveHumanoid(character) == nil then
		return
	end

	local weaponId = state.EquippedWeapon
	local stats = WeaponConfig.Weapons[weaponId]
	local ammo = state.AmmoByWeapon[weaponId]
	if ammo == nil then
		return
	end

	if ammo.MagAmmo >= stats.MagazineSize or ammo.ReserveAmmo <= 0 then
		return
	end

	state.IsReloading = true
	state.ReloadToken += 1
	local capturedToken = state.ReloadToken

	sendAmmoSync(player, state, stats.ReloadTime)

	task.delay(stats.ReloadTime, function()
		local activeState = playerStates[player]
		if activeState == nil then
			return
		end
		if activeState.ReloadToken ~= capturedToken or not activeState.IsReloading then
			return
		end
		if getAliveHumanoid(player.Character) == nil then
			activeState.IsReloading = false
			return
		end

		local currentAmmo = activeState.AmmoByWeapon[weaponId]
		if currentAmmo ~= nil then
			local needed = stats.MagazineSize - currentAmmo.MagAmmo
			local transferred = math.min(needed, currentAmmo.ReserveAmmo)
			currentAmmo.MagAmmo += transferred
			currentAmmo.ReserveAmmo -= transferred
		end

		activeState.IsReloading = false
		sendAmmoSync(player, activeState, 0)
	end)
end

local function onSwitchWeaponRequested(player: Player, rawWeaponId: unknown): ()
	if typeof(rawWeaponId) ~= "string" then
		return
	end

	local state = playerStates[player]
	if state == nil then
		return
	end

	if getAliveHumanoid(player.Character) == nil then
		return
	end

	local targetStats = WeaponConfig.GetById(rawWeaponId)
	if targetStats == nil then
		return
	end

	if state.EquippedWeapon == targetStats.Id and not state.IsReloading then
		return
	end

	-- Annule tout rechargement en cours lors d'un changement d'arme
	state.ReloadToken += 1
	state.IsReloading = false
	state.EquippedWeapon = targetStats.Id
	state.EquipReadyClock = os.clock() + (targetStats.EquipTime * 0.85)

	sendAmmoSync(player, state, 0)
end

local function setupPlayer(player: Player): ()
	local state: PlayerCombatState = {
		EquippedWeapon = "M4A1",
		AmmoByWeapon = buildFreshAmmoTable(),
		LastFireClock = 0,
		EquipReadyClock = os.clock(),
		IsReloading = false,
		ReloadToken = 0,
		Connections = {},
	}
	playerStates[player] = state

	local charConn = player.CharacterAdded:Connect(function()
		resetLoadoutForCharacter(player, state)
	end)
	table.insert(state.Connections, charConn)

	if player.Character ~= nil then
		resetLoadoutForCharacter(player, state)
	end
end

local function cleanupPlayer(player: Player): ()
	local state = playerStates[player]
	if state ~= nil then
		state.ReloadToken += 1
		for _, connection in state.Connections do
			connection:Disconnect()
		end
		table.clear(state.Connections)
		playerStates[player] = nil
	end
end

Players.PlayerAdded:Connect(setupPlayer)
Players.PlayerRemoving:Connect(cleanupPlayer)
for _, existingPlayer in Players:GetPlayers() do
	setupPlayer(existingPlayer)
end

shootRemote.OnServerEvent:Connect(onShootRequested)
reloadRemote.OnServerEvent:Connect(onReloadRequested)
switchWeaponRemote.OnServerEvent:Connect(onSwitchWeaponRequested)
