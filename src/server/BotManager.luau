--!strict

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)
local MatchRegistry = require(script.Parent.MatchRegistry)
local SpawnManager = require(script.Parent.SpawnManager)

type WeaponId = WeaponConfig.WeaponId
type GameMode = GameConfig.GameMode
type BotDifficulty = GameConfig.BotDifficulty
type TeamId = GameConfig.TeamId

export type BotSpec = {
	Id: string,
	Name: string,
	Team: TeamId,
	WeaponId: WeaponId,
}

type NikeTechPalette = {
	Hoodie: Color3,
	Pants: Color3,
	Tape: Color3,
	Shoes: Color3,
	Accent: Color3,
}

type BotRuntime = {
	Spec: BotSpec,
	PaletteIndex: number,
	Model: Model?,
	Humanoid: Humanoid?,
	RootPart: BasePart?,
	HeadPart: BasePart?,
	MuzzlePart: BasePart?,
	MagAmmo: number,
	IsReloading: boolean,
	ReloadEndClock: number,
	FlashedUntilClock: number,
	TargetModel: Model?,
	FirstSpottedClock: number,
	LastSightClock: number,
	NextFireClock: number,
	BurstRemaining: number,
	NextBurstClock: number,
	Waypoints: { PathWaypoint },
	WaypointIndex: number,
	NextPathClock: number,
	IsComputingPath: boolean,
	StrafeDir: number,
	NextStrafeClock: number,
	LastCheckPos: Vector3,
	StuckTimer: number,
	IsDead: boolean,
	RespawnToken: number,
}

local BotManager = {}

local botsFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("Bots")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "Bots"
	created.Parent = Workspace
	return created
end)()

-- Ensembles Nike Tech Fleece emblématiques pour les ennemis & FFA
local NikeTechPalettes: { NikeTechPalette } = {
	{
		-- Gris chiné / coutures noires (iconique)
		Hoodie = Color3.fromRGB(158, 164, 172),
		Pants = Color3.fromRGB(152, 158, 166),
		Tape = Color3.fromRGB(20, 22, 26),
		Shoes = Color3.fromRGB(242, 244, 248),
		Accent = Color3.fromRGB(255, 255, 255),
	},
	{
		-- Triple Black / Anthracite
		Hoodie = Color3.fromRGB(36, 38, 44),
		Pants = Color3.fromRGB(32, 34, 40),
		Tape = Color3.fromRGB(14, 15, 18),
		Shoes = Color3.fromRGB(235, 238, 244),
		Accent = Color3.fromRGB(220, 225, 235),
	},
	{
		-- Bordeaux / Noir (parfait pour OpFor)
		Hoodie = Color3.fromRGB(122, 42, 48),
		Pants = Color3.fromRGB(34, 36, 42),
		Tape = Color3.fromRGB(18, 20, 24),
		Shoes = Color3.fromRGB(240, 242, 246),
		Accent = Color3.fromRGB(245, 245, 245),
	},
	{
		-- Bleu Nuit / Gris Foncé
		Hoodie = Color3.fromRGB(40, 56, 86),
		Pants = Color3.fromRGB(36, 48, 72),
		Tape = Color3.fromRGB(18, 20, 26),
		Shoes = Color3.fromRGB(240, 242, 246),
		Accent = Color3.fromRGB(245, 245, 245),
	},
	{
		-- Vert Olive / Noir
		Hoodie = Color3.fromRGB(68, 80, 62),
		Pants = Color3.fromRGB(36, 38, 42),
		Tape = Color3.fromRGB(18, 20, 24),
		Shoes = Color3.fromRGB(236, 240, 244),
		Accent = Color3.fromRGB(245, 245, 245),
	},
}

local patrolPoints: { Vector3 } = {}
local bulletFXRemote: RemoteEvent? = nil
local activeBots: { [string]: BotRuntime } = {}
local rng = Random.new()
local loopStarted = false
local matchGeneration = 0

local function attachWeldedPart(
	parentModel: Model,
	anchor: BasePart,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	offset: CFrame
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = anchor.CFrame * offset
	part.Parent = parentModel

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
	return part
end

local function isNikeTechBot(team: TeamId): boolean
	if MatchRegistry.Mode == "FFA" then
		return true
	end
	return team == "OpFor"
end

local function attachNikeTechDetails(model: Model, palette: NikeTechPalette, displayName: string, team: TeamId): ()
	local head = model:FindFirstChild("Head")
	local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	local lowerTorso = model:FindFirstChild("LowerTorso") or torso
	local rightLeg = model:FindFirstChild("RightUpperLeg") or model:FindFirstChild("Right Leg")
	local leftFoot = model:FindFirstChild("LeftFoot") or model:FindFirstChild("Left Leg")
	local rightFoot = model:FindFirstChild("RightFoot") or model:FindFirstChild("Right Leg")

	if torso ~= nil and torso:IsA("BasePart") then
		-- Zip central noir du Tech Fleece
		attachWeldedPart(model, torso, "TechZip", Vector3.new(0.07, 1.15, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0, -0.05, -0.51))

		-- Chevron en V thermocollé emblématique sur le torse
		attachWeldedPart(
			model,
			torso,
			"TechChevron_L",
			Vector3.new(0.92, 0.09, 0.06),
			palette.Tape,
			Enum.Material.SmoothPlastic,
			CFrame.new(-0.36, 0.12, -0.52) * CFrame.Angles(0, 0, math.rad(-26))
		)
		attachWeldedPart(
			model,
			torso,
			"TechChevron_R",
			Vector3.new(0.92, 0.09, 0.06),
			palette.Tape,
			Enum.Material.SmoothPlastic,
			CFrame.new(0.36, 0.12, -0.52) * CFrame.Angles(0, 0, math.rad(26))
		)

		-- Écusson Swoosh minimaliste poitrine gauche
		attachWeldedPart(
			model,
			torso,
			"TechCrest",
			Vector3.new(0.22, 0.07, 0.04),
			palette.Accent,
			Enum.Material.SmoothPlastic,
			CFrame.new(0.46, 0.34, -0.52) * CFrame.Angles(0, 0, math.rad(14))
		)

		-- Capuche Tech Fleece posée à l'arrière du col
		attachWeldedPart(
			model,
			torso,
			"TechHood",
			Vector3.new(1.18, 0.56, 0.54),
			palette.Hoodie,
			Enum.Material.Fabric,
			CFrame.new(0, 0.62, 0.34) * CFrame.Angles(math.rad(-18), 0, 0)
		)
	end

	if lowerTorso ~= nil and lowerTorso:IsA("BasePart") then
		attachWeldedPart(model, lowerTorso, "TechZipLower", Vector3.new(0.07, 0.45, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0, 0.05, -0.51))
	end

	-- Poche zippée latérale noire sur la cuisse droite (signature pantalon Tech Fleece)
	if rightLeg ~= nil and rightLeg:IsA("BasePart") then
		attachWeldedPart(
			model,
			rightLeg,
			"TechLegPocket",
			Vector3.new(0.08, 0.82, 0.30),
			palette.Tape,
			Enum.Material.SmoothPlastic,
			CFrame.new(0.46, -0.05, 0)
		)
	end

	-- Baskets blanches contrastées
	for idx, foot in { leftFoot, rightFoot } do
		if foot ~= nil and foot:IsA("BasePart") then
			local yOff = if foot.Name == "LeftFoot" or foot.Name == "RightFoot" then -0.05 else -0.82
			attachWeldedPart(
				model,
				foot,
				"SneakerBody_" .. tostring(idx),
				Vector3.new(0.98, 0.34, 1.15),
				palette.Shoes,
				Enum.Material.Leather,
				CFrame.new(0, yOff, -0.06)
			)
			attachWeldedPart(
				model,
				foot,
				"SneakerSole_" .. tostring(idx),
				Vector3.new(1.02, 0.14, 1.20),
				Color3.fromRGB(250, 250, 252),
				Enum.Material.SmoothPlastic,
				CFrame.new(0, yOff - 0.16, -0.06)
			)
		end
	end

	-- Cagoule noire (Ski Mask) + visière tactique discrète
	if head ~= nil and head:IsA("BasePart") then
		attachWeldedPart(
			model,
			head,
			"SkiMask",
			Vector3.new(1.24, 1.24, 1.24),
			Color3.fromRGB(20, 22, 26),
			Enum.Material.Fabric,
			CFrame.identity
		)
		-- Fente peau autour des yeux
		attachWeldedPart(
			model,
			head,
			"SkiMask_Eyes",
			Vector3.new(0.84, 0.24, 0.12),
			Color3.fromRGB(204, 166, 134),
			Enum.Material.SmoothPlastic,
			CFrame.new(0, 0.10, -0.58)
		)
		-- Lunettes teintées / accent équipe
		attachWeldedPart(
			model,
			head,
			"TacticalShades",
			Vector3.new(0.88, 0.20, 0.12),
			if MatchRegistry.Mode == "TDM" then GameConfig.Teams[team].Color else Color3.fromRGB(28, 32, 38),
			Enum.Material.Glass,
			CFrame.new(0, 0.11, -0.62)
		)
	end
end

local function attachBotVisualGear(model: Model, bot: BotRuntime): BasePart?
	local team = bot.Spec.Team
	local displayName = bot.Spec.Name
	local weaponId = bot.Spec.WeaponId
	local head = model:FindFirstChild("Head")
	local rightArm = model:FindFirstChild("RightHand")
		or model:FindFirstChild("Right Arm")
		or model:FindFirstChild("UpperTorso")
		or model:FindFirstChild("Torso")

	if isNikeTechBot(team) then
		local palette = NikeTechPalettes[((bot.PaletteIndex - 1) % #NikeTechPalettes) + 1]
		attachNikeTechDetails(model, palette, displayName, team)
	elseif head ~= nil and head:IsA("BasePart") then
		attachWeldedPart(
			model,
			head,
			"TacticalVisor",
			Vector3.new(0.85, 0.24, 0.25),
			GameConfig.Teams[team].Color,
			Enum.Material.Neon,
			CFrame.new(0, 0.08, -0.48)
		)
	end

	-- Tag allié bleu uniquement pour les coéquipiers en MME
	if head ~= nil and head:IsA("BasePart") and MatchRegistry.Mode == "TDM" then
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "AllyTag"
		billboard.Size = UDim2.fromOffset(120, 28)
		billboard.StudsOffset = Vector3.new(0, 2.3, 0)
		billboard.AlwaysOnTop = false
		billboard.MaxDistance = 85
		billboard.Adornee = head
		billboard.Parent = model

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 13
		label.TextStrokeTransparency = 0.35
		label.TextColor3 = GameConfig.Teams[team].Color
		label.Text = displayName
		label.Parent = billboard
	end

	-- Modèle d'arme détaillé via WeaponModelBuilder
	if rightArm ~= nil and rightArm:IsA("BasePart") then
		local stats = WeaponConfig.Weapons[weaponId]
		return WeaponModelBuilder.AttachWorldModel(stats, rightArm, model)
	end

	return nil
end

local function buildFallbackR6Rig(torsoColor: Color3, pantsColor: Color3, displayName: string): Model
	local model = Instance.new("Model")
	model.Name = displayName

	local skinColor = Color3.fromRGB(210, 172, 140)

	local function createLimb(name: string, size: Vector3, color: Color3): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = model
		return part
	end

	local hrp = createLimb("HumanoidRootPart", Vector3.new(2, 2, 1), Color3.fromRGB(80, 80, 80))
	hrp.Transparency = 1
	hrp.CanCollide = false

	local torso = createLimb("Torso", Vector3.new(2, 2, 1), torsoColor)
	local head = createLimb("Head", Vector3.new(1.2, 1.2, 1.2), skinColor)
	local leftArm = createLimb("Left Arm", Vector3.new(1, 2, 1), torsoColor)
	local rightArm = createLimb("Right Arm", Vector3.new(1, 2, 1), torsoColor)
	local leftLeg = createLimb("Left Leg", Vector3.new(1, 2, 1), pantsColor)
	local rightLeg = createLimb("Right Leg", Vector3.new(1, 2, 1), pantsColor)

	leftLeg.CanCollide = false
	rightLeg.CanCollide = false
	leftArm.CanCollide = false
	rightArm.CanCollide = false

	local function join(p0: BasePart, p1: BasePart, offset: CFrame): ()
		p1.CFrame = p0.CFrame * offset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = p0
		weld.Part1 = p1
		weld.Parent = p1
	end

	join(hrp, torso, CFrame.identity)
	join(torso, head, CFrame.new(0, 1.6, 0))
	join(torso, leftArm, CFrame.new(-1.5, 0.25, -0.35) * CFrame.Angles(math.rad(65), 0, 0))
	join(torso, rightArm, CFrame.new(1.5, 0.25, -0.35) * CFrame.Angles(math.rad(65), 0, 0))
	join(torso, leftLeg, CFrame.new(-0.5, -2, 0))
	join(torso, rightLeg, CFrame.new(0.5, -2, 0))

	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = GameConfig.HealthRegen.MaxHealth
	humanoid.Health = GameConfig.HealthRegen.MaxHealth
	humanoid.HipHeight = 2
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model

	model.PrimaryPart = hrp
	return model
end

local function buildBotRig(bot: BotRuntime): Model
	local spec = bot.Spec
	local torsoColor: Color3
	local pantsColor: Color3

	if isNikeTechBot(spec.Team) then
		local palette = NikeTechPalettes[((bot.PaletteIndex - 1) % #NikeTechPalettes) + 1]
		torsoColor = palette.Hoodie
		pantsColor = palette.Pants
	else
		torsoColor = GameConfig.Teams[spec.Team].TorsoColor
		pantsColor = Color3.fromRGB(36, 40, 48)
	end

	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = Color3.fromRGB(210, 172, 140)
	desc.TorsoColor = torsoColor
	desc.LeftArmColor = torsoColor
	desc.RightArmColor = torsoColor
	desc.LeftLegColor = pantsColor
	desc.RightLegColor = pantsColor

	local ok, created = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)

	local model: Model
	if ok and created ~= nil and (created :: Instance):IsA("Model") then
		model = created :: Model
		model.Name = spec.Name
	else
		model = buildFallbackR6Rig(torsoColor, pantsColor, spec.Name)
	end

	local defaultHealth = model:FindFirstChild("Health")
	if defaultHealth ~= nil then
		defaultHealth:Destroy()
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		humanoid.MaxHealth = GameConfig.HealthRegen.MaxHealth
		humanoid.Health = GameConfig.HealthRegen.MaxHealth
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.BreakJointsOnDeath = false
	end

	return model
end

local function spawnBotBody(bot: BotRuntime): ()
	if bot.Model ~= nil then
		bot.Model:Destroy()
		bot.Model = nil
	end

	local mode = MatchRegistry.Mode
	local diff = GameConfig.Difficulties[MatchRegistry.Difficulty]
	local stats = WeaponConfig.Weapons[bot.Spec.WeaponId]

	local model = buildBotRig(bot)
	model:SetAttribute("IsBot", true)
	model:SetAttribute("ParticipantId", bot.Spec.Id)
	model:SetAttribute("BotDisplayName", bot.Spec.Name)
	model:SetAttribute("Team", bot.Spec.Team)
	model:SetAttribute("LastDamagedClock", 0)
	model:SetAttribute("EliminationRecorded", false)

	local spawnCF = SpawnManager.GetBestSpawnCFrame(bot.Spec.Team, mode, nil)
	model.Parent = botsFolder
	model:PivotTo(spawnCF)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local rootPart = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local headPart = model:FindFirstChild("Head") :: BasePart?
	if humanoid ~= nil then
		humanoid.WalkSpeed = diff.MoveSpeed
	end

	local muzzlePart = attachBotVisualGear(model, bot)
	SpawnManager.ApplySpawnProtection(model, GameConfig.Match.SpawnProtectionSeconds)

	bot.Model = model
	bot.Humanoid = humanoid
	bot.RootPart = rootPart
	bot.HeadPart = headPart
	bot.MuzzlePart = muzzlePart
	bot.MagAmmo = stats.MagazineSize
	bot.IsReloading = false
	bot.FlashedUntilClock = 0
	bot.TargetModel = nil
	bot.BurstRemaining = 0
	bot.Waypoints = {}
	bot.WaypointIndex = 1
	bot.NextPathClock = 0
	bot.LastCheckPos = if rootPart ~= nil then rootPart.Position else spawnCF.Position
	bot.StuckTimer = 0
	bot.IsDead = false

	local entry = MatchRegistry.Participants[bot.Spec.Id]
	if entry ~= nil then
		entry.IsAlive = true
	end

	if humanoid ~= nil then
		local capturedGen = matchGeneration
		humanoid.Died:Connect(function()
			if bot.IsDead or capturedGen ~= matchGeneration then
				return
			end
			bot.IsDead = true

			local pEntry = MatchRegistry.Participants[bot.Spec.Id]
			if pEntry ~= nil then
				pEntry.IsAlive = false
			end

			local capturedModel = model
			task.delay(2.2, function()
				if capturedModel.Parent ~= nil then
					capturedModel:Destroy()
				end
				if bot.Model == capturedModel then
					bot.Model = nil
					bot.Humanoid = nil
					bot.RootPart = nil
					bot.HeadPart = nil
				end
			end)

			bot.RespawnToken += 1
			local capturedToken = bot.RespawnToken
			local respawnDelay = GameConfig.Modes[MatchRegistry.Mode].RespawnDelay
			task.delay(respawnDelay, function()
				if
					capturedGen == matchGeneration
					and bot.RespawnToken == capturedToken
					and MatchRegistry.Phase == "InProgress"
					and activeBots[bot.Spec.Id] == bot
				then
					spawnBotBody(bot)
				end
			end)
		end)
	end
end

local function buildExcludeList(selfModel: Model): { Instance }
	local list: { Instance } = { selfModel }
	local fx = Workspace:FindFirstChild("FPS_ClientFX")
	if fx ~= nil then
		table.insert(list, fx)
	end
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			table.insert(list, player.Character)
		end
	end
	for _, otherBot in activeBots do
		if otherBot.Model ~= nil then
			table.insert(list, otherBot.Model)
		end
	end
	return list
end

local function hasLineOfSight(botModel: Model, fromPos: Vector3, toPos: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.FilterDescendantsInstances = buildExcludeList(botModel)

	local delta = toPos - fromPos
	if delta.Magnitude < 0.5 then
		return true
	end
	local hit = Workspace:Raycast(fromPos, delta, params)
	return hit == nil
end

local function findNearestVisibleEnemy(bot: BotRuntime, maxRange: number): Model?
	local myModel = bot.Model
	local myHead = bot.HeadPart
	if myModel == nil or myHead == nil then
		return nil
	end

	local bestModel: Model? = nil
	local bestDist = maxRange

	local function evaluateCandidate(candidate: Model?): ()
		if candidate == nil or not MatchRegistry.CanAttack(myModel, candidate) then
			return
		end
		local targetHead = candidate:FindFirstChild("Head") or candidate:FindFirstChild("HumanoidRootPart")
		if targetHead == nil or not targetHead:IsA("BasePart") then
			return
		end
		local dist = (targetHead.Position - myHead.Position).Magnitude
		if dist < bestDist and hasLineOfSight(myModel, myHead.Position, targetHead.Position) then
			bestDist = dist
			bestModel = candidate
		end
	end

	for _, player in Players:GetPlayers() do
		evaluateCandidate(player.Character)
	end

	for _, otherBot in activeBots do
		if otherBot ~= bot then
			evaluateCandidate(otherBot.Model)
		end
	end

	return bestModel
end

local function performBotShot(bot: BotRuntime, targetModel: Model): ()
	local myModel = bot.Model
	local myHead = bot.HeadPart
	if myModel == nil or myHead == nil then
		return
	end

	local targetHead = targetModel:FindFirstChild("Head")
	local targetTorso = targetModel:FindFirstChild("UpperTorso")
		or targetModel:FindFirstChild("Torso")
		or targetModel:FindFirstChild("HumanoidRootPart")
	if targetTorso == nil or not targetTorso:IsA("BasePart") then
		return
	end

	local stats = WeaponConfig.Weapons[bot.Spec.WeaponId]
	local diff = GameConfig.Difficulties[MatchRegistry.Difficulty]

	local aimPart = if (targetHead ~= nil and targetHead:IsA("BasePart") and rng:NextNumber() < 0.25)
		then targetHead
		else targetTorso

	local origin = myHead.Position
	local baseDir = (aimPart.Position - origin).Unit
	local lookCF = CFrame.lookAt(origin, origin + baseDir)

	local pellets = math.max(1, stats.Pellets)
	local spreadDeg = diff.SpreadDeg + (if pellets > 1 then 3.0 else 0)
	local maxRad = math.rad(spreadDeg)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local filterList: { Instance } = { myModel }
	local fx = Workspace:FindFirstChild("FPS_ClientFX")
	if fx ~= nil then
		table.insert(filterList, fx)
	end
	params.FilterDescendantsInstances = filterList

	local muzzleStart = if bot.MuzzlePart ~= nil then bot.MuzzlePart.Position else origin
	local lastEndPos = origin + baseDir * stats.Range
	local lastHitNormal: Vector3? = nil
	local lastHitFlesh = false

	for p = 1, pellets do
		local angle = rng:NextNumber(0, math.pi * 2)
		local radius = math.sqrt(rng:NextNumber()) * maxRad
		local spreadDir = (lookCF * CFrame.Angles(math.sin(angle) * radius, math.cos(angle) * radius, 0)).LookVector.Unit

		local hitResult = Workspace:Raycast(origin, spreadDir * stats.Range, params)
		local endPos = if hitResult ~= nil then hitResult.Position else (origin + spreadDir * stats.Range)
		local hitNormal = if hitResult ~= nil then hitResult.Normal else nil
		local hitFlesh = false

		if hitResult ~= nil then
			local current: Instance? = hitResult.Instance
			local hitModel: Model? = nil
			while current ~= nil and current ~= Workspace do
				if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") ~= nil then
					hitModel = current
					break
				end
				current = current.Parent
			end

			if hitModel ~= nil then
				hitFlesh = true
				local isHeadshot = (hitResult.Instance.Name == "Head")
				local rawDamage = if isHeadshot
					then stats.Damage * stats.HeadshotMultiplier
					else stats.Damage
				MatchRegistry.ApplyDamage(myModel, hitModel, rawDamage, stats.Id, isHeadshot)
			end
		end

		if p == 1 then
			lastEndPos = endPos
			lastHitNormal = hitNormal
			lastHitFlesh = hitFlesh
		end
	end

	if bulletFXRemote ~= nil then
		bulletFXRemote:FireAllClients(muzzleStart, lastEndPos, lastHitNormal, lastHitFlesh, stats.Id)
	end
end

local function computePathAsync(bot: BotRuntime, destination: Vector3): ()
	if bot.IsComputingPath or bot.RootPart == nil then
		return
	end
	bot.IsComputingPath = true
	local startPos = bot.RootPart.Position

	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = 2.0,
			AgentHeight = 5.0,
			AgentCanJump = true,
			WaypointSpacing = 6,
		})
		local ok = pcall(function()
			path:ComputeAsync(startPos, destination)
		end)
		bot.IsComputingPath = false

		if ok and path.Status == Enum.PathStatus.Success and not bot.IsDead then
			bot.Waypoints = path:GetWaypoints()
			bot.WaypointIndex = 2
		else
			bot.Waypoints = {}
			bot.WaypointIndex = 1
		end
	end)
end

local function pickPatrolDestination(bot: BotRuntime): Vector3
	if #patrolPoints > 0 and rng:NextNumber() < 0.72 then
		return patrolPoints[rng:NextInteger(1, #patrolPoints)]
	end

	local myModel = bot.Model
	if myModel ~= nil then
		for _, player in Players:GetPlayers() do
			if player.Character ~= nil and MatchRegistry.CanAttack(myModel, player.Character) then
				local hrp = player.Character:FindFirstChild("HumanoidRootPart")
				if hrp ~= nil and hrp:IsA("BasePart") then
					return hrp.Position + Vector3.new(rng:NextNumber(-14, 14), 0, rng:NextNumber(-14, 14))
				end
			end
		end
	end

	return Vector3.new(rng:NextNumber(-45, 45), 3, rng:NextNumber(-45, 45))
end

local function stepBot(bot: BotRuntime, now: number, dt: number): ()
	local model = bot.Model
	local humanoid = bot.Humanoid
	local rootPart = bot.RootPart
	if bot.IsDead or model == nil or humanoid == nil or rootPart == nil or humanoid.Health <= 0 then
		return
	end

	if MatchRegistry.Phase ~= "InProgress" then
		humanoid:Move(Vector3.zero)
		return
	end

	-- Étourdissement par grenade Flash
	if now < bot.FlashedUntilClock then
		humanoid.WalkSpeed = 5
		humanoid:Move(rootPart.CFrame.RightVector * 0.5)
		return
	end

	local diff = GameConfig.Difficulties[MatchRegistry.Difficulty]
	local stats = WeaponConfig.Weapons[bot.Spec.WeaponId]
	humanoid.WalkSpeed = diff.MoveSpeed

	if bot.IsReloading then
		if now >= bot.ReloadEndClock then
			bot.IsReloading = false
			bot.MagAmmo = stats.MagazineSize
		end
	end

	local effectiveRange = math.min(diff.DetectionRange, stats.Range)
	local visibleEnemy = findNearestVisibleEnemy(bot, effectiveRange)
	if visibleEnemy ~= nil then
		if bot.TargetModel ~= visibleEnemy then
			bot.TargetModel = visibleEnemy
			bot.FirstSpottedClock = now
			bot.BurstRemaining = diff.BurstShots
		end
		bot.LastSightClock = now
	elseif bot.TargetModel ~= nil then
		local targetHum = bot.TargetModel:FindFirstChildOfClass("Humanoid")
		if targetHum == nil or targetHum.Health <= 0 or (now - bot.LastSightClock) > 1.2 then
			bot.TargetModel = nil
		end
	end

	if bot.TargetModel ~= nil and visibleEnemy ~= nil then
		local targetRoot = bot.TargetModel:FindFirstChild("HumanoidRootPart")
		if targetRoot ~= nil and targetRoot:IsA("BasePart") then
			humanoid.AutoRotate = false
			local flatLook = Vector3.new(targetRoot.Position.X, rootPart.Position.Y, targetRoot.Position.Z)
			if (flatLook - rootPart.Position).Magnitude > 0.5 then
				local targetCF = CFrame.lookAt(rootPart.Position, flatLook)
				rootPart.CFrame = rootPart.CFrame:Lerp(targetCF, math.min(1, dt * 12))
			end

			if now >= bot.NextStrafeClock then
				bot.NextStrafeClock = now + rng:NextNumber(0.55, 1.25)
				if rng:NextNumber() < diff.StrafeChance then
					bot.StrafeDir = if rng:NextNumber() < 0.5 then -1 else 1
				else
					bot.StrafeDir = 0
				end
			end

			local toEnemy = (flatLook - rootPart.Position)
			local dist = toEnemy.Magnitude
			local forward = if dist > 0.1 then toEnemy.Unit else rootPart.CFrame.LookVector
			local right = forward:Cross(Vector3.yAxis)
			local moveVec = right * bot.StrafeDir
			if stats.Category == "Shotgun" and dist > 26 then
				moveVec += forward * 0.9
			elseif dist > 48 and stats.Category ~= "Sniper" then
				moveVec += forward * 0.65
			elseif dist < 12 then
				moveVec -= forward * 0.6
			end
			humanoid:Move(moveVec)

			if not bot.IsReloading and (now - bot.FirstSpottedClock) >= diff.ReactionDelay then
				if bot.MagAmmo <= 0 then
					bot.IsReloading = true
					bot.ReloadEndClock = now + stats.ReloadTime
				elseif bot.BurstRemaining <= 0 then
					if now >= bot.NextBurstClock then
						bot.BurstRemaining = diff.BurstShots
					end
				elseif now >= bot.NextFireClock then
					local interval = WeaponConfig.GetFireInterval(stats) / math.max(0.25, diff.FireRateScale)
					bot.NextFireClock = now + interval
					bot.MagAmmo -= 1
					bot.BurstRemaining -= 1
					if bot.BurstRemaining <= 0 then
						bot.NextBurstClock = now + rng:NextNumber(0.25, 0.55)
					end
					performBotShot(bot, bot.TargetModel)
				end
			end
			return
		end
	end

	humanoid.AutoRotate = true

	if (rootPart.Position - bot.LastCheckPos).Magnitude < 1.2 then
		bot.StuckTimer += dt
		if bot.StuckTimer > 2.2 then
			bot.StuckTimer = 0
			humanoid.Jump = true
			bot.NextPathClock = 0
		end
	else
		bot.StuckTimer = 0
		bot.LastCheckPos = rootPart.Position
	end

	if now >= bot.NextPathClock or bot.WaypointIndex > #bot.Waypoints then
		bot.NextPathClock = now + rng:NextNumber(2.8, 4.5)
		computePathAsync(bot, pickPatrolDestination(bot))
	end

	local wp = bot.Waypoints[bot.WaypointIndex]
	if wp ~= nil then
		if wp.Action == Enum.PathWaypointAction.Jump then
			humanoid.Jump = true
		end
		humanoid:MoveTo(wp.Position)
		if (Vector3.new(wp.Position.X, 0, wp.Position.Z) - Vector3.new(rootPart.Position.X, 0, rootPart.Position.Z)).Magnitude < 4.2 then
			bot.WaypointIndex += 1
		end
	else
		humanoid:Move(rootPart.CFrame.LookVector)
	end
end

function BotManager.ApplyFlashbang(flashPos: Vector3, radius: number, duration: number): ()
	local now = os.clock()
	for _, bot in activeBots do
		if not bot.IsDead and bot.Model ~= nil and bot.HeadPart ~= nil then
			local dist = (bot.HeadPart.Position - flashPos).Magnitude
			if dist <= radius and hasLineOfSight(bot.Model, flashPos + Vector3.new(0, 0.5, 0), bot.HeadPart.Position) then
				bot.FlashedUntilClock = math.max(bot.FlashedUntilClock, now + duration)
				bot.TargetModel = nil
			end
		end
	end
end

function BotManager.Init(points: { Vector3 }, bulletRemote: RemoteEvent): ()
	patrolPoints = points
	bulletFXRemote = bulletRemote

	if not loopStarted then
		loopStarted = true
		task.spawn(function()
			local lastClock = os.clock()
			while true do
				local now = os.clock()
				local dt = math.clamp(now - lastClock, 0.01, 0.25)
				lastClock = now

				for _, bot in activeBots do
					stepBot(bot, now, dt)
				end
				task.wait(0.08)
			end
		end)
	end
end

function BotManager.ClearAllBots(): ()
	matchGeneration += 1
	for _, bot in activeBots do
		bot.RespawnToken += 1
		if bot.Model ~= nil then
			bot.Model:Destroy()
		end
	end
	table.clear(activeBots)
	botsFolder:ClearAllChildren()
end

local function createAndSpawnBotRuntime(spec: BotSpec, paletteIndex: number): ()
	local runtime: BotRuntime = {
		Spec = spec,
		PaletteIndex = paletteIndex,
		Model = nil,
		Humanoid = nil,
		RootPart = nil,
		HeadPart = nil,
		MuzzlePart = nil,
		MagAmmo = WeaponConfig.Weapons[spec.WeaponId].MagazineSize,
		IsReloading = false,
		ReloadEndClock = 0,
		FlashedUntilClock = 0,
		TargetModel = nil,
		FirstSpottedClock = 0,
		LastSightClock = 0,
		NextFireClock = 0,
		BurstRemaining = 0,
		NextBurstClock = 0,
		Waypoints = {},
		WaypointIndex = 1,
		NextPathClock = 0,
		IsComputingPath = false,
		StrafeDir = 0,
		NextStrafeClock = 0,
		LastCheckPos = Vector3.zero,
		StuckTimer = 0,
		IsDead = false,
		RespawnToken = 0,
	}
	activeBots[spec.Id] = runtime
	spawnBotBody(runtime)
end

function BotManager.SpawnBots(specs: { BotSpec }): ()
	BotManager.ClearAllBots()
	for idx, spec in specs do
		createAndSpawnBotRuntime(spec, idx)
	end
end

function BotManager.AddBot(spec: BotSpec, paletteIndex: number): ()
	if activeBots[spec.Id] ~= nil then
		return
	end
	createAndSpawnBotRuntime(spec, paletteIndex)
end

function BotManager.RemoveOneBot(preferredTeam: TeamId?): string?
	local candidate: BotRuntime? = nil
	for _, bot in activeBots do
		if preferredTeam == nil or bot.Spec.Team == preferredTeam then
			if bot.IsDead then
				candidate = bot
				break
			elseif candidate == nil then
				candidate = bot
			end
		end
	end

	-- Repli sur n'importe quel bot si aucun sur l'équipe préférée
	if candidate == nil and preferredTeam ~= nil then
		for _, bot in activeBots do
			if bot.IsDead then
				candidate = bot
				break
			elseif candidate == nil then
				candidate = bot
			end
		end
	end

	if candidate == nil then
		return nil
	end

	local removedId = candidate.Spec.Id
	candidate.RespawnToken += 1
	if candidate.Model ~= nil then
		candidate.Model:Destroy()
		candidate.Model = nil
	end
	activeBots[removedId] = nil
	return removedId
end

function BotManager.GetBotCount(): number
	local count = 0
	for _ in activeBots do
		count += 1
	end
	return count
end

function BotManager.GetAliveModels(): { Model }
	local list: { Model } = {}
	for _, bot in activeBots do
		if not bot.IsDead and bot.Model ~= nil and bot.Humanoid ~= nil and bot.Humanoid.Health > 0 then
			table.insert(list, bot.Model)
		end
	end
	return list
end

function BotManager.GetAllModels(): { Model }
	local list: { Model } = {}
	for _, bot in activeBots do
		if bot.Model ~= nil then
			table.insert(list, bot.Model)
		end
	end
	return list
end

function BotManager.ReassignOneBotTeam(fromTeam: TeamId, toTeam: TeamId): string?
	local candidate: BotRuntime? = nil
	for _, bot in activeBots do
		if bot.Spec.Team == fromTeam then
			if bot.IsDead then
				candidate = bot
				break
			elseif candidate == nil then
				candidate = bot
			end
		end
	end

	if candidate == nil then
		return nil
	end

	candidate.Spec.Team = toTeam
	candidate.RespawnToken += 1
	candidate.TargetModel = nil
	candidate.IsDead = false
	spawnBotBody(candidate)
	return candidate.Spec.Id
end

return BotManager
