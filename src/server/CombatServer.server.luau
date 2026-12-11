--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local GrenadeServer = require(script.Parent.GrenadeServer)
local MatchRegistry = require(script.Parent.MatchRegistry)
local ProgressionService = require(script.Parent.ProgressionService)
local TastyCroustyManager = require(script.Parent.TastyCroustyManager)

type WeaponId = WeaponConfig.WeaponId
type GrenadeId = WeaponConfig.GrenadeId
type WeaponStats = WeaponConfig.WeaponStats
type LoadoutPayload = WeaponConfig.LoadoutPayload
type CombatFeedbackPayload = WeaponConfig.CombatFeedbackPayload
type AmmoSyncPayload = WeaponConfig.AmmoSyncPayload

type WeaponAmmoState = {
	MagAmmo: number,
	ReserveAmmo: number,
}

type PlayerCombatState = {
	SelectedLoadout: LoadoutPayload,
	SlotWeapons: { [number]: WeaponId? },
	EquippedSlot: number,
	AmmoByWeapon: { [WeaponId]: WeaponAmmoState },
	GrenadeId: GrenadeId,
	GrenadeCount: number,
	LastFireClock: number,
	EquipReadyClock: number,
	IsReloading: boolean,
	ReloadToken: number,
	Connections: { RBXScriptConnection },
}

local MAX_ORIGIN_DISTANCE_FROM_HEAD = 14.0
local FIRE_RATE_JITTER_TOLERANCE = 0.90
local MAX_ACCESSORY_PASSTHROUGH_STEPS = 4

local rng = Random.new()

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
local selectLoadoutRemote = ensureRemoteEvent(remotesFolder, "SelectLoadout")
local throwGrenadeRemote = ensureRemoteEvent(remotesFolder, "ThrowGrenade")
local grenadeFXRemote = ensureRemoteEvent(remotesFolder, "GrenadeFX")
ensureRemoteEvent(remotesFolder, "ZombiePointsUpdate")

local playerStates: { [Player]: PlayerCombatState } = {}

local function isFiniteVector3(vec: Vector3): boolean
	return vec.X == vec.X
		and vec.Y == vec.Y
		and vec.Z == vec.Z
		and math.abs(vec.X) < 1e6
		and math.abs(vec.Y) < 1e6
		and math.abs(vec.Z) < 1e6
end

local function cloneDefaultLoadout(): LoadoutPayload
	return {
		PrimaryId = WeaponConfig.DefaultLoadout.PrimaryId,
		SecondaryId = WeaponConfig.DefaultLoadout.SecondaryId,
		MeleeId = WeaponConfig.DefaultLoadout.MeleeId,
		GrenadeId = WeaponConfig.DefaultLoadout.GrenadeId,
	}
end

local function getEffectiveStats(state: PlayerCombatState, weaponId: WeaponId): WeaponStats
	local baseStats = WeaponConfig.Weapons[weaponId]
	local attMap = state.SelectedLoadout.Attachments
	local equipped = if attMap ~= nil then attMap[weaponId] else nil
	return WeaponConfig.ResolveEffectiveStats(baseStats, equipped)
end

local function refreshAttachmentsForPlayer(player: Player): ()
	local state = playerStates[player]
	if state == nil then
		return
	end
	local authAttachments = ProgressionService.GetEquippedAttachments(player)
	state.SelectedLoadout.Attachments = authAttachments
	if MatchRegistry.Phase == "ModeSelect" or MatchRegistry.Phase == "Countdown" or player.Character == nil then
		resetLoadoutForCharacter(player, state)
	end
end

ProgressionService.SetAttachmentsChangedHandler(refreshAttachmentsForPlayer)

local function makeAmmoForWeapon(state: PlayerCombatState, weaponId: WeaponId): WeaponAmmoState
	local stats = getEffectiveStats(state, weaponId)
	return {
		MagAmmo = stats.MagazineSize,
		ReserveAmmo = stats.MaxReserveAmmo,
	}
end

local function getEquippedWeaponId(state: PlayerCombatState): WeaponId
	local current = state.SlotWeapons[state.EquippedSlot]
	if current ~= nil then
		return current
	end
	return state.SlotWeapons[2] or state.SlotWeapons[3] or WeaponConfig.DefaultLoadout.SecondaryId
end

local function sendAmmoSync(player: Player, state: PlayerCombatState, reloadDuration: number): ()
	local currentId = getEquippedWeaponId(state)
	local ammo = state.AmmoByWeapon[currentId]
	if ammo == nil then
		return
	end

	local payload: AmmoSyncPayload = {
		WeaponId = currentId,
		SlotIndex = state.EquippedSlot,
		PrimaryId = state.SlotWeapons[1],
		SecondaryId = state.SlotWeapons[2] or state.SelectedLoadout.SecondaryId,
		MeleeId = state.SlotWeapons[3] or state.SelectedLoadout.MeleeId,
		MagAmmo = ammo.MagAmmo,
		ReserveAmmo = ammo.ReserveAmmo,
		IsReloading = state.IsReloading,
		ReloadDuration = reloadDuration,
		GrenadeId = state.GrenadeId,
		GrenadeCount = state.GrenadeCount,
	}
	ammoUpdateRemote:FireClient(player, payload)
end

local function resetLoadoutForCharacter(player: Player, state: PlayerCombatState): ()
	state.ReloadToken += 1
	state.IsReloading = false
	state.SelectedLoadout.Attachments = ProgressionService.GetEquippedAttachments(player)

	local isZombies = (MatchRegistry.Mode == "ZOMBIES")
	local secId = state.SelectedLoadout.SecondaryId
	local meleeId = state.SelectedLoadout.MeleeId

	if isZombies then
		-- En Zombies, on démarre uniquement avec le pistolet [2] et le couteau [3]
		state.SlotWeapons = {
			[1] = nil,
			[2] = secId,
			[3] = meleeId,
		}
		state.EquippedSlot = 2
		state.AmmoByWeapon = {
			[secId] = makeAmmoForWeapon(state, secId),
			[meleeId] = makeAmmoForWeapon(state, meleeId),
		}
	else
		local priId = state.SelectedLoadout.PrimaryId
		state.SlotWeapons = {
			[1] = priId,
			[2] = secId,
			[3] = meleeId,
		}
		state.EquippedSlot = 1
		state.AmmoByWeapon = {
			[priId] = makeAmmoForWeapon(state, priId),
			[secId] = makeAmmoForWeapon(state, secId),
			[meleeId] = makeAmmoForWeapon(state, meleeId),
		}
	end

	state.GrenadeId = state.SelectedLoadout.GrenadeId
	state.GrenadeCount = WeaponConfig.Grenades[state.GrenadeId].MaxCount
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
	local grenadesFolder = Workspace:FindFirstChild("ActiveGrenades")
	if grenadesFolder ~= nil then
		table.insert(filterList, grenadesFolder)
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

local function computePelletDirection(baseDir: Vector3, coneDeg: number): Vector3
	if coneDeg <= 0.01 then
		return baseDir
	end
	local lookCF = CFrame.lookAt(Vector3.zero, baseDir)
	local maxRad = math.rad(coneDeg)
	local angle = rng:NextNumber(0, math.pi * 2)
	local radius = math.sqrt(rng:NextNumber()) * maxRad
	return (lookCF * CFrame.Angles(math.sin(angle) * radius, math.cos(angle) * radius, 0)).LookVector.Unit
end

-- Balayage de mêlée en cône devant le joueur pour rendre le Karambit fiable en combat rapproché
local function findMeleeConeTarget(
	shooterCharacter: Model,
	origin: Vector3,
	unitDirection: Vector3,
	range: number
): (Model?, Humanoid?, boolean)
	local maxRange = range + 1.5
	local minDot = 0.62
	local bestModel: Model? = nil
	local bestHumanoid: Humanoid? = nil
	local bestDist = maxRange + 1
	local bestHeadshot = false

	local candidates: { Model } = {}
	for _, otherPlayer in Players:GetPlayers() do
		local c = otherPlayer.Character
		if c ~= nil and c ~= shooterCharacter then
			table.insert(candidates, c)
		end
	end
	for _, folderName in { "Bots", "Zombies" } do
		local folder = Workspace:FindFirstChild(folderName)
		if folder ~= nil then
			for _, child in folder:GetChildren() do
				if child:IsA("Model") and child ~= shooterCharacter then
					table.insert(candidates, child)
				end
			end
		end
	end

	for _, candidate in candidates do
		local hum = getAliveHumanoid(candidate)
		if hum ~= nil then
			local targetPart = candidate:FindFirstChild("UpperTorso")
				or candidate:FindFirstChild("Torso")
				or candidate:FindFirstChild("HumanoidRootPart")
			local headPart = candidate:FindFirstChild("Head")
			if targetPart ~= nil and targetPart:IsA("BasePart") then
				local toTarget = targetPart.Position - origin
				local dist = toTarget.Magnitude
				if dist <= maxRange and dist < bestDist and dist > 0.01 then
					local dirToTarget = toTarget / dist
					local dot = unitDirection:Dot(dirToTarget)
					if dot >= minDot then
						local losRay = performPenetratingRaycast(shooterCharacter, origin, dirToTarget, dist + 0.5)
						local clearOrHitTarget = (losRay == nil) or losRay.Instance:IsDescendantOf(candidate)
						if clearOrHitTarget then
							bestDist = dist
							bestModel = candidate
							bestHumanoid = hum
							if headPart ~= nil and headPart:IsA("BasePart") then
								local toHead = headPart.Position - origin
								bestHeadshot = (toHead.Magnitude > 0.01) and (unitDirection:Dot(toHead.Unit) >= 0.94)
							else
								bestHeadshot = false
							end
						end
					end
				end
			end
		end
	end

	return bestModel, bestHumanoid, bestHeadshot
end

local function onShootRequested(player: Player, rawOrigin: unknown, rawDirection: unknown): ()
	if MatchRegistry.Phase ~= "InProgress" then
		return
	end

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

	if (origin - headPart.Position).Magnitude > MAX_ORIGIN_DISTANCE_FROM_HEAD then
		return
	end

	local weaponId = getEquippedWeaponId(state)
	local stats: WeaponStats = getEffectiveStats(state, weaponId)
	local isMelee = (stats.Category == "Melee")
	local ammo = state.AmmoByWeapon[weaponId]
	if not isMelee and (ammo == nil or ammo.MagAmmo <= 0) then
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

	if character:GetAttribute("SpawnProtected") == true then
		character:SetAttribute("SpawnProtected", false)
	end

	state.LastFireClock = now
	if not isMelee and ammo ~= nil then
		ammo.MagAmmo -= 1
		sendAmmoSync(player, state, 0)
	end

	local unitDirection = direction.Unit
	local pellets = math.max(1, stats.Pellets)
	local pelletCone = if pellets > 1 then 3.2 else 0

	local hitTotals: { [Model]: { Damage: number, Eliminated: boolean, Headshot: boolean } } = {}
	local primaryEndPos = origin + unitDirection * stats.Range
	local primaryHitNormal: Vector3? = nil
	local primaryHitFlesh = false

	for p = 1, pellets do
		local shotDir = if p == 1 then unitDirection else computePelletDirection(unitDirection, pelletCone)
		local rayResult = performPenetratingRaycast(character, origin, shotDir, stats.Range)
		local endPosition = if rayResult ~= nil then rayResult.Position else (origin + shotDir * stats.Range)
		local hitNormal = if rayResult ~= nil then rayResult.Normal else nil
		local hitFlesh = false

		if rayResult ~= nil then
			local victimModel, victimHumanoid = findTargetHumanoidModel(rayResult.Instance)
			if victimModel ~= nil and victimHumanoid ~= nil and victimHumanoid.Health > 0 then
				hitFlesh = true
				local isHeadshot = (rayResult.Instance.Name == "Head")
				local rawDamage = if isHeadshot
					then stats.Damage * stats.HeadshotMultiplier
					else stats.Damage
				rawDamage *= TastyCroustyManager.GetPlayerDamageMultiplier(player)

				local hitApplied, wasEliminated, finalDamage =
					MatchRegistry.ApplyDamage(character, victimModel, rawDamage, stats.Id, isHeadshot)

				if hitApplied then
					local agg = hitTotals[victimModel]
					if agg == nil then
						hitTotals[victimModel] = {
							Damage = finalDamage,
							Eliminated = wasEliminated,
							Headshot = isHeadshot,
						}
					else
						agg.Damage += finalDamage
						agg.Eliminated = agg.Eliminated or wasEliminated
						agg.Headshot = agg.Headshot or isHeadshot
					end
				end
			end
		end

		if p == 1 then
			primaryEndPos = endPosition
			primaryHitNormal = hitNormal
			primaryHitFlesh = hitFlesh
		end
	end

	-- Si un coup de couteau manque de quelques pixels le rayon central, vérifier le cône rapproché devant la caméra
	if isMelee and next(hitTotals) == nil then
		local meleeModel, meleeHum, meleeHeadshot = findMeleeConeTarget(character, origin, unitDirection, stats.Range)
		if meleeModel ~= nil and meleeHum ~= nil and meleeHum.Health > 0 then
			local rawDamage = if meleeHeadshot
				then stats.Damage * stats.HeadshotMultiplier
				else stats.Damage
			rawDamage *= TastyCroustyManager.GetPlayerDamageMultiplier(player)

			local hitApplied, wasEliminated, finalDamage =
				MatchRegistry.ApplyDamage(character, meleeModel, rawDamage, stats.Id, meleeHeadshot)
			if hitApplied then
				hitTotals[meleeModel] = {
					Damage = finalDamage,
					Eliminated = wasEliminated,
					Headshot = meleeHeadshot,
				}
			end
		end
	end

	for victimModel, agg in hitTotals do
		local feedback: CombatFeedbackPayload = {
			Kind = if agg.Eliminated then "Kill" else "Hit",
			IsHeadshot = agg.Headshot,
			Damage = agg.Damage,
			VictimName = MatchRegistry.GetDisplayNameFromModel(victimModel),
		}
		combatFeedbackRemote:FireClient(player, feedback)
	end

	if not isMelee then
		for _, otherPlayer in Players:GetPlayers() do
			if otherPlayer ~= player then
				bulletFXRemote:FireClient(otherPlayer, origin, primaryEndPos, primaryHitNormal, primaryHitFlesh, stats.Id)
			end
		end
	end
end

local function onReloadRequested(player: Player): ()
	if MatchRegistry.Phase ~= "InProgress" then
		return
	end

	local state = playerStates[player]
	if state == nil or state.IsReloading then
		return
	end

	local character = player.Character
	if getAliveHumanoid(character) == nil then
		return
	end

	local weaponId = getEquippedWeaponId(state)
	local stats = getEffectiveStats(state, weaponId)
	if stats.Category == "Melee" then
		return
	end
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

local function onSwitchWeaponRequested(player: Player, rawSlotOrWeapon: unknown): ()
	local state = playerStates[player]
	if state == nil then
		return
	end
	if getAliveHumanoid(player.Character) == nil then
		return
	end

	local targetSlot: number? = nil
	if typeof(rawSlotOrWeapon) == "number" then
		local rounded = math.round(rawSlotOrWeapon)
		if rounded == 1 or rounded == 2 or rounded == 3 then
			targetSlot = rounded
		end
	elseif typeof(rawSlotOrWeapon) == "string" then
		for idx, id in state.SlotWeapons do
			if id == rawSlotOrWeapon then
				targetSlot = idx
				break
			end
		end
	end

	if targetSlot == nil then
		return
	end
	if state.EquippedSlot == targetSlot and not state.IsReloading then
		return
	end

	local targetWeaponId = state.SlotWeapons[targetSlot]
	if targetWeaponId == nil then
		return
	end
	local targetStats = WeaponConfig.Weapons[targetWeaponId]
	if targetStats == nil then
		return
	end

	state.ReloadToken += 1
	state.IsReloading = false
	state.EquippedSlot = targetSlot
	state.EquipReadyClock = os.clock() + (targetStats.EquipTime * 0.85)

	sendAmmoSync(player, state, 0)
end

local function onSelectLoadoutRequested(player: Player, rawPayload: unknown): ()
	if typeof(rawPayload) ~= "table" then
		return
	end
	local state = playerStates[player]
	if state == nil then
		return
	end

	local payload = rawPayload :: LoadoutPayload
	local primaryStats = WeaponConfig.GetById(tostring(payload.PrimaryId))
	local secondaryStats = WeaponConfig.GetById(tostring(payload.SecondaryId))
	local meleeIdStr = if payload.MeleeId ~= nil then tostring(payload.MeleeId) else WeaponConfig.DefaultLoadout.MeleeId
	local meleeStats = WeaponConfig.GetById(meleeIdStr)
	local grenadeStats = WeaponConfig.GetGrenadeById(tostring(payload.GrenadeId))

	if primaryStats == nil or primaryStats.SlotType ~= "Primary" then
		return
	end
	if secondaryStats == nil or secondaryStats.SlotType ~= "Secondary" then
		return
	end
	if meleeStats == nil or meleeStats.SlotType ~= "Melee" then
		return
	end
	if grenadeStats == nil then
		return
	end

	-- Vérification autoritaire des déblocages par niveau
	if
		not ProgressionService.IsItemUnlocked(player, primaryStats.Id)
		or not ProgressionService.IsItemUnlocked(player, secondaryStats.Id)
		or not ProgressionService.IsItemUnlocked(player, meleeStats.Id)
		or not ProgressionService.IsItemUnlocked(player, grenadeStats.Id)
	then
		return
	end

	state.SelectedLoadout = {
		PrimaryId = primaryStats.Id,
		SecondaryId = secondaryStats.Id,
		MeleeId = meleeStats.Id,
		GrenadeId = grenadeStats.Id,
		Attachments = ProgressionService.GetEquippedAttachments(player),
	}

	-- Si la partie n'a pas encore démarré (ou en countdown), on applique immédiatement
	if MatchRegistry.Phase == "ModeSelect" or MatchRegistry.Phase == "Countdown" or player.Character == nil then
		resetLoadoutForCharacter(player, state)
	end
end

local function onThrowGrenadeRequested(
	player: Player,
	rawOrigin: unknown,
	rawDirection: unknown,
	rawCooked: unknown
): ()
	if MatchRegistry.Phase ~= "InProgress" then
		return
	end
	if typeof(rawOrigin) ~= "Vector3" or typeof(rawDirection) ~= "Vector3" then
		return
	end

	local origin: Vector3 = rawOrigin
	local direction: Vector3 = rawDirection
	if not isFiniteVector3(origin) or not isFiniteVector3(direction) or direction.Magnitude < 1e-4 then
		return
	end

	local state = playerStates[player]
	if state == nil or state.GrenadeCount <= 0 then
		return
	end

	local character = player.Character
	if getAliveHumanoid(character) == nil or character == nil then
		return
	end

	local headPart = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
	if headPart == nil or not headPart:IsA("BasePart") then
		return
	end
	if (origin - headPart.Position).Magnitude > MAX_ORIGIN_DISTANCE_FROM_HEAD then
		return
	end

	local cooked = if typeof(rawCooked) == "number" then rawCooked else 0

	if character:GetAttribute("SpawnProtected") == true then
		character:SetAttribute("SpawnProtected", false)
	end

	state.GrenadeCount -= 1
	sendAmmoSync(player, state, 0)

	GrenadeServer.SpawnThrownGrenade(
		player,
		character,
		state.GrenadeId,
		origin,
		direction.Unit,
		cooked,
		grenadeFXRemote,
		combatFeedbackRemote
	)
end

local function setupPlayer(player: Player): ()
	local defaultLoadout = cloneDefaultLoadout()
	defaultLoadout.Attachments = ProgressionService.GetEquippedAttachments(player)
	local state: PlayerCombatState = {
		SelectedLoadout = defaultLoadout,
		SlotWeapons = {
			[1] = defaultLoadout.PrimaryId,
			[2] = defaultLoadout.SecondaryId,
			[3] = defaultLoadout.MeleeId,
		},
		EquippedSlot = 1,
		AmmoByWeapon = {},
		GrenadeId = defaultLoadout.GrenadeId,
		GrenadeCount = WeaponConfig.Grenades[defaultLoadout.GrenadeId].MaxCount,
		LastFireClock = 0,
		EquipReadyClock = os.clock(),
		IsReloading = false,
		ReloadToken = 0,
		Connections = {},
	}
	state.AmmoByWeapon[defaultLoadout.PrimaryId] = makeAmmoForWeapon(state, defaultLoadout.PrimaryId)
	state.AmmoByWeapon[defaultLoadout.SecondaryId] = makeAmmoForWeapon(state, defaultLoadout.SecondaryId)
	state.AmmoByWeapon[defaultLoadout.MeleeId] = makeAmmoForWeapon(state, defaultLoadout.MeleeId)
	playerStates[player] = state

	local charConn = player.CharacterAdded:Connect(function()
		resetLoadoutForCharacter(player, state)
	end)
	table.insert(state.Connections, charConn)

	if player.Character ~= nil then
		resetLoadoutForCharacter(player, state)
	else
		sendAmmoSync(player, state, 0)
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
selectLoadoutRemote.OnServerEvent:Connect(onSelectLoadoutRequested)
throwGrenadeRemote.OnServerEvent:Connect(onThrowGrenadeRequested)

-- Gestion des achats d'armes sur les murs (Mode Zombies)
MatchRegistry.RegisterWallBuyHandler(function(player: Player, weaponId: string, cost: number, ammoCost: number): (boolean, string?)
	local state = playerStates[player]
	if state == nil or getAliveHumanoid(player.Character) == nil then
		return false, nil
	end

	local targetStats = WeaponConfig.GetById(weaponId)
	if targetStats == nil then
		return false, nil
	end

	-- Vérifie si le joueur possède déjà cette arme (achat de munitions à prix réduit)
	local existingSlot: number? = nil
	for idx, slotWep in state.SlotWeapons do
		if slotWep == targetStats.Id then
			existingSlot = idx
			break
		end
	end

	if existingSlot ~= nil then
		if not MatchRegistry.SpendZombiePoints(player, ammoCost, "MUNITIONS " .. targetStats.Id) then
			return false, "POINTS INSUFFISANTS"
		end

		state.ReloadToken += 1
		state.IsReloading = false
		state.AmmoByWeapon[targetStats.Id] = makeAmmoForWeapon(state, targetStats.Id)
		state.GrenadeCount = WeaponConfig.Grenades[state.GrenadeId].MaxCount
		state.EquippedSlot = existingSlot
		sendAmmoSync(player, state, 0)
		grenadeFXRemote:FireClient(player, "WallBuy", Vector3.zero, 0, 0)
		return true, "MUNITIONS"
	end

	if not MatchRegistry.SpendZombiePoints(player, cost, "ACHAT " .. targetStats.Id) then
		return false, "POINTS INSUFFISANTS"
	end

	local targetSlot = if targetStats.SlotType == "Secondary" then 2 else 1
	state.ReloadToken += 1
	state.IsReloading = false
	state.SlotWeapons[targetSlot] = targetStats.Id
	state.AmmoByWeapon[targetStats.Id] = makeAmmoForWeapon(state, targetStats.Id)
	state.EquippedSlot = targetSlot
	state.EquipReadyClock = os.clock() + (targetStats.EquipTime * 0.6)
	sendAmmoSync(player, state, 0)
	grenadeFXRemote:FireClient(player, "WallBuy", Vector3.zero, 0, 0)
	return true, "ACHAT"
end)

-- Ravitaillement lors du ramassage d'un drop de munitions en mode Zombies
MatchRegistry.RegisterAmmoDropHandler(function(player: Player): boolean
	local state = playerStates[player]
	if state == nil or getAliveHumanoid(player.Character) == nil then
		return false
	end

	for _, slotIdx in { 1, 2 } do
		local wId = state.SlotWeapons[slotIdx]
		if wId ~= nil then
			local stats = getEffectiveStats(state, wId)
			local ammo = state.AmmoByWeapon[wId]
			if stats ~= nil and ammo ~= nil and stats.Category ~= "Melee" then
				ammo.ReserveAmmo = math.min(stats.MaxReserveAmmo, ammo.ReserveAmmo + stats.MagazineSize * 2)
			end
		end
	end

	local maxGrenades = WeaponConfig.Grenades[state.GrenadeId].MaxCount
	state.GrenadeCount = math.min(maxGrenades, state.GrenadeCount + 1)

	sendAmmoSync(player, state, 0)
	grenadeFXRemote:FireClient(player, "AmmoPickup", Vector3.zero, 0, 0)
	return true
end)
