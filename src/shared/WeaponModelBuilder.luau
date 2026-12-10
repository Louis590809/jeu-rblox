--!strict

local WeaponConfig = require(script.Parent.WeaponConfig)

type WeaponStats = WeaponConfig.WeaponStats

export type BuiltPartOffset = {
	Part: BasePart,
	LocalOffset: CFrame,
	Role: string,
}

export type BuiltWeaponModel = {
	Container: Model,
	Root: BasePart,
	Muzzle: BasePart,
	Parts: { BuiltPartOffset },
}

local WeaponModelBuilder = {}

local function createSubPart(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number?,
	reflectance: number?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = transparency or 0
	part.Reflectance = reflectance or 0
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildIronSights(
	addPart: (string, Vector3, Color3, Enum.Material, CFrame, string?, number?, number?) -> (),
	sightY: number,
	rearZ: number,
	frontZ: number,
	steelColor: Color3,
	isPistol: boolean
): ()
	-- Hausse arrière ouverte (U-notch) avec deux montants latéraux et points tritium
	local notchHalf = if isPistol then 0.022 else 0.026
	local postWidth = if isPistol then 0.015 else 0.018
	local postHeight = if isPistol then 0.036 else 0.048
	local baseHeight = 0.024

	addPart(
		"RearSight_Base",
		Vector3.new(notchHalf * 2 + postWidth * 2, baseHeight, 0.055),
		steelColor,
		Enum.Material.Metal,
		CFrame.new(0, sightY - baseHeight * 0.5 - 0.018, rearZ),
		"Body"
	)
	addPart(
		"RearSight_Left",
		Vector3.new(postWidth, postHeight, 0.048),
		steelColor,
		Enum.Material.Metal,
		CFrame.new(-(notchHalf + postWidth * 0.5), sightY - 0.005, rearZ),
		"Body"
	)
	addPart(
		"RearSight_Right",
		Vector3.new(postWidth, postHeight, 0.048),
		steelColor,
		Enum.Material.Metal,
		CFrame.new(notchHalf + postWidth * 0.5, sightY - 0.005, rearZ),
		"Body"
	)

	-- Points tritium discrets sur la hausse
	local rearGlow = Color3.fromRGB(90, 235, 115)
	addPart(
		"RearSight_DotL",
		Vector3.new(0.008, 0.008, 0.01),
		rearGlow,
		Enum.Material.Neon,
		CFrame.new(-(notchHalf + postWidth * 0.5), sightY - 0.002, rearZ + 0.022),
		"Body"
	)
	addPart(
		"RearSight_DotR",
		Vector3.new(0.008, 0.008, 0.01),
		rearGlow,
		Enum.Material.Neon,
		CFrame.new(notchHalf + postWidth * 0.5, sightY - 0.002, rearZ + 0.022),
		"Body"
	)

	-- Guidon avant fin parfaitement centré sur (0, sightY, frontZ)
	local frontPostH = if isPistol then 0.036 else 0.048
	addPart(
		"FrontSight_Post",
		Vector3.new(0.012, frontPostH, 0.03),
		steelColor,
		Enum.Material.Metal,
		CFrame.new(0, sightY - frontPostH * 0.5 + 0.002, frontZ),
		"Body"
	)
	addPart(
		"FrontSight_Tritium",
		Vector3.new(0.013, 0.012, 0.032),
		Color3.fromRGB(110, 255, 130),
		Enum.Material.Neon,
		CFrame.new(0, sightY, frontZ),
		"Body"
	)

	-- Oreilles de protection latérales sur les armes longues
	if not isPistol then
		addPart(
			"FrontSight_GuardL",
			Vector3.new(0.012, 0.05, 0.035),
			steelColor,
			Enum.Material.Metal,
			CFrame.new(-0.038, sightY - 0.01, frontZ) * CFrame.Angles(0, 0, math.rad(-10)),
			"Body"
		)
		addPart(
			"FrontSight_GuardR",
			Vector3.new(0.012, 0.05, 0.035),
			steelColor,
			Enum.Material.Metal,
			CFrame.new(0.038, sightY - 0.01, frontZ) * CFrame.Angles(0, 0, math.rad(10)),
			"Body"
		)
	end
end

local function buildScope3D(
	addPart: (string, Vector3, Color3, Enum.Material, CFrame, string?, number?, number?) -> (),
	sightY: number,
	darkSteel: Color3
): ()
	-- Colliers de montage
	addPart("ScopeMount_F", Vector3.new(0.11, 0.10, 0.07), darkSteel, Enum.Material.Metal, CFrame.new(0, sightY - 0.09, -0.25), "Body")
	addPart("ScopeMount_R", Vector3.new(0.11, 0.10, 0.07), darkSteel, Enum.Material.Metal, CFrame.new(0, sightY - 0.09, 0.18), "Body")

	-- Tube principal de lunette
	addPart(
		"ScopeTube",
		Vector3.new(0.12, 0.12, 0.72),
		Color3.fromRGB(26, 28, 32),
		Enum.Material.Metal,
		CFrame.new(0, sightY, -0.05) * CFrame.Angles(0, 0, math.rad(45)),
		"Body"
	)
	-- Objectif avant élargi
	addPart(
		"ScopeObjective",
		Vector3.new(0.16, 0.16, 0.24),
		Color3.fromRGB(22, 24, 28),
		Enum.Material.Metal,
		CFrame.new(0, sightY, -0.46),
		"Body"
	)
	-- Oculaire arrière
	addPart(
		"ScopeOcular",
		Vector3.new(0.145, 0.145, 0.18),
		Color3.fromRGB(22, 24, 28),
		Enum.Material.Metal,
		CFrame.new(0, sightY, 0.34),
		"Body"
	)
	-- Lentille teintée bleutée
	addPart(
		"ScopeLens",
		Vector3.new(0.12, 0.12, 0.02),
		Color3.fromRGB(48, 105, 145),
		Enum.Material.Glass,
		CFrame.new(0, sightY, 0.42),
		"Body",
		0.35,
		0.45
	)
	-- Tourelles de réglage haut & droite
	addPart("ScopeTurret_Top", Vector3.new(0.055, 0.05, 0.055), darkSteel, Enum.Material.Metal, CFrame.new(0, sightY + 0.08, -0.05), "Body")
	addPart("ScopeTurret_Side", Vector3.new(0.05, 0.055, 0.055), darkSteel, Enum.Material.Metal, CFrame.new(0.08, sightY, -0.05), "Body")
end

function WeaponModelBuilder.Build(stats: WeaponStats, includeArms: boolean): BuiltWeaponModel
	local container = Instance.new("Model")
	container.Name = "WeaponModel_" .. stats.Id

	local parts: { BuiltPartOffset } = {}
	local darkSteel = Color3.fromRGB(26, 28, 34)
	local gunMetal = Color3.fromRGB(46, 50, 58)
	local mainColor = stats.ViewmodelColor
	local accentColor = stats.AccentColor
	local sightY = stats.SightAlignOffset.Y
	local isPistol = (stats.Category == "Pistol")
	local isMelee = (stats.Category == "Melee")

	-- Root invisible servant d'ancre de référence
	local root = createSubPart(container, "VM_Root", Vector3.new(0.14, 0.14, 0.3), mainColor, Enum.Material.Metal, 1)
	table.insert(parts, { Part = root, LocalOffset = CFrame.identity, Role = "Root" })

	local function addPart(
		name: string,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		localOffset: CFrame,
		role: string?,
		transparency: number?,
		reflectance: number?
	): Part
		local p = createSubPart(container, name, size, color, material, transparency, reflectance)
		table.insert(parts, {
			Part = p,
			LocalOffset = localOffset,
			Role = role or "Body",
		})
		return p
	end

	local muzzleZ = -1.25

	if isMelee then
		muzzleZ = -0.65
		if stats.ModelStyle == "MELEE_KARAMBIT" then
			-- Manche ergonomique du Karambit + anneau de sécurité arrière
			addPart("KarambitHandle", Vector3.new(0.09, 0.11, 0.42), darkSteel, Enum.Material.SmoothPlastic, CFrame.new(0, 0.02, 0.08) * CFrame.Angles(math.rad(-14), 0, 0), "Body")
			addPart("KarambitRing", Vector3.new(0.11, 0.14, 0.14), accentColor, Enum.Material.Metal, CFrame.new(0, 0.09, 0.30) * CFrame.Angles(math.rad(45), 0, 0), "Body")
			-- Lame courbée en 3 segments avec dégradé Fade (ambre -> violet -> acier)
			addPart("KarambitBlade_Base", Vector3.new(0.035, 0.13, 0.24), accentColor, Enum.Material.Metal, CFrame.new(0, 0.0, -0.18) * CFrame.Angles(math.rad(-12), 0, 0), "Body", 0, 0.25)
			addPart("KarambitBlade_Mid", Vector3.new(0.03, 0.11, 0.24), mainColor, Enum.Material.Metal, CFrame.new(0, -0.08, -0.36) * CFrame.Angles(math.rad(-38), 0, 0), "Body", 0, 0.3)
			addPart("KarambitBlade_Tip", Vector3.new(0.024, 0.07, 0.18), Color3.fromRGB(245, 200, 92), Enum.Material.Metal, CFrame.new(0, -0.21, -0.47) * CFrame.Angles(math.rad(-62), 0, 0), "Body", 0, 0.35)
		else
			-- Couteau tactique de combat : manche, garde métallique, lame droite + pointe biseautée
			addPart("KnifeHandle", Vector3.new(0.09, 0.12, 0.40), accentColor, Enum.Material.Rubber, CFrame.new(0, 0.0, 0.12), "Body")
			addPart("KnifePommel", Vector3.new(0.10, 0.13, 0.07), darkSteel, Enum.Material.Metal, CFrame.new(0, 0.0, 0.34), "Body")
			addPart("KnifeGuard", Vector3.new(0.14, 0.20, 0.05), darkSteel, Enum.Material.Metal, CFrame.new(0, 0.02, -0.09), "Body")
			addPart("KnifeBlade", Vector3.new(0.032, 0.14, 0.56), mainColor, Enum.Material.Metal, CFrame.new(0, 0.03, -0.39), "Body", 0, 0.3)
			addPart("KnifeEdge", Vector3.new(0.02, 0.05, 0.52), Color3.fromRGB(225, 232, 240), Enum.Material.Metal, CFrame.new(0, -0.05, -0.38), "Body", 0, 0.4)
			addPart("KnifeTip", Vector3.new(0.026, 0.08, 0.14), mainColor, Enum.Material.Metal, CFrame.new(0, 0.02, -0.71) * CFrame.Angles(math.rad(-25), 0, 0), "Body", 0, 0.3)
		end
	elseif isPistol then
		-- Châssis inférieur & Poignée
		addPart("Frame", Vector3.new(0.13, 0.10, 0.72), accentColor, Enum.Material.SmoothPlastic, CFrame.new(0, 0.02, -0.06), "Body")
		addPart(
			"Grip",
			Vector3.new(0.12, 0.34, 0.16),
			accentColor,
			Enum.Material.SmoothPlastic,
			CFrame.new(0, -0.17, 0.18) * CFrame.Angles(math.rad(-16), 0, 0),
			"Body"
		)
		addPart("TriggerGuard", Vector3.new(0.04, 0.08, 0.16), accentColor, Enum.Material.SmoothPlastic, CFrame.new(0, -0.06, 0.0), "Body")

		-- Culasse mobile (Slide)
		local slideLen = if stats.Id == "DEAGLE" then 0.92 else 0.76
		local slideColor = if stats.Id == "DEAGLE" then mainColor else gunMetal
		addPart("Slide", Vector3.new(0.135, 0.11, slideLen), slideColor, Enum.Material.Metal, CFrame.new(0, 0.125, -0.10), "Bolt")

		-- Canon & Bouche
		muzzleZ = -slideLen * 0.5 - 0.14
		addPart("Barrel", Vector3.new(0.07, 0.07, 0.18), darkSteel, Enum.Material.Metal, CFrame.new(0, 0.125, muzzleZ + 0.05), "Body")

		-- Chargeur
		addPart(
			"Magazine",
			Vector3.new(0.085, 0.28, 0.12),
			darkSteel,
			Enum.Material.Metal,
			CFrame.new(0, -0.20, 0.19) * CFrame.Angles(math.rad(-16), 0, 0),
			"Magazine"
		)

		buildIronSights(addPart, sightY, 0.24, -slideLen * 0.5 - 0.04, darkSteel, true)
	else
		local style = stats.ModelStyle
		local isSniper = (stats.Category == "Sniper")
		local isShotgun = (stats.Category == "Shotgun")
		local isSmg = (stats.Category == "SMG")

		local bodyLen = if isSniper then 1.05 elseif isSmg then 0.72 else 0.88
		local handguardLen = if isSniper then 0.72 elseif isSmg then 0.44 else 0.68
		local barrelLen = if isSniper then 1.05 elseif isSmg then 0.34 else 0.58

		-- Receiver haut & bas
		addPart("UpperReceiver", Vector3.new(0.20, 0.16, bodyLen), mainColor, Enum.Material.Metal, CFrame.new(0, 0.08, 0.02), "Body")
		addPart("LowerReceiver", Vector3.new(0.19, 0.12, bodyLen * 0.85), accentColor, Enum.Material.Metal, CFrame.new(0, -0.04, 0.04), "Body")

		-- Rail supérieur Picatinny
		addPart("TopRail", Vector3.new(0.09, 0.035, bodyLen + handguardLen * 0.65), darkSteel, Enum.Material.Metal, CFrame.new(0, 0.175, -0.18), "Body")

		-- Culasse latérale mobile
		addPart("BoltCarrier", Vector3.new(0.04, 0.06, 0.24), Color3.fromRGB(130, 134, 142), Enum.Material.Metal, CFrame.new(0.095, 0.09, 0.02), "Bolt")

		-- Poignée pistolet
		addPart(
			"PistolGrip",
			Vector3.new(0.13, 0.32, 0.15),
			accentColor,
			Enum.Material.SmoothPlastic,
			CFrame.new(0, -0.22, 0.28) * CFrame.Angles(math.rad(-18), 0, 0),
			"Body"
		)

		-- Crosse (repliée/compacte sur Vector/MP5, bois sur AK/Kar98, lourde sur Intervention)
		local stockColor = if style == "AR_AK" or style == "SNIPER_KAR98" then accentColor else mainColor
		local stockMat = if style == "AR_AK" or style == "SNIPER_KAR98" then Enum.Material.Wood else Enum.Material.SmoothPlastic
		addPart("Stock", Vector3.new(0.15, 0.20, 0.64), stockColor, stockMat, CFrame.new(0, 0.02, bodyLen * 0.5 + 0.28), "Body")
		addPart("StockPad", Vector3.new(0.16, 0.25, 0.07), darkSteel, Enum.Material.Rubber, CFrame.new(0, 0.01, bodyLen * 0.5 + 0.60), "Body")

		-- Garde-main
		local hgZ = -(bodyLen * 0.5 + handguardLen * 0.48)
		local hgColor = if style == "AR_AK" or style == "SNIPER_KAR98" then accentColor else mainColor
		local hgMat = if style == "AR_AK" or style == "SNIPER_KAR98" then Enum.Material.Wood else Enum.Material.Metal
		addPart("Handguard", Vector3.new(0.18, 0.16, handguardLen), hgColor, hgMat, CFrame.new(0, 0.06, hgZ), "Body")

		if isShotgun then
			-- Pompe sous le canon pour SPAS-12 + tube magasin
			addPart("PumpForend", Vector3.new(0.19, 0.14, 0.52), accentColor, Enum.Material.SmoothPlastic, CFrame.new(0, -0.05, hgZ - 0.1), "Bolt")
			addPart("UnderTube", Vector3.new(0.08, 0.08, handguardLen + 0.32), darkSteel, Enum.Material.Metal, CFrame.new(0, 0.0, hgZ - 0.16), "Body")
		end

		-- Canon & Cache-flamme
		local barrelZ = hgZ - handguardLen * 0.5 - barrelLen * 0.45
		addPart("Barrel", Vector3.new(0.085, 0.085, barrelLen), darkSteel, Enum.Material.Metal, CFrame.new(0, 0.08, barrelZ), "Body")
		muzzleZ = barrelZ - barrelLen * 0.5 - 0.06
		addPart("MuzzleBrake", Vector3.new(0.11, 0.11, 0.14), gunMetal, Enum.Material.Metal, CFrame.new(0, 0.08, muzzleZ + 0.04), "Body")

		-- Chargeur adapté au style
		if style == "AR_AK" then
			addPart("Magazine", Vector3.new(0.11, 0.40, 0.18), accentColor, Enum.Material.Metal, CFrame.new(0, -0.26, -0.10) * CFrame.Angles(math.rad(16), 0, 0), "Magazine")
		elseif style == "SMG_MP5" or style == "SMG_VECTOR" then
			addPart("Magazine", Vector3.new(0.09, 0.42, 0.12), darkSteel, Enum.Material.Metal, CFrame.new(0, -0.27, -0.14) * CFrame.Angles(math.rad(12), 0, 0), "Magazine")
		elseif isShotgun then
			addPart("SideShellHolder", Vector3.new(0.03, 0.10, 0.34), accentColor, Enum.Material.SmoothPlastic, CFrame.new(-0.11, 0.07, 0.04), "Magazine")
		else
			addPart("Magazine", Vector3.new(0.11, 0.38, 0.17), darkSteel, Enum.Material.Metal, CFrame.new(0, -0.25, -0.10) * CFrame.Angles(math.rad(6), 0, 0), "Magazine")
		end

		-- Poignée verticale avant sur M4/SCAR/Vector
		if style == "AR_M4" or style == "AR_SCAR" or style == "SMG_VECTOR" then
			addPart("VerticalGrip", Vector3.new(0.10, 0.24, 0.11), darkSteel, Enum.Material.SmoothPlastic, CFrame.new(0, -0.13, hgZ), "Body")
		end

		-- Organes de visée : Lunette 3D pour snipers, vrai Iron Sight aligné pour toutes les autres
		if stats.HasScope then
			buildScope3D(addPart, sightY, darkSteel)
		else
			local frontSightZ = hgZ - handguardLen * 0.42
			buildIronSights(addPart, sightY, 0.28, frontSightZ, darkSteel, false)
		end
	end

	-- Point de sortie des balles (Muzzle)
	local muzzle = createSubPart(container, "VM_Muzzle", Vector3.new(0.08, 0.08, 0.08), Color3.fromRGB(255, 220, 120), Enum.Material.Neon, 1)
	table.insert(parts, { Part = muzzle, LocalOffset = CFrame.new(0, 0.08, muzzleZ), Role = "Muzzle" })

	-- Bras et gants tactiques pour la vue 1re personne
	if includeArms then
		local sleeveColor = Color3.fromRGB(48, 54, 64)
		local gloveColor = Color3.fromRGB(26, 28, 32)
		if isMelee then
			addPart(
				"RightArm",
				Vector3.new(0.22, 0.22, 0.95),
				sleeveColor,
				Enum.Material.Fabric,
				CFrame.new(0.14, -0.26, 0.62) * CFrame.Angles(math.rad(14), math.rad(-10), 0),
				"Arm"
			)
			addPart(
				"RightGlove",
				Vector3.new(0.17, 0.19, 0.24),
				gloveColor,
				Enum.Material.Leather,
				CFrame.new(0.02, -0.08, 0.14),
				"Arm"
			)
		elseif isPistol then
			addPart(
				"RightArm",
				Vector3.new(0.22, 0.22, 0.95),
				sleeveColor,
				Enum.Material.Fabric,
				CFrame.new(0.18, -0.34, 0.68) * CFrame.Angles(math.rad(16), math.rad(-14), 0),
				"Arm"
			)
			addPart(
				"RightGlove",
				Vector3.new(0.18, 0.20, 0.24),
				gloveColor,
				Enum.Material.Leather,
				CFrame.new(0.06, -0.22, 0.22) * CFrame.Angles(math.rad(8), math.rad(-8), 0),
				"Arm"
			)
			addPart(
				"LeftArm",
				Vector3.new(0.21, 0.21, 0.95),
				sleeveColor,
				Enum.Material.Fabric,
				CFrame.new(-0.20, -0.36, 0.66) * CFrame.Angles(math.rad(18), math.rad(18), 0),
				"Arm"
			)
		else
			addPart(
				"RightArm",
				Vector3.new(0.24, 0.24, 0.95),
				sleeveColor,
				Enum.Material.Fabric,
				CFrame.new(0.24, -0.36, 0.72) * CFrame.Angles(math.rad(16), math.rad(-18), 0),
				"Arm"
			)
			addPart(
				"RightGlove",
				Vector3.new(0.18, 0.22, 0.22),
				gloveColor,
				Enum.Material.Leather,
				CFrame.new(0.05, -0.24, 0.30),
				"Arm"
			)
			addPart(
				"LeftArm",
				Vector3.new(0.23, 0.23, 1.05),
				sleeveColor,
				Enum.Material.Fabric,
				CFrame.new(-0.32, -0.32, 0.30) * CFrame.Angles(math.rad(14), math.rad(28), 0),
				"Arm"
			)
			addPart(
				"LeftGlove",
				Vector3.new(0.18, 0.18, 0.26),
				gloveColor,
				Enum.Material.Leather,
				CFrame.new(-0.06, -0.06, -0.36),
				"Arm"
			)
		end
	end

	return {
		Container = container,
		Root = root,
		Muzzle = muzzle,
		Parts = parts,
	}
end

function WeaponModelBuilder.ApplyTransform(
	built: BuiltWeaponModel,
	rootCFrame: CFrame,
	boltKickZ: number,
	reloadAlpha: number
): ()
	for _, entry in built.Parts do
		local offset = entry.LocalOffset
		if entry.Role == "Bolt" and boltKickZ > 0.001 then
			offset = offset * CFrame.new(0, 0, boltKickZ)
		elseif entry.Role == "Magazine" and reloadAlpha > 0.001 then
			local drop = math.sin(reloadAlpha * math.pi) * 0.45
			offset = offset * CFrame.new(0, -drop, 0)
		end
		entry.Part.CFrame = rootCFrame * offset
	end
end

function WeaponModelBuilder.SetVisible(built: BuiltWeaponModel, visible: boolean): ()
	for _, entry in built.Parts do
		if entry.Role ~= "Root" and entry.Role ~= "Muzzle" then
			entry.Part.LocalTransparencyModifier = if visible then 0 else 1
		end
	end
end

function WeaponModelBuilder.AttachWorldModel(stats: WeaponStats, handPart: BasePart, parentModel: Model): BasePart
	local built = WeaponModelBuilder.Build(stats, false)
	built.Container.Parent = parentModel
	local attachCF = handPart.CFrame * CFrame.new(0, -0.15, -0.55)

	for _, entry in built.Parts do
		local p = entry.Part
		p.Anchored = false
		p.Massless = true
		p.CFrame = attachCF * entry.LocalOffset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handPart
		weld.Part1 = p
		weld.Parent = p
	end

	return built.Muzzle
end

return WeaponModelBuilder
