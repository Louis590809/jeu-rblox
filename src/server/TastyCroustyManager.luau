--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local MatchRegistry = require(script.Parent.MatchRegistry)

type TastyCroustyStatePayload = GameConfig.TastyCroustyStatePayload

local TastyCroustyManager = {}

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

local tastyUpdateRemote = ensureRemoteEvent(remotesFolder, "TastyCroustyUpdate")
local bulletFXRemote = ensureRemoteEvent(remotesFolder, "BulletFX")

local baseFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("TastyCroustyBase")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "TastyCroustyBase"
	created.Parent = Workspace
	return created
end)()

type PadVisual = {
	Pad: Part,
	TitleLabel: TextLabel,
	PriceLabel: TextLabel,
}

type TurretRig = {
	Head: Part,
	Barrel: Part,
	MuzzlePos: Vector3,
	LastFireClock: number,
}

local isActive = false
local currentHealth = 1500
local maxHealth = 1500
local barricadeLevel = 0
local turretCount = 0
local fryerLevel = 0

local playerWeaponTiers: { [Player]: number } = {}
local playerPadCooldowns: { [Player]: number } = {}
local padConnections: { RBXScriptConnection } = {}
local padVisuals: { [string]: PadVisual } = {}
local activeTurrets: { TurretRig } = {}
local barricadesFolder: Folder? = nil
local fryersFolder: Folder? = nil
local turretsFolder: Folder? = nil
local hpBillboardFill: Frame? = nil
local hpBillboardText: TextLabel? = nil

local onDestroyedCallback: (() -> ())? = nil
local getZombieModelsFn: (() -> { Model })? = nil
local loopStarted = false

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = if canCollide ~= nil then canCollide else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function getIncomePerSec(): number
	if fryerLevel <= 0 then
		return 0
	end
	local incomes = GameConfig.TastyCrousty.FryerIncomePerSec
	return incomes[math.min(fryerLevel, #incomes)] or 0
end

local function buildStateForPlayer(player: Player?, notice: string?): TastyCroustyStatePayload
	local tier = if player ~= nil then (playerWeaponTiers[player] or 0) else 0
	return {
		Active = isActive,
		Health = math.max(0, math.ceil(currentHealth)),
		MaxHealth = maxHealth,
		BarricadeLevel = barricadeLevel,
		TurretCount = turretCount,
		FryerLevel = fryerLevel,
		IncomePerSec = getIncomePerSec(),
		PlayerWeaponTier = tier,
		Notice = notice,
	}
end

local function updateWorldHealthBar(): ()
	local ratio = math.clamp(currentHealth / math.max(1, maxHealth), 0, 1)
	if hpBillboardFill ~= nil then
		hpBillboardFill.Size = UDim2.fromScale(ratio, 1)
		if ratio <= 0.30 then
			hpBillboardFill.BackgroundColor3 = Color3.fromRGB(222, 62, 52)
		elseif ratio <= 0.60 then
			hpBillboardFill.BackgroundColor3 = Color3.fromRGB(234, 158, 56)
		else
			hpBillboardFill.BackgroundColor3 = Color3.fromRGB(142, 206, 118)
		end
	end
	if hpBillboardText ~= nil then
		hpBillboardText.Text = string.format("TASTY CROUSTY  %d / %d PV", math.max(0, math.ceil(currentHealth)), maxHealth)
	end
end

local function broadcastState(notice: string?): ()
	updateWorldHealthBar()
	for _, player in Players:GetPlayers() do
		tastyUpdateRemote:FireClient(player, buildStateForPlayer(player, notice))
	end
end

local function syncSinglePlayer(player: Player, notice: string?): ()
	tastyUpdateRemote:FireClient(player, buildStateForPlayer(player, notice))
end

local function refreshPadLabels(): ()
	local cfg = GameConfig.TastyCrousty

	local barVis = padVisuals.BARRICADES
	if barVis ~= nil then
		local nextLvl = barricadeLevel + 1
		local cost = cfg.BarricadeCosts[nextLvl]
		if cost ~= nil then
			barVis.TitleLabel.Text = string.format("BARRICADES N%d", nextLvl)
			barVis.PriceLabel.Text = string.format("%d $", cost)
			barVis.Pad.Color = Color3.fromRGB(240, 138, 44)
		else
			barVis.TitleLabel.Text = "BARRICADES MAX"
			barVis.PriceLabel.Text = "MAX"
			barVis.Pad.Color = Color3.fromRGB(72, 78, 86)
		end
	end

	local turVis = padVisuals.TURRETS
	if turVis ~= nil then
		local nextIdx = turretCount + 1
		local cost = cfg.TurretCosts[nextIdx]
		if cost ~= nil then
			turVis.TitleLabel.Text = string.format("TOURELLE %d/%d", nextIdx, #cfg.TurretCosts)
			turVis.PriceLabel.Text = string.format("%d $", cost)
			turVis.Pad.Color = Color3.fromRGB(82, 164, 238)
		else
			turVis.TitleLabel.Text = "TOURELLES MAX"
			turVis.PriceLabel.Text = "MAX"
			turVis.Pad.Color = Color3.fromRGB(72, 78, 86)
		end
	end

	local fryVis = padVisuals.FRYERS
	if fryVis ~= nil then
		local nextLvl = fryerLevel + 1
		local cost = cfg.FryerCosts[nextLvl]
		if cost ~= nil then
			local inc = cfg.FryerIncomePerSec[nextLvl] or 0
			fryVis.TitleLabel.Text = string.format("FRITEUSE +%d$/s", inc)
			fryVis.PriceLabel.Text = string.format("%d $", cost)
			fryVis.Pad.Color = Color3.fromRGB(250, 204, 72)
		else
			fryVis.TitleLabel.Text = string.format("FRITEUSES +%d$/s", getIncomePerSec())
			fryVis.PriceLabel.Text = "MAX"
			fryVis.Pad.Color = Color3.fromRGB(72, 78, 86)
		end
	end

	local repVis = padVisuals.REPAIR
	if repVis ~= nil then
		repVis.TitleLabel.Text = string.format("RÉPARER +%d PV", cfg.RepairAmount)
		repVis.PriceLabel.Text = string.format("%d $", cfg.RepairCost)
		repVis.Pad.Color = Color3.fromRGB(124, 214, 146)
	end

	local upgVis = padVisuals.WEAPON_UPGRADE
	if upgVis ~= nil then
		upgVis.TitleLabel.Text = "BOOST ARME"
		upgVis.PriceLabel.Text = string.format("%d $", cfg.WeaponUpgradeCosts[1])
		upgVis.Pad.Color = Color3.fromRGB(232, 82, 72)
	end
end

local function rebuildBarricadesVisual(): ()
	if barricadesFolder == nil then
		return
	end
	barricadesFolder:ClearAllChildren()
	if barricadeLevel <= 0 then
		return
	end

	local center = GameConfig.TastyCrousty.CenterPosition
	local wallMat = if barricadeLevel == 1
		then Enum.Material.WoodPlanks
		elseif barricadeLevel == 2 then Enum.Material.Concrete
		else Enum.Material.Metal
	local wallCol = if barricadeLevel == 1
		then Color3.fromRGB(142, 102, 62)
		elseif barricadeLevel == 2 then Color3.fromRGB(112, 116, 120)
		else Color3.fromRGB(54, 58, 64)
	local wallH = if barricadeLevel == 1 then 2.6 elseif barricadeLevel == 2 then 3.2 else 3.8

	-- 4 segments de barricades laissant les coins ouverts pour la circulation des joueurs
	local sides = {
		{ Pos = Vector3.new(0, wallH * 0.5, -7.2), Size = Vector3.new(8.2, wallH, 1.2) },
		{ Pos = Vector3.new(0, wallH * 0.5, 7.2), Size = Vector3.new(8.2, wallH, 1.2) },
		{ Pos = Vector3.new(-7.2, wallH * 0.5, 0), Size = Vector3.new(1.2, wallH, 8.2) },
		{ Pos = Vector3.new(7.2, wallH * 0.5, 0), Size = Vector3.new(1.2, wallH, 8.2) },
	}
	for idx, spec in sides do
		makePart(barricadesFolder, "Barricade_" .. tostring(idx), spec.Size, CFrame.new(center + spec.Pos), wallCol, wallMat, true)
		if barricadeLevel >= 3 then
			-- Fil barbelé électrifié au-dessus de chaque barricade
			local wireSize = Vector3.new(spec.Size.X + 0.1, 0.35, spec.Size.Z + 0.1)
			local wire = makePart(
				barricadesFolder,
				"BarbedWire_" .. tostring(idx),
				wireSize,
				CFrame.new(center + Vector3.new(spec.Pos.X, wallH + 0.25, spec.Pos.Z)),
				Color3.fromRGB(234, 136, 46),
				Enum.Material.Neon,
				false
			)
			wire.Transparency = 0.2
		end
	end
end

local function rebuildFryersVisual(): ()
	if fryersFolder == nil then
		return
	end
	fryersFolder:ClearAllChildren()
	if fryerLevel <= 0 then
		return
	end

	local center = GameConfig.TastyCrousty.CenterPosition
	for i = 1, fryerLevel do
		local xOff = -2.6 + (i - 1) * 2.6
		local basePos = center + Vector3.new(xOff, 3.3, -4.4)
		makePart(fryersFolder, "FryerBody_" .. tostring(i), Vector3.new(1.8, 1.4, 1.4), CFrame.new(basePos), Color3.fromRGB(168, 174, 180), Enum.Material.Metal, false)
		makePart(
			fryersFolder,
			"FryerOil_" .. tostring(i),
			Vector3.new(1.4, 0.18, 1.0),
			CFrame.new(basePos + Vector3.new(0, 0.72, 0)),
			Color3.fromRGB(246, 188, 52),
			Enum.Material.Neon,
			false
		)
	end
end

local function rebuildTurretsVisual(): ()
	if turretsFolder == nil then
		return
	end
	turretsFolder:ClearAllChildren()
	table.clear(activeTurrets)
	if turretCount <= 0 then
		return
	end

	local center = GameConfig.TastyCrousty.CenterPosition
	local corners = {
		Vector3.new(-4.5, 8.1, -4.5),
		Vector3.new(4.5, 8.1, -4.5),
		Vector3.new(-4.5, 8.1, 4.5),
		Vector3.new(4.5, 8.1, 4.5),
	}

	for i = 1, math.min(turretCount, #corners) do
		local pos = center + corners[i]
		makePart(turretsFolder, "TurretStand_" .. tostring(i), Vector3.new(1.6, 1.2, 1.6), CFrame.new(pos), Color3.fromRGB(48, 52, 58), Enum.Material.Metal, false)
		local head = makePart(
			turretsFolder,
			"TurretHead_" .. tostring(i),
			Vector3.new(1.2, 0.9, 1.5),
			CFrame.new(pos + Vector3.new(0, 1.0, 0)),
			Color3.fromRGB(78, 128, 182),
			Enum.Material.Metal,
			false
		)
		local barrel = makePart(
			turretsFolder,
			"TurretBarrel_" .. tostring(i),
			Vector3.new(0.28, 0.28, 1.9),
			head.CFrame * CFrame.new(0, 0, -1.4),
			Color3.fromRGB(28, 30, 34),
			Enum.Material.Metal,
			false
		)
		table.insert(activeTurrets, {
			Head = head,
			Barrel = barrel,
			MuzzlePos = (head.CFrame * CFrame.new(0, 0, -2.3)).Position,
			LastFireClock = 0,
		})
	end
end

local function createTycoonPad(padId: string, position: Vector3, defaultColor: Color3, onStep: (Player) -> ()): ()
	-- Dalle tactique acier fumé + anneau néon fin sur le pourtour (même charte FLOKO WAR)
	local pad = makePart(baseFolder, "Pad_" .. padId, Vector3.new(4.4, 0.22, 4.4), CFrame.new(position), defaultColor, Enum.Material.Neon, false)
	pad.Transparency = 0.12

	makePart(
		baseFolder,
		"PadCenter_" .. padId,
		Vector3.new(3.85, 0.26, 3.85),
		CFrame.new(position + Vector3.new(0, 0.02, 0)),
		Color3.fromRGB(20, 23, 28),
		Enum.Material.Metal,
		false
	)

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(176, 54)
	bb.StudsOffset = Vector3.new(0, 3.0, 0)
	bb.MaxDistance = 68
	bb.AlwaysOnTop = false
	bb.Parent = pad

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(20, 23, 28)
	bg.BackgroundTransparency = 0.14
	bg.BorderSizePixel = 0
	bg.Parent = bb

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(195, 202, 212)),
	})
	grad.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Thickness = 1
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Transparency = 0.84
	stroke.Parent = bg

	local topLine = Instance.new("Frame")
	topLine.Size = UDim2.new(1, 0, 0, 3)
	topLine.BackgroundColor3 = defaultColor
	topLine.BorderSizePixel = 0
	topLine.Parent = bg

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Position = UDim2.fromOffset(6, 6)
	titleLbl.Size = UDim2.new(1, -12, 0, 20)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.Oswald
	titleLbl.TextSize = 18
	titleLbl.TextColor3 = Color3.fromRGB(246, 246, 244)
	titleLbl.Text = padId
	titleLbl.Parent = bg

	local priceLbl = Instance.new("TextLabel")
	priceLbl.Position = UDim2.fromOffset(6, 28)
	priceLbl.Size = UDim2.new(1, -12, 0, 20)
	priceLbl.BackgroundTransparency = 1
	priceLbl.Font = Enum.Font.BuilderSansBold
	priceLbl.TextSize = 14
	priceLbl.TextColor3 = Color3.fromRGB(250, 204, 72)
	priceLbl.Text = "0 $"
	priceLbl.Parent = bg

	padVisuals[padId] = {
		Pad = pad,
		TitleLabel = titleLbl,
		PriceLabel = priceLbl,
	}

	local conn = pad.Touched:Connect(function(hit: BasePart)
		if not isActive or MatchRegistry.Mode ~= "ZOMBIES" or MatchRegistry.Phase ~= "InProgress" then
			return
		end
		local character = hit.Parent
		if character == nil or not character:IsA("Model") then
			return
		end
		local player = Players:GetPlayerFromCharacter(character)
		if player == nil then
			return
		end
		local hum = character:FindFirstChildOfClass("Humanoid")
		if hum == nil or hum.Health <= 0 then
			return
		end

		local now = os.clock()
		if (now - (playerPadCooldowns[player] or 0)) < 0.9 then
			return
		end
		playerPadCooldowns[player] = now
		onStep(player)
	end)
	table.insert(padConnections, conn)
end

local function buildTastyCroustyBuilding(): ()
	local center = GameConfig.TastyCrousty.CenterPosition

	-- Socle trottoir
	makePart(baseFolder, "TC_Floor", Vector3.new(12.4, 0.5, 12.4), CFrame.new(center + Vector3.new(0, 0.25, 0)), Color3.fromRGB(42, 44, 46), Enum.Material.Concrete, true)

	-- Corps du kiosque Tasty Crousty
	local body = makePart(baseFolder, "TC_Body", Vector3.new(10.4, 6.8, 10.4), CFrame.new(center + Vector3.new(0, 3.9, 0)), Color3.fromRGB(28, 30, 34), Enum.Material.SmoothPlastic, true)

	-- Bandeau façade crème & vitrine chaude dorée sur les 4 faces
	makePart(baseFolder, "TC_CounterTrim", Vector3.new(10.8, 1.3, 10.8), CFrame.new(center + Vector3.new(0, 2.2, 0)), Color3.fromRGB(234, 136, 46), Enum.Material.SmoothPlastic, false)
	makePart(baseFolder, "TC_WarmWindow_NS", Vector3.new(7.4, 2.1, 10.55), CFrame.new(center + Vector3.new(0, 4.4, 0)), Color3.fromRGB(248, 198, 92), Enum.Material.Neon, false).Transparency = 0.35
	makePart(baseFolder, "TC_WarmWindow_EW", Vector3.new(10.55, 2.1, 7.4), CFrame.new(center + Vector3.new(0, 4.4, 0)), Color3.fromRGB(248, 198, 92), Enum.Material.Neon, false).Transparency = 0.35

	-- Toit plat accueillant les tourelles
	makePart(baseFolder, "TC_Roof", Vector3.new(11.4, 0.7, 11.4), CFrame.new(center + Vector3.new(0, 7.55, 0)), Color3.fromRGB(36, 38, 42), Enum.Material.Metal, true)

	-- Auvent rayé orange braise / blanc cassé
	for i = -2, 2 do
		local stripeColor = if (i % 2 == 0) then Color3.fromRGB(234, 116, 36) else Color3.fromRGB(240, 236, 226)
		makePart(baseFolder, "AwningN_" .. tostring(i), Vector3.new(2.0, 0.25, 1.6), CFrame.new(center + Vector3.new(i * 2.0, 6.1, -5.8)) * CFrame.Angles(math.rad(-18), 0, 0), stripeColor, Enum.Material.Fabric, false)
		makePart(baseFolder, "AwningS_" .. tostring(i), Vector3.new(2.0, 0.25, 1.6), CFrame.new(center + Vector3.new(i * 2.0, 6.1, 5.8)) * CFrame.Angles(math.rad(18), 0, 0), stripeColor, Enum.Material.Fabric, false)
	end

	-- Grande enseigne lumineuse TASTY CROUSTY sur le toit (recto + verso)
	local signPart = makePart(baseFolder, "TC_SignBoard", Vector3.new(9.2, 2.2, 0.6), CFrame.new(center + Vector3.new(0, 9.2, 0)), Color3.fromRGB(20, 20, 22), Enum.Material.Metal, false)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 36
		sg.LightInfluence = 0
		sg.Parent = signPart

		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = Color3.fromRGB(18, 18, 20)
		frame.BorderSizePixel = 0
		frame.Parent = sg

		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(1, 0, 0, 6)
		bar.BackgroundColor3 = Color3.fromRGB(234, 136, 46)
		bar.BorderSizePixel = 0
		bar.Parent = frame

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.Oswald
		lbl.TextScaled = true
		lbl.TextColor3 = Color3.fromRGB(246, 194, 64)
		lbl.Text = "TASTY CROUSTY"
		lbl.Parent = frame
	end

	-- Barre de vie 3D au-dessus de l'enseigne
	local hpBb = Instance.new("BillboardGui")
	hpBb.Size = UDim2.fromOffset(260, 40)
	hpBb.StudsOffset = Vector3.new(0, 7.6, 0)
	hpBb.MaxDistance = 160
	hpBb.AlwaysOnTop = true
	hpBb.Parent = body

	local hpBg = Instance.new("Frame")
	hpBg.Size = UDim2.fromScale(1, 1)
	hpBg.BackgroundColor3 = Color3.fromRGB(14, 15, 16)
	hpBg.BackgroundTransparency = 0.2
	hpBg.BorderSizePixel = 0
	hpBg.Parent = hpBb

	local hpTxt = Instance.new("TextLabel")
	hpTxt.Position = UDim2.fromOffset(6, 2)
	hpTxt.Size = UDim2.new(1, -12, 0, 18)
	hpTxt.BackgroundTransparency = 1
	hpTxt.Font = Enum.Font.Oswald
	hpTxt.TextSize = 15
	hpTxt.TextColor3 = Color3.fromRGB(242, 240, 234)
	hpTxt.Text = "TASTY CROUSTY  1500 / 1500 PV"
	hpTxt.Parent = hpBg
	hpBillboardText = hpTxt

	local hpTrack = Instance.new("Frame")
	hpTrack.Position = UDim2.fromOffset(8, 24)
	hpTrack.Size = UDim2.new(1, -16, 0, 9)
	hpTrack.BackgroundColor3 = Color3.fromRGB(36, 38, 42)
	hpTrack.BorderSizePixel = 0
	hpTrack.Parent = hpBg

	local hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = Color3.fromRGB(142, 206, 118)
	hpFill.BorderSizePixel = 0
	hpFill.Parent = hpTrack
	hpBillboardFill = hpFill

	barricadesFolder = Instance.new("Folder")
	barricadesFolder.Name = "Barricades"
	barricadesFolder.Parent = baseFolder

	fryersFolder = Instance.new("Folder")
	fryersFolder.Name = "Fryers"
	fryersFolder.Parent = baseFolder

	turretsFolder = Instance.new("Folder")
	turretsFolder.Name = "Turrets"
	turretsFolder.Parent = baseFolder
end

local function handlePadBarricades(player: Player): ()
	local cfg = GameConfig.TastyCrousty
	local nextLvl = barricadeLevel + 1
	local cost = cfg.BarricadeCosts[nextLvl]
	if cost == nil then
		return
	end
	if not MatchRegistry.SpendZombiePoints(player, cost, "BARRICADES NIV." .. tostring(nextLvl)) then
		return
	end

	barricadeLevel = nextLvl
	local bonusHp = cfg.BarricadeBonusMaxHp[nextLvl] or 0
	maxHealth += bonusHp
	currentHealth = math.min(maxHealth, currentHealth + bonusHp)
	rebuildBarricadesVisual()
	refreshPadLabels()
	broadcastState(string.format("%s A CONSTRUIT : BARRICADES NIV.%d", string.upper(player.DisplayName), nextLvl))
end

local function handlePadTurrets(player: Player): ()
	local cfg = GameConfig.TastyCrousty
	local nextIdx = turretCount + 1
	local cost = cfg.TurretCosts[nextIdx]
	if cost == nil then
		return
	end
	if not MatchRegistry.SpendZombiePoints(player, cost, "TOURELLE AUTO #" .. tostring(nextIdx)) then
		return
	end

	turretCount = nextIdx
	rebuildTurretsVisual()
	refreshPadLabels()
	broadcastState(string.format("%s A DÉPLOYÉ LA TOURELLE #%d", string.upper(player.DisplayName), nextIdx))
end

local function handlePadFryers(player: Player): ()
	local cfg = GameConfig.TastyCrousty
	local nextLvl = fryerLevel + 1
	local cost = cfg.FryerCosts[nextLvl]
	if cost == nil then
		return
	end
	if not MatchRegistry.SpendZombiePoints(player, cost, "FRITEUSES NIV." .. tostring(nextLvl)) then
		return
	end

	fryerLevel = nextLvl
	rebuildFryersVisual()
	refreshPadLabels()
	broadcastState(string.format("%s A AMÉLIORÉ LES FRITEUSES (+%d $/s)", string.upper(player.DisplayName), getIncomePerSec()))
end

local function handlePadRepair(player: Player): ()
	local cfg = GameConfig.TastyCrousty
	if currentHealth >= maxHealth then
		syncSinglePlayer(player, "TASTY CROUSTY DÉJÀ À 100% PV")
		return
	end
	if not MatchRegistry.SpendZombiePoints(player, cfg.RepairCost, "RÉPARATION TASTY") then
		return
	end

	currentHealth = math.min(maxHealth, currentHealth + cfg.RepairAmount)
	broadcastState(string.format("%s A RÉPARÉ LE TASTY CROUSTY (+%d PV)", string.upper(player.DisplayName), cfg.RepairAmount))
end

local function handlePadWeaponUpgrade(player: Player): ()
	local cfg = GameConfig.TastyCrousty
	local curTier = playerWeaponTiers[player] or 0
	local nextTier = curTier + 1
	local cost = cfg.WeaponUpgradeCosts[nextTier]
	if cost == nil then
		syncSinglePlayer(player, "BOOST D'ARME DÉJÀ AU MAXIMUM")
		return
	end
	if not MatchRegistry.SpendZombiePoints(player, cost, "BOOST ARME NIV." .. tostring(nextTier)) then
		return
	end

	playerWeaponTiers[player] = nextTier
	player:SetAttribute("CroustyWeaponTier", nextTier)
	local mult = cfg.WeaponDamageMultipliers[nextTier] or 1
	syncSinglePlayer(player, string.format("BOOST D'ARME NIV.%d ACTIF (DÉGÂTS x%.2f)", nextTier, mult))
end

local function stepTurretsAndFarm(now: number, dt: number): ()
	if not isActive or MatchRegistry.Mode ~= "ZOMBIES" or MatchRegistry.Phase ~= "InProgress" then
		return
	end

	local cfg = GameConfig.TastyCrousty
	local center = cfg.CenterPosition
	local zombieModels = if getZombieModelsFn ~= nil then getZombieModelsFn() else {}

	-- 1. Barbelés Niv.3 : blesse et ralentit les Flokos qui collent au Tasty Crousty
	if barricadeLevel >= 3 then
		for _, zModel in zombieModels do
			local zRoot = zModel:FindFirstChild("HumanoidRootPart")
			local zHum = zModel:FindFirstChildOfClass("Humanoid")
			if zRoot ~= nil and zRoot:IsA("BasePart") and zHum ~= nil and zHum.Health > 0 then
				local dist = (Vector3.new(zRoot.Position.X, 0, zRoot.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
				if dist <= 12.2 then
					zHum.WalkSpeed = math.min(zHum.WalkSpeed, 7.5)
					MatchRegistry.ApplyDamage(nil, zModel, cfg.BarbedWireDps * dt, "BARBELES", false)
				end
			end
		end
	end

	-- 2. Tourelles automatiques sur le toit du Tasty Crousty
	if #activeTurrets > 0 and #zombieModels > 0 then
		for _, turret in activeTurrets do
			if (now - turret.LastFireClock) >= cfg.TurretFireInterval then
				local bestTarget: Model? = nil
				local bestPos: Vector3? = nil
				local bestDist = cfg.TurretRange

				for _, zModel in zombieModels do
					local zHum = zModel:FindFirstChildOfClass("Humanoid")
					local zRoot = zModel:FindFirstChild("Head") or zModel:FindFirstChild("HumanoidRootPart")
					if zHum ~= nil and zHum.Health > 0 and zRoot ~= nil and zRoot:IsA("BasePart") then
						local d = (zRoot.Position - turret.Head.Position).Magnitude
						if d < bestDist then
							bestDist = d
							bestTarget = zModel
							bestPos = zRoot.Position
						end
					end
				end

				if bestTarget ~= nil and bestPos ~= nil then
					turret.LastFireClock = now
					local aimCF = CFrame.lookAt(turret.Head.Position, bestPos)
					turret.Head.CFrame = aimCF
					turret.Barrel.CFrame = aimCF * CFrame.new(0, 0, -1.25)
					local muzzlePos = (aimCF * CFrame.new(0, 0, -2.2)).Position

					bulletFXRemote:FireAllClients(muzzlePos, bestPos, nil, true, "TURRET")
					local _, eliminated = MatchRegistry.ApplyDamage(nil, bestTarget, cfg.TurretDamage, "TOURELLE", false)
					if eliminated then
						for _, plr in Players:GetPlayers() do
							MatchRegistry.AddZombiePoints(plr, 25, "ASSIST TOURELLE")
						end
					end
				end
			end
		end
	end
end

function TastyCroustyManager.Init(getZombies: () -> { Model }, onDestroyed: () -> ()): ()
	getZombieModelsFn = getZombies
	onDestroyedCallback = onDestroyed

	if not loopStarted then
		loopStarted = true
		task.spawn(function()
			local lastClock = os.clock()
			local incomeAccum = 0
			while true do
				local now = os.clock()
				local dt = math.clamp(now - lastClock, 0.05, 0.5)
				lastClock = now

				if isActive and MatchRegistry.Mode == "ZOMBIES" and MatchRegistry.Phase == "InProgress" then
					stepTurretsAndFarm(now, dt)

					local inc = getIncomePerSec()
					if inc > 0 then
						incomeAccum += dt
						if incomeAccum >= 1.0 then
							local ticks = math.floor(incomeAccum)
							incomeAccum -= ticks
							local payout = inc * ticks
							for _, player in Players:GetPlayers() do
								MatchRegistry.AddZombiePoints(player, payout, "FRITEUSES CROUSTY")
							end
						end
					end
				else
					incomeAccum = 0
				end

				task.wait(0.2)
			end
		end)
	end
end

function TastyCroustyManager.Clear(): ()
	isActive = false
	for _, conn in padConnections do
		conn:Disconnect()
	end
	table.clear(padConnections)
	table.clear(padVisuals)
	table.clear(activeTurrets)
	table.clear(playerWeaponTiers)
	table.clear(playerPadCooldowns)

	for _, player in Players:GetPlayers() do
		player:SetAttribute("CroustyWeaponTier", 0)
	end

	barricadesFolder = nil
	fryersFolder = nil
	turretsFolder = nil
	hpBillboardFill = nil
	hpBillboardText = nil
	baseFolder:ClearAllChildren()

	broadcastState(nil)
end

function TastyCroustyManager.SpawnBase(): ()
	TastyCroustyManager.Clear()

	local cfg = GameConfig.TastyCrousty
	isActive = true
	maxHealth = cfg.MaxHealth
	currentHealth = cfg.MaxHealth
	barricadeLevel = 0
	turretCount = 0
	fryerLevel = 0

	buildTastyCroustyBuilding()

	local c = cfg.CenterPosition
	createTycoonPad("BARRICADES", c + Vector3.new(0, 0.2, -15.5), Color3.fromRGB(234, 136, 46), handlePadBarricades)
	createTycoonPad("TURRETS", c + Vector3.new(15.5, 0.2, 0), Color3.fromRGB(82, 162, 224), handlePadTurrets)
	createTycoonPad("FRYERS", c + Vector3.new(-15.5, 0.2, 0), Color3.fromRGB(244, 194, 64), handlePadFryers)
	createTycoonPad("REPAIR", c + Vector3.new(0, 0.2, 15.5), Color3.fromRGB(116, 198, 124), handlePadRepair)
	createTycoonPad("WEAPON_UPGRADE", c + Vector3.new(12.2, 0.2, 12.2), Color3.fromRGB(218, 86, 62), handlePadWeaponUpgrade)

	refreshPadLabels()
	broadcastState("PROTÉGEZ LE TASTY CROUSTY CONTRE LES FLOKOS !")
end

function TastyCroustyManager.IsActive(): boolean
	return isActive and currentHealth > 0
end

function TastyCroustyManager.GetCenterPosition(): Vector3
	return GameConfig.TastyCrousty.CenterPosition
end

function TastyCroustyManager.GetFryerLevel(): number
	return fryerLevel
end

function TastyCroustyManager.GetPlayerDamageMultiplier(player: Player): number
	if not isActive or MatchRegistry.Mode ~= "ZOMBIES" then
		return 1.0
	end
	local tier = playerWeaponTiers[player] or 0
	if tier <= 0 then
		return 1.0
	end
	return GameConfig.TastyCrousty.WeaponDamageMultipliers[tier] or 1.0
end

function TastyCroustyManager.ApplyFlokoDamage(amount: number): ()
	if not isActive or currentHealth <= 0 then
		return
	end
	currentHealth = math.max(0, currentHealth - math.max(1, math.round(amount)))
	broadcastState(nil)

	if currentHealth <= 0 then
		isActive = false
		if onDestroyedCallback ~= nil then
			task.spawn(onDestroyedCallback)
		end
	end
end

function TastyCroustyManager.SyncToPlayer(player: Player): ()
	syncSinglePlayer(player, nil)
end

return TastyCroustyManager
