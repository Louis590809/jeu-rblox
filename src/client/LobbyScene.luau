--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)

WeaponModelBuilder.PreloadAll()

local LobbyScene = {}

-- Diorama 3D isolé en hauteur (client-only, zéro interférence avec l'arène de combat)
local STAGE_ORIGIN = Vector3.new(0, 260, 0)

local stageFolder: Folder? = nil
local weaponRig: WeaponModelBuilder.BuiltWeaponModel? = nil
local weaponAnchorCF: CFrame = CFrame.new(STAGE_ORIGIN)
local dofEffect: DepthOfFieldEffect? = nil
local bloomEffect: BloomEffect? = nil
local colorEffect: ColorCorrectionEffect? = nil

local isActive = false
local animClock = 0
local currentWeaponId: WeaponConfig.WeaponId? = nil
local currentSkinId: string? = nil
local currentAttachSig: string = ""
local weaponRenderToken = 0

local function makeAttachSignature(attachments: WeaponConfig.WeaponAttachments?): string
	if attachments == nil then
		return ""
	end
	return table.concat({
		attachments.Optic or "",
		attachments.Muzzle or "",
		attachments.Underbarrel or "",
		attachments.Magazine or "",
	}, "|")
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildOperatorModel(parent: Instance, standCF: CFrame): CFrame
	-- Opérateur FLOKO WAR en survêtement Nike Tech gris + gilet tactique + casquette noire (comme la couverture)
	local nikeGrey = Color3.fromRGB(164, 170, 178)
	local nikeDark = Color3.fromRGB(24, 26, 30)
	local vestOlive = Color3.fromRGB(58, 62, 52)
	local skinTone = Color3.fromRGB(224, 186, 152)

	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = skinTone
	desc.TorsoColor = nikeGrey
	desc.LeftArmColor = nikeGrey
	desc.RightArmColor = nikeGrey
	desc.LeftLegColor = nikeGrey
	desc.RightLegColor = nikeGrey

	local ok, created = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)

	local torsoCF = standCF * CFrame.new(0, 3.6, 0)

	if ok and created ~= nil and (created :: Instance):IsA("Model") then
		local model = created :: Model
		model.Name = "FlokoLobbyOperator"
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum ~= nil then
			hum:Destroy()
		end
		local healthScript = model:FindFirstChild("Health")
		if healthScript ~= nil then
			healthScript:Destroy()
		end

		model:PivotTo(standCF * CFrame.new(0, 3.0, 0))
		for _, descPart in model:GetDescendants() do
			if descPart:IsA("BasePart") then
				descPart.Anchored = true
				descPart.CanCollide = false
				descPart.CanQuery = false
				if descPart.Name ~= "Head" then
					descPart.Material = Enum.Material.Fabric
				end
			end
		end

		local upperTorso = model:FindFirstChild("UpperTorso")
		if upperTorso ~= nil and upperTorso:IsA("BasePart") then
			torsoCF = upperTorso.CFrame

			-- Gilet porte-plaques tactique + chargeurs devant
			makePart(model, "PlateCarrier", Vector3.new(2.05, 1.45, 1.28), torsoCF * CFrame.new(0, -0.05, 0), vestOlive, Enum.Material.Fabric)
			for i = -1, 1 do
				makePart(model, "MagPouch_" .. tostring(i), Vector3.new(0.42, 0.56, 0.24), torsoCF * CFrame.new(i * 0.52, -0.25, -0.72), Color3.fromRGB(48, 52, 44), Enum.Material.Fabric)
			end
			-- Bandes thermocollées noires signature Nike Tech sur le torse
			makePart(model, "TechChevron", Vector3.new(2.02, 0.14, 1.15), torsoCF * CFrame.new(0, 0.42, -0.04), nikeDark, Enum.Material.SmoothPlastic)
		end

		local head = model:FindFirstChild("Head")
		if head ~= nil and head:IsA("BasePart") then
			local hcf = head.CFrame
			-- Capuche Nike Tech grise autour de la tête
			makePart(model, "HoodBack", Vector3.new(1.52, 1.42, 0.85), hcf * CFrame.new(0, 0.08, 0.32), nikeGrey, Enum.Material.Fabric)
			makePart(model, "HoodTop", Vector3.new(1.52, 0.28, 1.32), hcf * CFrame.new(0, 0.72, 0.04), nikeGrey, Enum.Material.Fabric)
			makePart(model, "HoodSideL", Vector3.new(0.22, 1.35, 1.25), hcf * CFrame.new(-0.72, 0.04, 0.06), nikeGrey, Enum.Material.Fabric)
			makePart(model, "HoodSideR", Vector3.new(0.22, 1.35, 1.25), hcf * CFrame.new(0.72, 0.04, 0.06), nikeGrey, Enum.Material.Fabric)
			-- Casquette noire tactique sous la capuche
			makePart(model, "CapCrown", Vector3.new(1.26, 0.34, 1.26), hcf * CFrame.new(0, 0.48, -0.02), nikeDark, Enum.Material.Fabric)
			makePart(model, "CapBrim", Vector3.new(1.18, 0.08, 0.65), hcf * CFrame.new(0, 0.32, -0.82) * CFrame.Angles(math.rad(-8), 0, 0), nikeDark, Enum.Material.Fabric)
		end

		-- Incliner légèrement les bras vers l'arme portée en travers du torse
		local rUpper = model:FindFirstChild("RightUpperArm")
		local rLower = model:FindFirstChild("RightLowerArm")
		local rHand = model:FindFirstChild("RightHand")
		if rUpper ~= nil and rUpper:IsA("BasePart") then
			rUpper.CFrame = torsoCF * CFrame.new(1.15, 0.15, -0.25) * CFrame.Angles(math.rad(38), 0, math.rad(-14))
		end
		if rLower ~= nil and rLower:IsA("BasePart") then
			rLower.CFrame = torsoCF * CFrame.new(0.88, -0.32, -0.88) * CFrame.Angles(math.rad(78), math.rad(-26), 0)
		end
		if rHand ~= nil and rHand:IsA("BasePart") then
			rHand.Color = nikeDark
			rHand.CFrame = torsoCF * CFrame.new(0.55, -0.35, -1.22)
		end

		local lUpper = model:FindFirstChild("LeftUpperArm")
		local lLower = model:FindFirstChild("LeftLowerArm")
		local lHand = model:FindFirstChild("LeftHand")
		if lUpper ~= nil and lUpper:IsA("BasePart") then
			lUpper.CFrame = torsoCF * CFrame.new(-1.15, 0.12, -0.28) * CFrame.Angles(math.rad(42), 0, math.rad(16))
		end
		if lLower ~= nil and lLower:IsA("BasePart") then
			lLower.CFrame = torsoCF * CFrame.new(-0.72, -0.28, -0.95) * CFrame.Angles(math.rad(76), math.rad(32), 0)
		end
		if lHand ~= nil and lHand:IsA("BasePart") then
			lHand.Color = nikeDark
			lHand.CFrame = torsoCF * CFrame.new(-0.35, -0.30, -1.24)
		end

		model.Parent = parent
	end

	-- Position de l'arme portée en diagonale devant le gilet tactique (face caméra)
	return torsoCF * CFrame.new(0.08, -0.18, -1.16) * CFrame.Angles(math.rad(4), math.rad(-72), math.rad(8))
end

local function buildStage(): ()
	if stageFolder ~= nil then
		stageFolder:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "FlokoLobbyStage"
	folder.Parent = Workspace
	stageFolder = folder

	-- Sol béton mat équilibré + podium tactique (contraste naturel sous le soleil Roblox, zéro surexposition)
	makePart(folder, "StageFloor", Vector3.new(44, 1, 44), CFrame.new(STAGE_ORIGIN + Vector3.new(0, -0.5, 0)), Color3.fromRGB(92, 98, 110), Enum.Material.Concrete)
	makePart(folder, "StagePad", Vector3.new(7.5, 0.25, 7.5), CFrame.new(STAGE_ORIGIN + Vector3.new(0.8, 0.12, 0)), Color3.fromRGB(68, 76, 90), Enum.Material.SmoothPlastic)
	makePart(folder, "PadAccent", Vector3.new(7.7, 0.1, 0.24), CFrame.new(STAGE_ORIGIN + Vector3.new(0.8, 0.26, -3.75)), Color3.fromRGB(240, 178, 32), Enum.Material.SmoothPlastic)

	-- Décor tactique équilibré (béton moyen, caisses, sacs de sable)
	makePart(folder, "BackWall_L", Vector3.new(15, 11, 2.2), CFrame.new(STAGE_ORIGIN + Vector3.new(-8.5, 5.5, 9.5)) * CFrame.Angles(0, math.rad(14), 0), Color3.fromRGB(108, 116, 128), Enum.Material.Concrete)
	makePart(folder, "BackWall_R", Vector3.new(15, 9.5, 2.2), CFrame.new(STAGE_ORIGIN + Vector3.new(9.5, 4.75, 10.5)) * CFrame.Angles(0, math.rad(-16), 0), Color3.fromRGB(98, 106, 118), Enum.Material.Concrete)
	makePart(folder, "BackStripe", Vector3.new(15.1, 0.55, 2.3), CFrame.new(STAGE_ORIGIN + Vector3.new(-8.5, 2.4, 9.5)) * CFrame.Angles(0, math.rad(14), 0), Color3.fromRGB(232, 168, 32), Enum.Material.SmoothPlastic)
	makePart(folder, "Crate_1", Vector3.new(3.2, 2.2, 2.4), CFrame.new(STAGE_ORIGIN + Vector3.new(-4.8, 1.1, 4.5)) * CFrame.Angles(0, math.rad(22), 0), Color3.fromRGB(78, 102, 82), Enum.Material.SmoothPlastic)
	makePart(folder, "Crate_2", Vector3.new(2.4, 1.6, 2.4), CFrame.new(STAGE_ORIGIN + Vector3.new(5.8, 0.8, 4.2)) * CFrame.Angles(0, math.rad(-18), 0), Color3.fromRGB(134, 106, 74), Enum.Material.WoodPlanks)

	-- Sacs de sable à droite
	for i = 0, 2 do
		makePart(folder, "Sandbag_" .. tostring(i), Vector3.new(2.2, 0.75, 1.1), CFrame.new(STAGE_ORIGIN + Vector3.new(4.2 + i * 0.3, 0.4 + i * 0.65, 2.6)) * CFrame.Angles(0, math.rad(-24), 0), Color3.fromRGB(154, 138, 108), Enum.Material.Fabric)
	end

	-- Un seul léger remplissage frontal doux (la lumière du jour Roblox éclaire naturellement le reste sans brûler l'image)
	local fillAnchor = makePart(folder, "SoftFillLight", Vector3.new(0.5, 0.5, 0.5), CFrame.new(STAGE_ORIGIN + Vector3.new(1.5, 5.2, -5.2)), Color3.fromRGB(255, 246, 234), Enum.Material.SmoothPlastic, 1)
	local fillLight = Instance.new("PointLight")
	fillLight.Color = Color3.fromRGB(255, 246, 234)
	fillLight.Brightness = 0.45
	fillLight.Range = 16
	fillLight.Parent = fillAnchor

	-- Particules de braises discrètes en arrière-plan
	local emberEmitterPart = makePart(folder, "EmberSource", Vector3.new(16, 0.4, 8), CFrame.new(STAGE_ORIGIN + Vector3.new(1, 0.4, 4.5)), Color3.fromRGB(255, 120, 30), Enum.Material.SmoothPlastic, 1)
	local embers = Instance.new("ParticleEmitter")
	embers.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 200, 95)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(240, 120, 32)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 40, 15)),
	})
	embers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.06),
		NumberSequenceKeypoint.new(0.6, 0.09),
		NumberSequenceKeypoint.new(1, 0),
	})
	embers.LightEmission = 0.6
	embers.Lifetime = NumberRange.new(2.2, 4.4)
	embers.Rate = 14
	embers.Speed = NumberRange.new(1.6, 3.6)
	embers.SpreadAngle = Vector2.new(28, 28)
	embers.Acceleration = Vector3.new(-1.0, 1.2, 0)
	embers.Parent = emberEmitterPart

	-- Opérateur FLOKO Nike Tech légèrement tourné vers le menu en bas à droite
	local operatorCF = CFrame.new(STAGE_ORIGIN + Vector3.new(0.8, 0.25, 0)) * CFrame.Angles(0, math.rad(-14), 0)
	weaponAnchorCF = buildOperatorModel(folder, operatorCF)
end

local function enablePostFX(enabled: boolean): ()
	if enabled then
		if dofEffect == nil then
			local dof = Instance.new("DepthOfFieldEffect")
			dof.Name = "FlokoLobbyDOF"
			dof.FocusDistance = 10.5
			dof.InFocusRadius = 9.0
			dof.NearIntensity = 0
			dof.FarIntensity = 0.18
			dof.Parent = Lighting
			dofEffect = dof
		end
		-- Pas de BloomEffect dans le lobby pour éviter tout éblouissement blanc
		if colorEffect == nil then
			local cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "FlokoLobbyGrade"
			cc.Brightness = -0.02
			cc.Contrast = 0.04
			cc.Saturation = 0.06
			cc.TintColor = Color3.fromRGB(255, 255, 255)
			cc.Parent = Lighting
			colorEffect = cc
		end
	else
		if dofEffect ~= nil then
			dofEffect:Destroy()
			dofEffect = nil
		end
		if bloomEffect ~= nil then
			bloomEffect:Destroy()
			bloomEffect = nil
		end
		if colorEffect ~= nil then
			colorEffect:Destroy()
			colorEffect = nil
		end
	end
end

function LobbyScene.SetEquippedWeapon(
	weaponId: WeaponConfig.WeaponId,
	skinId: string?,
	attachments: WeaponConfig.WeaponAttachments?
): ()
	local resolvedSkin = skinId or "DEFAULT"
	local attachSig = makeAttachSignature(attachments)
	if
		currentWeaponId == weaponId
		and currentSkinId == resolvedSkin
		and currentAttachSig == attachSig
		and weaponRig ~= nil
		and weaponRig.IsMeshReady
	then
		return
	end
	weaponRenderToken += 1
	local capturedToken = weaponRenderToken
	currentWeaponId = weaponId
	currentSkinId = resolvedSkin
	currentAttachSig = attachSig

	if weaponRig ~= nil then
		weaponRig.Container:Destroy()
		weaponRig = nil
	end
	if stageFolder == nil then
		return
	end

	local stats = WeaponConfig.Weapons[weaponId]
	if stats == nil then
		return
	end

	local built = WeaponModelBuilder.Build(stats, false, resolvedSkin, attachments)
	WeaponModelBuilder.ApplyTransform(built, weaponAnchorCF, 0, 0)
	built.Container.Parent = stageFolder
	weaponRig = built

	if not built.IsMeshReady and not WeaponModelBuilder.IsModelFailed(weaponId) then
		WeaponModelBuilder.PreloadWeapon(weaponId, true)
		task.spawn(function()
			local deadline = os.clock() + 30.0
			while os.clock() < deadline and weaponRenderToken == capturedToken and isActive do
				if WeaponModelBuilder.IsModelReady(weaponId) then
					LobbyScene.SetEquippedWeapon(weaponId, resolvedSkin, attachments)
					return
				end
				if WeaponModelBuilder.IsModelFailed(weaponId) then
					return
				end
				task.wait(0.06)
			end
		end)
	end
end

function LobbyScene.SetActive(
	active: boolean,
	weaponId: WeaponConfig.WeaponId?,
	skinId: string?,
	attachments: WeaponConfig.WeaponAttachments?
): ()
	if active == isActive then
		if active and weaponId ~= nil then
			LobbyScene.SetEquippedWeapon(weaponId, skinId, attachments)
		end
		return
	end

	isActive = active
	if active then
		buildStage()
		enablePostFX(true)
		if weaponId ~= nil then
			LobbyScene.SetEquippedWeapon(weaponId, skinId, attachments)
		end
	else
		enablePostFX(false)
		if weaponRig ~= nil then
			weaponRig.Container:Destroy()
			weaponRig = nil
		end
		if stageFolder ~= nil then
			stageFolder:Destroy()
			stageFolder = nil
		end
		currentWeaponId = nil
		currentSkinId = nil
		currentAttachSig = ""
	end
end

function LobbyScene.StepCamera(dt: number, camera: Camera): ()
	if not isActive then
		return
	end
	animClock += dt
	local swayX = math.sin(animClock * 0.45) * 0.24
	local swayY = math.cos(animClock * 0.35) * 0.10
	-- Opérateur 3D bien dégagé sur la moitié gauche (menu FLOKO WAR en bas à droite)
	local camPos = STAGE_ORIGIN + Vector3.new(-0.85 + swayX, 3.75 + swayY, -9.4)
	local lookTarget = STAGE_ORIGIN + Vector3.new(-0.95, 3.25, 0.2)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 46
	camera.CFrame = CFrame.lookAt(camPos, lookTarget)
end

return LobbyScene
