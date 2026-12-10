--!strict

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local MatchRegistry = require(script.Parent.MatchRegistry)
local SpawnManager = require(script.Parent.SpawnManager)
local TastyCroustyManager = require(script.Parent.TastyCroustyManager)

export type ZombieKind = "NikeTech" | "Crawler" | "Sprinter67" | "TastyCrousti"

type ZombieRuntime = {
	Id: string,
	Kind: ZombieKind,
	Model: Model,
	Humanoid: Humanoid,
	RootPart: BasePart,
	HeadPart: BasePart?,
	WalkSpeed: number,
	AttackDamage: number,
	AttackRange: number,
	LastAttackClock: number,
	FlashedUntilClock: number,
	Waypoints: { PathWaypoint },
	WaypointIndex: number,
	NextPathClock: number,
	IsComputingPath: boolean,
	LastCheckPos: Vector3,
	StuckTimer: number,
	IsDead: boolean,
}

type AmmoDropRuntime = {
	Model: Model,
	Root: BasePart,
	BasePos: Vector3,
	SpawnClock: number,
	ExpiresAt: number,
}

local ZombieManager = {}

local zombiesFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("Zombies")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "Zombies"
	created.Parent = Workspace
	return created
end)()

local flokoStatuesFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("FlokoTransforms")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "FlokoTransforms"
	created.Parent = Workspace
	return created
end)()

local ammoDropsFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("ZombieAmmoDrops")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "ZombieAmmoDrops"
	created.Parent = Workspace
	return created
end)()

local FlokoPalettes = {
	{
		Hoodie = Color3.fromRGB(160, 166, 174),
		Pants = Color3.fromRGB(152, 158, 166),
		Tape = Color3.fromRGB(20, 22, 26),
		Shoes = Color3.fromRGB(244, 246, 250),
	},
	{
		Hoodie = Color3.fromRGB(36, 38, 44),
		Pants = Color3.fromRGB(32, 34, 40),
		Tape = Color3.fromRGB(14, 15, 18),
		Shoes = Color3.fromRGB(242, 244, 248),
	},
	{
		Hoodie = Color3.fromRGB(46, 62, 92),
		Pants = Color3.fromRGB(40, 52, 78),
		Tape = Color3.fromRGB(18, 20, 24),
		Shoes = Color3.fromRGB(244, 246, 250),
	},
}

local activeZombies: { [string]: ZombieRuntime } = {}
local activeAmmoDrops: { AmmoDropRuntime } = {}
local grenadeFXRemote: RemoteEvent? = nil
local waveClearedCallback: ((number) -> ())? = nil
local rng = Random.new()
local loopStarted = false
local generation = 0

local currentWave = 0
local waveTotalCount = 0
local waveSpawnedCount = 0
local waveKilledCount = 0
local nextSpawnClock = 0
local zombieIdCounter = 0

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

local function addSurfaceText(part: BasePart, face: Enum.NormalId, text: string, bgColor: Color3, textColor: Color3, sizePx: number): ()
	local sGui = Instance.new("SurfaceGui")
	sGui.Face = face
	sGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sGui.PixelsPerStud = 35
	sGui.Parent = part

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = bgColor
	lbl.BackgroundTransparency = 0.1
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.Oswald
	lbl.TextScaled = true
	lbl.TextSize = sizePx
	lbl.TextColor3 = textColor
	lbl.Text = text
	lbl.Parent = sGui
end

-- Transformation d'un zombie tué en "Floko en Nike Tech" !
local function spawnFlokoNikeTech(spawnCF: CFrame): ()
	local palette = FlokoPalettes[rng:NextInteger(1, #FlokoPalettes)]

	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = Color3.fromRGB(212, 174, 142)
	desc.TorsoColor = palette.Hoodie
	desc.LeftArmColor = palette.Hoodie
	desc.RightArmColor = palette.Hoodie
	desc.LeftLegColor = palette.Pants
	desc.RightLegColor = palette.Pants

	local ok, created = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)

	local flokoModel: Model
	if ok and created ~= nil and (created :: Instance):IsA("Model") then
		flokoModel = created :: Model
	else
		flokoModel = Instance.new("Model")
		local fallbackTorso = Instance.new("Part")
		fallbackTorso.Name = "UpperTorso"
		fallbackTorso.Size = Vector3.new(2, 2, 1)
		fallbackTorso.Color = palette.Hoodie
		fallbackTorso.Material = Enum.Material.Fabric
		fallbackTorso.Parent = flokoModel
		local fallbackHead = Instance.new("Part")
		fallbackHead.Name = "Head"
		fallbackHead.Size = Vector3.new(1.2, 1.2, 1.2)
		fallbackHead.Color = Color3.fromRGB(212, 174, 142)
		fallbackHead.CFrame = fallbackTorso.CFrame * CFrame.new(0, 1.6, 0)
		fallbackHead.Parent = flokoModel
		flokoModel.PrimaryPart = fallbackTorso
	end

	flokoModel.Name = "Floko_NikeTech"
	local defaultHealth = flokoModel:FindFirstChild("Health")
	if defaultHealth ~= nil then
		defaultHealth:Destroy()
	end

	local hum = flokoModel:FindFirstChildOfClass("Humanoid")
	if hum ~= nil then
		hum:Destroy()
	end

	flokoModel.Parent = flokoStatuesFolder
	local uprightPos = Vector3.new(spawnCF.Position.X, math.max(3.1, spawnCF.Position.Y), spawnCF.Position.Z)
	local lookFlat = Vector3.new(spawnCF.LookVector.X, 0, spawnCF.LookVector.Z)
	local uprightCF = if lookFlat.Magnitude > 0.05
		then CFrame.lookAt(uprightPos, uprightPos + lookFlat)
		else CFrame.new(uprightPos)
	flokoModel:PivotTo(uprightCF)

	for _, descPart in flokoModel:GetDescendants() do
		if descPart:IsA("BasePart") then
			descPart.Anchored = true
			descPart.CanCollide = false
			descPart.CanQuery = false
			descPart.CanTouch = false
		end
	end

	local torso = flokoModel:FindFirstChild("UpperTorso") or flokoModel:FindFirstChild("Torso")
	local lowerTorso = flokoModel:FindFirstChild("LowerTorso") or torso
	local head = flokoModel:FindFirstChild("Head")
	local rightLeg = flokoModel:FindFirstChild("RightUpperLeg") or flokoModel:FindFirstChild("Right Leg")
	local leftFoot = flokoModel:FindFirstChild("LeftFoot") or flokoModel:FindFirstChild("Left Leg")
	local rightFoot = flokoModel:FindFirstChild("RightFoot") or flokoModel:FindFirstChild("Right Leg")

	local function addAnchoredPiece(anchor: BasePart, name: string, size: Vector3, color: Color3, mat: Enum.Material, offset: CFrame): ()
		local p = attachWeldedPart(flokoModel, anchor, name, size, color, mat, offset)
		p.Anchored = true
	end

	if torso ~= nil and torso:IsA("BasePart") then
		addAnchoredPiece(torso, "TechZip", Vector3.new(0.07, 1.15, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0, -0.05, -0.51))
		addAnchoredPiece(torso, "TechChevron_L", Vector3.new(0.92, 0.09, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(-0.36, 0.12, -0.52) * CFrame.Angles(0, 0, math.rad(-26)))
		addAnchoredPiece(torso, "TechChevron_R", Vector3.new(0.92, 0.09, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0.36, 0.12, -0.52) * CFrame.Angles(0, 0, math.rad(26)))
		addAnchoredPiece(torso, "TechCrest", Vector3.new(0.24, 0.07, 0.04), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, CFrame.new(0.46, 0.34, -0.52) * CFrame.Angles(0, 0, math.rad(14)))
		addAnchoredPiece(torso, "TechHood", Vector3.new(1.18, 0.56, 0.54), palette.Hoodie, Enum.Material.Fabric, CFrame.new(0, 0.62, 0.34) * CFrame.Angles(math.rad(-18), 0, 0))
	end
	if lowerTorso ~= nil and lowerTorso:IsA("BasePart") then
		addAnchoredPiece(lowerTorso, "TechZipLower", Vector3.new(0.07, 0.45, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0, 0.05, -0.51))
	end
	if rightLeg ~= nil and rightLeg:IsA("BasePart") then
		addAnchoredPiece(rightLeg, "TechLegPocket", Vector3.new(0.08, 0.82, 0.30), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0.46, -0.05, 0))
	end
	for idx, foot in { leftFoot, rightFoot } do
		if foot ~= nil and foot:IsA("BasePart") then
			local yOff = if foot.Name == "LeftFoot" or foot.Name == "RightFoot" then -0.05 else -0.82
			addAnchoredPiece(foot, "SneakerBody_" .. tostring(idx), Vector3.new(0.98, 0.34, 1.15), palette.Shoes, Enum.Material.Leather, CFrame.new(0, yOff, -0.06))
			addAnchoredPiece(foot, "SneakerSole_" .. tostring(idx), Vector3.new(1.02, 0.14, 1.20), Color3.fromRGB(252, 252, 255), Enum.Material.SmoothPlastic, CFrame.new(0, yOff - 0.16, -0.06))
		end
	end
	if head ~= nil and head:IsA("BasePart") then
		addAnchoredPiece(head, "SkiMask", Vector3.new(1.24, 1.24, 1.24), Color3.fromRGB(20, 22, 26), Enum.Material.Fabric, CFrame.identity)
		addAnchoredPiece(head, "SkiMask_Eyes", Vector3.new(0.84, 0.24, 0.12), Color3.fromRGB(204, 166, 134), Enum.Material.SmoothPlastic, CFrame.new(0, 0.10, -0.58))
		addAnchoredPiece(head, "FlokoShades", Vector3.new(0.90, 0.22, 0.12), Color3.fromRGB(228, 168, 52), Enum.Material.Neon, CFrame.new(0, 0.11, -0.63))

		local billboard = Instance.new("BillboardGui")
		billboard.Name = "FlokoTag"
		billboard.Size = UDim2.fromOffset(170, 34)
		billboard.StudsOffset = Vector3.new(0, 2.3, 0)
		billboard.AlwaysOnTop = false
		billboard.MaxDistance = 65
		billboard.Adornee = head
		billboard.Parent = flokoModel

		local tagLbl = Instance.new("TextLabel")
		tagLbl.Size = UDim2.fromScale(1, 1)
		tagLbl.BackgroundColor3 = Color3.fromRGB(13, 15, 13)
		tagLbl.BackgroundTransparency = 0.25
		tagLbl.BorderSizePixel = 0
		tagLbl.Font = Enum.Font.Oswald
		tagLbl.TextSize = 18
		tagLbl.TextColor3 = Color3.fromRGB(228, 168, 52)
		tagLbl.Text = "FLOKO // NIKE TECH"
		tagLbl.Parent = billboard
	end

	task.delay(3.5, function()
		if flokoModel.Parent ~= nil then
			flokoModel:Destroy()
		end
	end)
end

-- Drop de munitions au sol
local function spawnAmmoDrop(position: Vector3): ()
	local model = Instance.new("Model")
	model.Name = "AmmoDrop"

	local crate = Instance.new("Part")
	crate.Name = "Crate"
	crate.Size = Vector3.new(1.6, 1.1, 1.2)
	crate.Color = Color3.fromRGB(72, 138, 66)
	crate.Material = Enum.Material.Metal
	crate.Anchored = true
	crate.CanCollide = false
	crate.CanQuery = false
	crate.CanTouch = false
	local dropPos = Vector3.new(position.X, 1.4, position.Z)
	crate.CFrame = CFrame.new(dropPos)
	crate.Parent = model

	local stripe = Instance.new("Part")
	stripe.Name = "GlowBand"
	stripe.Size = Vector3.new(1.66, 0.22, 1.26)
	stripe.Color = Color3.fromRGB(228, 168, 52)
	stripe.Material = Enum.Material.Neon
	stripe.Anchored = true
	stripe.CanCollide = false
	stripe.CanQuery = false
	stripe.CanTouch = false
	stripe.CFrame = crate.CFrame
	stripe.Parent = model

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(165, 255, 110)
	light.Range = 11
	light.Brightness = 1.8
	light.Parent = crate

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(140, 28)
	billboard.StudsOffset = Vector3.new(0, 1.6, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 42
	billboard.Adornee = crate
	billboard.Parent = model

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(13, 15, 13)
	lbl.BackgroundTransparency = 0.25
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.Oswald
	lbl.TextSize = 15
	lbl.TextColor3 = Color3.fromRGB(162, 240, 120)
	lbl.Text = "+ MUNITIONS"
	lbl.Parent = billboard

	model.PrimaryPart = crate
	model.Parent = ammoDropsFolder

	local now = os.clock()
	table.insert(activeAmmoDrops, {
		Model = model,
		Root = crate,
		BasePos = dropPos,
		SpawnClock = now,
		ExpiresAt = now + GameConfig.Zombies.AmmoDropDuration,
	})
end

local function pickZombieKind(wave: number, spawnIdx: number): ZombieKind
	-- Le tank Tasty Crousti apparaît dès la manche 2 (au moins 1 toutes les 5 apparitions)
	if wave >= 2 and (spawnIdx % 5 == 0) then
		return "TastyCrousti"
	end
	local roll = rng:NextNumber()
	if wave >= 2 and roll < 0.22 then
		return "Sprinter67"
	elseif roll < 0.42 then
		return "Crawler"
	elseif wave >= 3 and roll < 0.56 then
		return "Sprinter67"
	end
	return "NikeTech"
end

local function buildCrawlerRig(zombieId: string, maxHp: number): Model
	local model = Instance.new("Model")
	model.Name = "Zombie_Crawler_" .. zombieId
	local skinColor = Color3.fromRGB(108, 138, 86)
	local clothColor = Color3.fromRGB(38, 42, 38)

	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 1.4, 2)
	hrp.Transparency = 1
	hrp.CanCollide = false
	hrp.Parent = model

	-- Corps allongé bas au ras du sol
	local torso = attachWeldedPart(model, hrp, "Torso", Vector3.new(1.8, 0.9, 2.2), clothColor, Enum.Material.Fabric, CFrame.new(0, -0.3, 0.2))
	local head = attachWeldedPart(model, torso, "Head", Vector3.new(1.1, 1.1, 1.1), skinColor, Enum.Material.SmoothPlastic, CFrame.new(0, 0.35, -1.25))
	attachWeldedPart(model, torso, "Left Arm", Vector3.new(0.65, 0.65, 1.9), skinColor, Enum.Material.SmoothPlastic, CFrame.new(-1.1, -0.1, -1.1) * CFrame.Angles(math.rad(-8), math.rad(12), 0))
	attachWeldedPart(model, torso, "Right Arm", Vector3.new(0.65, 0.65, 1.9), skinColor, Enum.Material.SmoothPlastic, CFrame.new(1.1, -0.1, -1.1) * CFrame.Angles(math.rad(-8), math.rad(-12), 0))

	-- Yeux lumineux du rampant
	attachWeldedPart(model, head, "ZombieEye_L", Vector3.new(0.18, 0.14, 0.10), Color3.fromRGB(185, 255, 85), Enum.Material.Neon, CFrame.new(-0.22, 0.14, -0.54))
	attachWeldedPart(model, head, "ZombieEye_R", Vector3.new(0.18, 0.14, 0.10), Color3.fromRGB(185, 255, 85), Enum.Material.Neon, CFrame.new(0.22, 0.14, -0.54))

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = maxHp
	hum.Health = maxHp
	hum.HipHeight = 0.25
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.BreakJointsOnDeath = false
	hum.Parent = model

	model.PrimaryPart = hrp
	return model
end

local function buildZombieRig(zombieId: string, kind: ZombieKind, maxHp: number): Model
	if kind == "Crawler" then
		return buildCrawlerRig(zombieId, maxHp)
	end

	local skinColor = Color3.fromRGB(116, 146, 94)
	local shirtColor: Color3
	local pantsColor: Color3
	local scaleMult = 1.0

	if kind == "NikeTech" then
		shirtColor = Color3.fromRGB(145, 150, 156) -- Nike Tech gris chiné zombie
		pantsColor = Color3.fromRGB(132, 138, 144)
	elseif kind == "Sprinter67" then
		shirtColor = Color3.fromRGB(24, 30, 44) -- Maillot 67 bleu nuit/rouge
		pantsColor = Color3.fromRGB(26, 28, 32)
	else -- TastyCrousti (Tank)
		shirtColor = Color3.fromRGB(224, 122, 26) -- Tenue Tasty Crousti orange doré
		pantsColor = Color3.fromRGB(36, 30, 26)
		scaleMult = 1.35
	end

	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = skinColor
	desc.TorsoColor = shirtColor
	desc.LeftArmColor = skinColor
	desc.RightArmColor = skinColor
	desc.LeftLegColor = pantsColor
	desc.RightLegColor = pantsColor
	if kind == "TastyCrousti" then
		desc.HeightScale = 1.32
		desc.WidthScale = 1.45
		desc.DepthScale = 1.38
		desc.HeadScale = 1.22
	elseif kind == "Sprinter67" then
		desc.HeightScale = 0.98
		desc.WidthScale = 0.88
		desc.DepthScale = 0.88
	end

	local ok, created = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)

	local model: Model
	if ok and created ~= nil and (created :: Instance):IsA("Model") then
		model = created :: Model
		model.Name = "Zombie_" .. kind .. "_" .. zombieId
	else
		model = Instance.new("Model")
		model.Name = "Zombie_" .. kind .. "_" .. zombieId
		local hrp = Instance.new("Part")
		hrp.Name = "HumanoidRootPart"
		hrp.Size = Vector3.new(2 * scaleMult, 2 * scaleMult, 1 * scaleMult)
		hrp.Transparency = 1
		hrp.CanCollide = false
		hrp.Parent = model

		local torso = attachWeldedPart(model, hrp, "Torso", Vector3.new(2 * scaleMult, 2 * scaleMult, 1 * scaleMult), shirtColor, Enum.Material.Fabric, CFrame.identity)
		attachWeldedPart(model, torso, "Head", Vector3.new(1.2 * scaleMult, 1.2 * scaleMult, 1.2 * scaleMult), skinColor, Enum.Material.SmoothPlastic, CFrame.new(0, 1.6 * scaleMult, 0))
		attachWeldedPart(model, torso, "Left Arm", Vector3.new(0.85 * scaleMult, 2 * scaleMult, 0.85 * scaleMult), skinColor, Enum.Material.SmoothPlastic, CFrame.new(-1.45 * scaleMult, 0.35 * scaleMult, -0.75 * scaleMult) * CFrame.Angles(math.rad(82), 0, 0))
		attachWeldedPart(model, torso, "Right Arm", Vector3.new(0.85 * scaleMult, 2 * scaleMult, 0.85 * scaleMult), skinColor, Enum.Material.SmoothPlastic, CFrame.new(1.45 * scaleMult, 0.35 * scaleMult, -0.75 * scaleMult) * CFrame.Angles(math.rad(82), 0, 0))

		local hum = Instance.new("Humanoid")
		hum.HipHeight = 2 * scaleMult
		hum.Parent = model
		model.PrimaryPart = hrp
	end

	local defaultHealth = model:FindFirstChild("Health")
	if defaultHealth ~= nil then
		defaultHealth:Destroy()
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		humanoid.MaxHealth = maxHp
		humanoid.Health = maxHp
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.BreakJointsOnDeath = false
	end

	local head = model:FindFirstChild("Head")
	local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	local rightArm = model:FindFirstChild("RightHand") or model:FindFirstChild("Right Arm") or model:FindFirstChild("RightLowerArm")
	local rightLeg = model:FindFirstChild("RightUpperLeg") or model:FindFirstChild("Right Leg")

	-- Yeux lumineux selon le type
	if head ~= nil and head:IsA("BasePart") then
		local eyeColor = if kind == "Sprinter67"
			then Color3.fromRGB(255, 65, 65)
			elseif kind == "TastyCrousti" then Color3.fromRGB(255, 168, 35)
			else Color3.fromRGB(185, 255, 85)
		attachWeldedPart(model, head, "ZombieEye_L", Vector3.new(0.18 * scaleMult, 0.14 * scaleMult, 0.10), eyeColor, Enum.Material.Neon, CFrame.new(-0.22 * scaleMult, 0.14 * scaleMult, -0.58 * scaleMult))
		attachWeldedPart(model, head, "ZombieEye_R", Vector3.new(0.18 * scaleMult, 0.14 * scaleMult, 0.10), eyeColor, Enum.Material.Neon, CFrame.new(0.22 * scaleMult, 0.14 * scaleMult, -0.58 * scaleMult))
	end

	if kind == "NikeTech" and torso ~= nil and torso:IsA("BasePart") then
		local tape = Color3.fromRGB(20, 22, 26)
		attachWeldedPart(model, torso, "TechZip", Vector3.new(0.07, 1.15, 0.06), tape, Enum.Material.SmoothPlastic, CFrame.new(0, -0.05, -0.51))
		attachWeldedPart(model, torso, "TechChevron_L", Vector3.new(0.92, 0.09, 0.06), tape, Enum.Material.SmoothPlastic, CFrame.new(-0.36, 0.12, -0.52) * CFrame.Angles(0, 0, math.rad(-26)))
		attachWeldedPart(model, torso, "TechChevron_R", Vector3.new(0.92, 0.09, 0.06), tape, Enum.Material.SmoothPlastic, CFrame.new(0.36, 0.12, -0.52) * CFrame.Angles(0, 0, math.rad(26)))
		attachWeldedPart(model, torso, "TechHood", Vector3.new(1.18, 0.56, 0.54), shirtColor, Enum.Material.Fabric, CFrame.new(0, 0.62, 0.34) * CFrame.Angles(math.rad(-18), 0, 0))
		if rightLeg ~= nil and rightLeg:IsA("BasePart") then
			attachWeldedPart(model, rightLeg, "TechLegPocket", Vector3.new(0.08, 0.82, 0.30), tape, Enum.Material.SmoothPlastic, CFrame.new(0.46, -0.05, 0))
		end
	elseif kind == "Sprinter67" and torso ~= nil and torso:IsA("BasePart") then
		-- Plaque "67" sur le torse et le dos + bandeau rouge sur la tête
		local badgeFront = attachWeldedPart(model, torso, "Jersey67_F", Vector3.new(1.05, 0.85, 0.06), Color3.fromRGB(16, 18, 24), Enum.Material.SmoothPlastic, CFrame.new(0, 0.05, -0.53))
		addSurfaceText(badgeFront, Enum.NormalId.Front, "67", Color3.fromRGB(16, 18, 24), Color3.fromRGB(255, 72, 72), 24)
		local badgeBack = attachWeldedPart(model, torso, "Jersey67_B", Vector3.new(1.05, 0.85, 0.06), Color3.fromRGB(16, 18, 24), Enum.Material.SmoothPlastic, CFrame.new(0, 0.05, 0.53))
		addSurfaceText(badgeBack, Enum.NormalId.Back, "67", Color3.fromRGB(16, 18, 24), Color3.fromRGB(255, 72, 72), 24)
		if head ~= nil and head:IsA("BasePart") then
			attachWeldedPart(model, head, "Headband67", Vector3.new(1.26, 0.20, 1.26), Color3.fromRGB(220, 48, 48), Enum.Material.Fabric, CFrame.new(0, 0.36, 0))
		end
	elseif kind == "TastyCrousti" then
		-- Tank Tasty Crousti + boîte Tasty Crousti tenue dans la main !
		if torso ~= nil and torso:IsA("BasePart") then
			local apron = attachWeldedPart(model, torso, "TastyApron", Vector3.new(1.5, 1.25, 0.08), Color3.fromRGB(175, 42, 32), Enum.Material.Fabric, CFrame.new(0, -0.05, -0.74))
			addSurfaceText(apron, Enum.NormalId.Front, "TASTY CROUSTI", Color3.fromRGB(175, 42, 32), Color3.fromRGB(255, 224, 96), 16)
		end
		if rightArm ~= nil and rightArm:IsA("BasePart") then
			local box = attachWeldedPart(
				model,
				rightArm,
				"TastyCroustiBox",
				Vector3.new(1.2, 1.05, 1.2),
				Color3.fromRGB(198, 44, 34),
				Enum.Material.Cardboard,
				CFrame.new(0, -0.45, -0.65)
			)
			attachWeldedPart(model, box, "BoxLidBand", Vector3.new(1.24, 0.22, 1.24), Color3.fromRGB(245, 186, 48), Enum.Material.SmoothPlastic, CFrame.new(0, 0.42, 0))
			addSurfaceText(box, Enum.NormalId.Front, "TASTY\nCROUSTI", Color3.fromRGB(198, 44, 34), Color3.fromRGB(255, 228, 108), 16)
			-- Morceaux croustillants dorés qui dépassent de la boîte
			attachWeldedPart(model, box, "CroustiTender_1", Vector3.new(0.42, 0.55, 0.36), Color3.fromRGB(218, 144, 48), Enum.Material.Pebble, CFrame.new(-0.24, 0.58, -0.1) * CFrame.Angles(0, 0, math.rad(14)))
			attachWeldedPart(model, box, "CroustiTender_2", Vector3.new(0.44, 0.62, 0.38), Color3.fromRGB(205, 132, 42), Enum.Material.Pebble, CFrame.new(0.22, 0.60, 0.08) * CFrame.Angles(math.rad(-10), 0, math.rad(-16)))
			attachWeldedPart(model, box, "CroustiTender_3", Vector3.new(0.38, 0.52, 0.40), Color3.fromRGB(226, 154, 56), Enum.Material.Pebble, CFrame.new(0.0, 0.56, 0.24) * CFrame.Angles(math.rad(18), 0, 0))
		end
		if head ~= nil and head:IsA("BasePart") then
			local billboard = Instance.new("BillboardGui")
			billboard.Size = UDim2.fromOffset(170, 28)
			billboard.StudsOffset = Vector3.new(0, 2.7, 0)
			billboard.AlwaysOnTop = false
			billboard.MaxDistance = 75
			billboard.Adornee = head
			billboard.Parent = model

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundColor3 = Color3.fromRGB(13, 15, 13)
			lbl.BackgroundTransparency = 0.25
			lbl.BorderSizePixel = 0
			lbl.Font = Enum.Font.Oswald
			lbl.TextSize = 15
			lbl.TextColor3 = Color3.fromRGB(245, 186, 48)
			lbl.Text = "TANK // TASTY CROUSTI"
			lbl.Parent = billboard
		end
	end

	return model
end

local function spawnOneZombie(): ()
	zombieIdCounter += 1
	local zombieId = "zombie_" .. tostring(zombieIdCounter)
	local cfg = GameConfig.Zombies
	local kind = pickZombieKind(currentWave, waveSpawnedCount + 1)

	local baseHp = cfg.BaseHealth + (currentWave - 1) * cfg.HealthPerWave
	local baseSpeed = math.min(cfg.MaxSpeed, cfg.BaseSpeed + (currentWave - 1) * cfg.SpeedPerWave)

	local maxHp = baseHp
	local moveSpeed = baseSpeed
	local atkDamage = cfg.AttackDamage
	local atkRange = cfg.AttackRange
	local displayLabel = "ZOMBIE NIKE TECH"

	if kind == "Crawler" then
		maxHp = math.round(baseHp * 0.65)
		moveSpeed = baseSpeed * 0.80
		atkDamage = 20
		atkRange = 5.0
		displayLabel = "ZOMBIE RAMPANT"
	elseif kind == "Sprinter67" then
		maxHp = math.round(baseHp * 0.72)
		moveSpeed = math.min(24.0, baseSpeed * 1.52)
		atkDamage = 22
		displayLabel = "ZOMBIE 67"
	elseif kind == "TastyCrousti" then
		maxHp = math.round(baseHp * 3.2)
		moveSpeed = baseSpeed * 0.76
		atkDamage = 44
		atkRange = 6.4
		displayLabel = "ZOMBIE TASTY CROUSTI"
	end

	local model = buildZombieRig(zombieId, kind, maxHp)
	model:SetAttribute("IsBot", true)
	model:SetAttribute("IsZombie", true)
	model:SetAttribute("ZombieKind", kind)
	model:SetAttribute("ParticipantId", zombieId)
	model:SetAttribute("BotDisplayName", displayLabel)
	model:SetAttribute("Team", "Zombie")
	model:SetAttribute("LastDamagedClock", 0)
	model:SetAttribute("EliminationRecorded", false)

	local spawnCF = SpawnManager.GetBestSpawnCFrame("Zombie", "ZOMBIES", nil)
	model.Parent = zombiesFolder
	model:PivotTo(spawnCF)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local rootPart = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local headPart = model:FindFirstChild("Head") :: BasePart?
	if humanoid == nil or rootPart == nil then
		model:Destroy()
		return
	end
	humanoid.WalkSpeed = moveSpeed

	local runtime: ZombieRuntime = {
		Id = zombieId,
		Kind = kind,
		Model = model,
		Humanoid = humanoid,
		RootPart = rootPart,
		HeadPart = headPart,
		WalkSpeed = moveSpeed,
		AttackDamage = atkDamage,
		AttackRange = atkRange,
		LastAttackClock = 0,
		FlashedUntilClock = 0,
		Waypoints = {},
		WaypointIndex = 1,
		NextPathClock = 0,
		IsComputingPath = false,
		LastCheckPos = rootPart.Position,
		StuckTimer = 0,
		IsDead = false,
	}
	activeZombies[zombieId] = runtime
	waveSpawnedCount += 1

	local capturedGen = generation
	humanoid.Died:Connect(function()
		if runtime.IsDead or capturedGen ~= generation then
			return
		end
		runtime.IsDead = true
		activeZombies[zombieId] = nil
		waveKilledCount += 1
		MatchRegistry.ZombiesRemaining = math.max(0, waveTotalCount - waveKilledCount)

		local deathCF = rootPart.CFrame
		if model.Parent ~= nil then
			model:Destroy()
		end

		if grenadeFXRemote ~= nil then
			grenadeFXRemote:FireAllClients("FlokoTransform", deathCF.Position, 8, 0)
		end
		spawnFlokoNikeTech(deathCF)

		-- Chance de drop de munitions
		local dropChance = if kind == "TastyCrousti" then cfg.TankAmmoDropChance else cfg.AmmoDropChance
		if rng:NextNumber() < dropChance then
			spawnAmmoDrop(deathCF.Position)
		end

		if waveKilledCount >= waveTotalCount and MatchRegistry.Phase == "InProgress" then
			if waveClearedCallback ~= nil then
				task.spawn(waveClearedCallback, currentWave)
			end
		end
	end)
end

local function findNearestAlivePlayer(fromPos: Vector3): (Model?, BasePart?)
	local bestChar: Model? = nil
	local bestRoot: BasePart? = nil
	local bestDist = math.huge

	for _, player in Players:GetPlayers() do
		local char = player.Character
		if char ~= nil then
			local hum = char:FindFirstChildOfClass("Humanoid")
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hum ~= nil and hum.Health > 0 and hrp ~= nil and hrp:IsA("BasePart") then
				local dist = (hrp.Position - fromPos).Magnitude
				if dist < bestDist then
					bestDist = dist
					bestChar = char
					bestRoot = hrp
				end
			end
		end
	end

	return bestChar, bestRoot
end

local function hasDirectPathSight(zombieModel: Model, fromPos: Vector3, toPos: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local ignore: { Instance } = { zombieModel, zombiesFolder, flokoStatuesFolder, ammoDropsFolder }
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore

	local delta = toPos - fromPos
	if delta.Magnitude < 1 then
		return true
	end
	return Workspace:Raycast(fromPos, delta, params) == nil
end

local function computePathAsync(zombie: ZombieRuntime, destination: Vector3): ()
	if zombie.IsComputingPath or zombie.IsDead then
		return
	end
	zombie.IsComputingPath = true
	local startPos = zombie.RootPart.Position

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
		zombie.IsComputingPath = false

		if ok and path.Status == Enum.PathStatus.Success and not zombie.IsDead then
			zombie.Waypoints = path:GetWaypoints()
			zombie.WaypointIndex = 2
		else
			zombie.Waypoints = {}
			zombie.WaypointIndex = 1
		end
	end)
end

local function stepZombie(zombie: ZombieRuntime, now: number, dt: number): ()
	if zombie.IsDead or zombie.Humanoid.Health <= 0 then
		return
	end
	if MatchRegistry.Phase ~= "InProgress" or MatchRegistry.Mode ~= "ZOMBIES" then
		zombie.Humanoid:Move(Vector3.zero)
		return
	end

	if now < zombie.FlashedUntilClock then
		zombie.Humanoid.WalkSpeed = 4
		zombie.Humanoid:Move(zombie.RootPart.CFrame.RightVector * 0.4)
		return
	end

	local cfg = GameConfig.Zombies
	zombie.Humanoid.WalkSpeed = zombie.WalkSpeed

	local targetChar, targetRoot = findNearestAlivePlayer(zombie.RootPart.Position)
	local playerDist = if targetRoot ~= nil then (targetRoot.Position - zombie.RootPart.Position).Magnitude else math.huge

	-- Priorité : attaquer un joueur proche dans le hood (<= 28 studs), sinon foncer détruire le Tasty Crousty !
	local attackTasty = TastyCroustyManager.IsActive() and (targetRoot == nil or playerDist > 28)
	local goalPosition: Vector3
	if attackTasty then
		goalPosition = TastyCroustyManager.GetCenterPosition() + Vector3.new(0, 2, 0)
		local tastyCfg = GameConfig.TastyCrousty
		local planarDist = (
			Vector3.new(goalPosition.X, 0, goalPosition.Z)
			- Vector3.new(zombie.RootPart.Position.X, 0, zombie.RootPart.Position.Z)
		).Magnitude

		if planarDist <= tastyCfg.FlokoAttackRange then
			zombie.Humanoid:Move(Vector3.zero)
			if (now - zombie.LastAttackClock) >= cfg.AttackCooldown then
				zombie.LastAttackClock = now
				if grenadeFXRemote ~= nil then
					grenadeFXRemote:FireAllClients("ZombieSwipe", zombie.RootPart.Position, 0, 0)
				end
				TastyCroustyManager.ApplyFlokoDamage(tastyCfg.FlokoBaseDamage + math.max(0, currentWave - 1) * 3)
			end
			return
		end
	elseif targetChar ~= nil and targetRoot ~= nil then
		goalPosition = targetRoot.Position
		if playerDist <= zombie.AttackRange and (now - zombie.LastAttackClock) >= cfg.AttackCooldown then
			zombie.LastAttackClock = now
			if grenadeFXRemote ~= nil then
				grenadeFXRemote:FireAllClients("ZombieSwipe", zombie.RootPart.Position, 0, 0)
			end
			MatchRegistry.ApplyDamage(zombie.Model, targetChar, zombie.AttackDamage, "ZOMBIE_CLAW", false)
		end
	else
		zombie.Humanoid:Move(Vector3.zero)
		return
	end

	local dist = (goalPosition - zombie.RootPart.Position).Magnitude

	-- Déplacement : direct à courte portée si ligne de vue libre, sinon Pathfinding
	if dist <= 26 and hasDirectPathSight(zombie.Model, zombie.RootPart.Position + Vector3.new(0, 2, 0), goalPosition + Vector3.new(0, 2, 0)) then
		zombie.Humanoid:MoveTo(goalPosition)
		return
	end

	if (zombie.RootPart.Position - zombie.LastCheckPos).Magnitude < 1.0 then
		zombie.StuckTimer += dt
		if zombie.StuckTimer > 2.0 then
			zombie.StuckTimer = 0
			zombie.Humanoid.Jump = true
			zombie.NextPathClock = 0
		end
	else
		zombie.StuckTimer = 0
		zombie.LastCheckPos = zombie.RootPart.Position
	end

	if now >= zombie.NextPathClock or zombie.WaypointIndex > #zombie.Waypoints then
		zombie.NextPathClock = now + 1.25
		computePathAsync(zombie, goalPosition)
	end

	local wp = zombie.Waypoints[zombie.WaypointIndex]
	if wp ~= nil then
		if wp.Action == Enum.PathWaypointAction.Jump then
			zombie.Humanoid.Jump = true
		end
		zombie.Humanoid:MoveTo(wp.Position)
		if (Vector3.new(wp.Position.X, 0, wp.Position.Z) - Vector3.new(zombie.RootPart.Position.X, 0, zombie.RootPart.Position.Z)).Magnitude < 4.2 then
			zombie.WaypointIndex += 1
		end
	else
		zombie.Humanoid:MoveTo(goalPosition)
	end
end

local function stepAmmoDrops(now: number): ()
	for i = #activeAmmoDrops, 1, -1 do
		local drop = activeAmmoDrops[i]
		if drop.Model.Parent == nil or now >= drop.ExpiresAt then
			if drop.Model.Parent ~= nil then
				drop.Model:Destroy()
			end
			table.remove(activeAmmoDrops, i)
		else
			-- Rotation légère visuelle
			local age = now - drop.SpawnClock
			local bobY = math.sin(age * 3.5) * 0.2
			local cf = CFrame.new(drop.BasePos + Vector3.new(0, bobY, 0)) * CFrame.Angles(0, age * 1.8, 0)
			drop.Model:PivotTo(cf)

			local pickedUp = false
			for _, player in Players:GetPlayers() do
				local char = player.Character
				local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
				local hrp = if char ~= nil then char:FindFirstChild("HumanoidRootPart") else nil
				if hum ~= nil and hum.Health > 0 and hrp ~= nil and hrp:IsA("BasePart") then
					if (hrp.Position - drop.BasePos).Magnitude <= 5.0 then
						if MatchRegistry.GrantAmmoDrop(player) then
							pickedUp = true
							break
						end
					end
				end
			end

			if pickedUp then
				drop.Model:Destroy()
				table.remove(activeAmmoDrops, i)
			end
		end
	end
end

function ZombieManager.Init(fxRemote: RemoteEvent, onWaveCleared: (number) -> ()): ()
	grenadeFXRemote = fxRemote
	waveClearedCallback = onWaveCleared

	if not loopStarted then
		loopStarted = true
		task.spawn(function()
			local lastClock = os.clock()
			while true do
				local now = os.clock()
				local dt = math.clamp(now - lastClock, 0.01, 0.25)
				lastClock = now

				if MatchRegistry.Mode == "ZOMBIES" and MatchRegistry.Phase == "InProgress" then
					if waveSpawnedCount < waveTotalCount and now >= nextSpawnClock then
						local aliveCount = 0
						for _ in activeZombies do
							aliveCount += 1
						end
						if aliveCount < GameConfig.Zombies.MaxConcurrentAlive then
							nextSpawnClock = now + 0.72
							spawnOneZombie()
						end
					end

					for _, zombie in activeZombies do
						stepZombie(zombie, now, dt)
					end
					stepAmmoDrops(now)
				end

				task.wait(0.08)
			end
		end)
	end
end

function ZombieManager.ClearAll(): ()
	generation += 1
	currentWave = 0
	waveTotalCount = 0
	waveSpawnedCount = 0
	waveKilledCount = 0
	for _, z in activeZombies do
		if z.Model.Parent ~= nil then
			z.Model:Destroy()
		end
	end
	table.clear(activeZombies)
	table.clear(activeAmmoDrops)
	zombiesFolder:ClearAllChildren()
	flokoStatuesFolder:ClearAllChildren()
	ammoDropsFolder:ClearAllChildren()
end

function ZombieManager.StartWave(waveNum: number): ()
	currentWave = waveNum
	local cfg = GameConfig.Zombies
	local playerBonus = math.max(0, #Players:GetPlayers() - 1) * 3
	waveTotalCount = cfg.BaseCount + (waveNum - 1) * cfg.CountPerWave + playerBonus
	waveSpawnedCount = 0
	waveKilledCount = 0
	nextSpawnClock = os.clock() + 0.4

	MatchRegistry.ZombieWave = waveNum
	MatchRegistry.ZombiesRemaining = waveTotalCount
	MatchRegistry.WaveIntermission = 0

	if grenadeFXRemote ~= nil then
		grenadeFXRemote:FireAllClients("WaveStart", Vector3.zero, waveNum, 0)
	end
end

function ZombieManager.ApplyFlashbang(flashPos: Vector3, radius: number, duration: number): ()
	local now = os.clock()
	for _, zombie in activeZombies do
		if not zombie.IsDead then
			local dist = (zombie.RootPart.Position - flashPos).Magnitude
			if dist <= radius then
				zombie.FlashedUntilClock = math.max(zombie.FlashedUntilClock, now + duration)
			end
		end
	end
end

function ZombieManager.GetAliveModels(): { Model }
	local list: { Model } = {}
	for _, zombie in activeZombies do
		if not zombie.IsDead and zombie.Humanoid.Health > 0 then
			table.insert(list, zombie.Model)
		end
	end
	return list
end

return ZombieManager
