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

function WeaponModelBuilder.Build(stats: WeaponStats, includeArms: boolean, skinId: string?): BuiltWeaponModel
	local container = Instance.new("Model")
	container.Name = "WeaponModel_" .. stats.Id

	local skin = WeaponConfig.GetSkinById(skinId)
	local parts: { BuiltPartOffset } = {}
	local darkSteel = Color3.fromRGB(26, 28, 34)
	local gunMetal = Color3.fromRGB(46, 50, 58)
	local mainColor = skin.PrimaryColor or stats.ViewmodelColor
	local accentColor = skin.AccentColor or stats.AccentColor
	local mainMat = skin.PrimaryMaterial or Enum.Material.Metal
	local skinReflect = skin.Reflectance or 0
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
		local slideColor = if skin.PrimaryColor ~= nil then mainColor elseif stats.Id == "DEAGLE" then mainColor else gunMetal
		addPart("Slide", Vector3.new(0.135, 0.11, slideLen), slideColor, mainMat, CFrame.new(0, 0.125, -0.10), "Bolt", 0, skinReflect)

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
		addPart("UpperReceiver", Vector3.new(0.20, 0.16, bodyLen), mainColor, mainMat, CFrame.new(0, 0.08, 0.02), "Body", 0, skinReflect)
		addPart("LowerReceiver", Vector3.new(0.19, 0.12, bodyLen * 0.85), accentColor, Enum.Material.Metal, CFrame.new(0, -0.04, 0.04), "Body", 0, skinReflect * 0.5)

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
		local hgColor = if skin.PrimaryColor ~= nil
			then mainColor
			elseif style == "AR_AK" or style == "SNIPER_KAR98" then accentColor
			else mainColor
		local hgMat = if skin.PrimaryMaterial ~= nil
			then mainMat
			elseif style == "AR_AK" or style == "SNIPER_KAR98" then Enum.Material.Wood
			else Enum.Material.Metal
		addPart("Handguard", Vector3.new(0.18, 0.16, handguardLen), hgColor, hgMat, CFrame.new(0, 0.06, hgZ), "Body", 0, skinReflect)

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

	-- Bras Nike Tech gris + montre tactique + gants articulés correctement orientés vers -Z
	if includeArms then
		local sleeveColor = Color3.fromRGB(164, 170, 178) -- Molleton Nike Tech gris (couverture FLOKO WAR)
		local techTapeColor = Color3.fromRGB(24, 26, 30) -- Coutures thermocollées noires
		local gloveBaseColor = Color3.fromRGB(34, 37, 40) -- Gant tactique sombre
		local knuckleColor = Color3.fromRGB(54, 58, 62) -- Coque phalanges renforcée
		local watchColor = Color3.fromRGB(20, 22, 24)
		local watchDialColor = Color3.fromRGB(46, 56, 48)

		local function addForearmSegment(prefix: string, elbowPos: Vector3, wristPos: Vector3, thickness: number, withWatch: boolean): ()
			local dir = wristPos - elbowPos
			local len = math.max(0.25, dir.Magnitude)
			local mid = elbowPos + dir * 0.5
			local armCF = CFrame.lookAt(mid, wristPos)

			-- Avant-bras Nike Tech gris
			addPart(prefix .. "_Sleeve", Vector3.new(thickness, thickness * 0.96, len), sleeveColor, Enum.Material.Fabric, armCF, "Arm")
			-- Bande noire signature Nike Tech le long du côté externe
			local sideSign = if elbowPos.X >= 0 then 1 else -1
			addPart(
				prefix .. "_TechSeam",
				Vector3.new(0.025, 0.045, len * 0.92),
				techTapeColor,
				Enum.Material.SmoothPlastic,
				armCF * CFrame.new(sideSign * (thickness * 0.48), 0.02, 0),
				"Arm"
			)
			-- Poignet côtelé noir juste avant le gant
			local cuffCF = CFrame.lookAt(wristPos - dir.Unit * 0.07, wristPos)
			addPart(
				prefix .. "_Cuff",
				Vector3.new(thickness * 0.88, thickness * 0.84, 0.11),
				techTapeColor,
				Enum.Material.Fabric,
				cuffCF,
				"Arm"
			)

			-- Montre tactique sur le poignet gauche (comme sur la couverture FLOKO WAR)
			if withWatch then
				local watchCF = CFrame.lookAt(wristPos - dir.Unit * 0.13, wristPos)
				addPart(prefix .. "_WatchBand", Vector3.new(thickness * 0.96, thickness * 0.92, 0.08), watchColor, Enum.Material.Rubber, watchCF, "Arm")
				addPart(
					prefix .. "_WatchCase",
					Vector3.new(0.11, 0.035, 0.11),
					Color3.fromRGB(40, 44, 46),
					Enum.Material.Metal,
					watchCF * CFrame.new(0, thickness * 0.48, 0),
					"Arm"
				)
				addPart(
					prefix .. "_WatchDial",
					Vector3.new(0.075, 0.015, 0.075),
					watchDialColor,
					Enum.Material.Glass,
					watchCF * CFrame.new(0, thickness * 0.505, 0),
					"Arm"
				)
			end
		end

		if isMelee then
			-- MAIN DROITE : tient fermement le couteau / karambit en avant
			local rWrist = Vector3.new(0.11, -0.14, 0.42)
			local rElbow = Vector3.new(0.56, -0.58, 1.24)
			addForearmSegment("RightArm", rElbow, rWrist, 0.22, false)

			addPart("RightPalm", Vector3.new(0.075, 0.14, 0.22), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.065, -0.02, 0.18), "Arm")
			addPart("RightKnuckles", Vector3.new(0.035, 0.12, 0.14), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(0.095, -0.01, 0.14), "Arm")
			addPart("RightFingers", Vector3.new(0.12, 0.12, 0.16), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.0, -0.04, 0.12), "Arm")
			addPart("RightThumb", Vector3.new(0.052, 0.052, 0.16), gloveBaseColor, Enum.Material.Leather, CFrame.new(-0.055, 0.05, 0.11), "Arm")
		elseif isPistol then
			-- MAIN DROITE : tient la poignée pistolet (poignée à Z = 0.18, Y = -0.17)
			local rWrist = Vector3.new(0.09, -0.22, 0.34)
			local rElbow = Vector3.new(0.46, -0.58, 1.18)
			addForearmSegment("RightArm", rElbow, rWrist, 0.21, false)

			-- Paume droite côté droit de la poignée, doigts enroulés DEVANT (-Z), pouce sur le côté gauche (-X)
			addPart("RightPalm", Vector3.new(0.075, 0.16, 0.18), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.075, -0.16, 0.20) * CFrame.Angles(math.rad(-14), 0, 0), "Arm")
			addPart("RightKnuckles", Vector3.new(0.035, 0.13, 0.10), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(0.105, -0.15, 0.15) * CFrame.Angles(math.rad(-14), 0, 0), "Arm")
			addPart("RightFingers", Vector3.new(0.14, 0.14, 0.07), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.0, -0.20, 0.09) * CFrame.Angles(math.rad(-14), 0, 0), "Arm")
			addPart("RightTriggerFinger", Vector3.new(0.038, 0.04, 0.16), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.078, -0.06, 0.05), "Arm")
			addPart("RightThumb", Vector3.new(0.055, 0.055, 0.14), gloveBaseColor, Enum.Material.Leather, CFrame.new(-0.07, -0.05, 0.14) * CFrame.Angles(math.rad(6), math.rad(12), 0), "Arm")

			-- MAIN GAUCHE : prise moderne à deux mains (enveloppe les doigts droits, pouce gauche pointé vers -Z)
			local lWrist = Vector3.new(-0.11, -0.24, 0.30)
			local lElbow = Vector3.new(-0.48, -0.60, 1.14)
			addForearmSegment("LeftArm", lElbow, lWrist, 0.20, true)

			addPart("LeftPalm", Vector3.new(0.075, 0.16, 0.19), gloveBaseColor, Enum.Material.Leather, CFrame.new(-0.085, -0.17, 0.17) * CFrame.Angles(math.rad(-12), 0, 0), "Arm")
			addPart("LeftKnuckles", Vector3.new(0.035, 0.13, 0.10), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(-0.115, -0.16, 0.12) * CFrame.Angles(math.rad(-12), 0, 0), "Arm")
			addPart("LeftFingers", Vector3.new(0.16, 0.15, 0.065), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.0, -0.21, 0.04) * CFrame.Angles(math.rad(-12), 0, 0), "Arm")
			addPart("LeftThumb", Vector3.new(0.052, 0.052, 0.17), gloveBaseColor, Enum.Material.Leather, CFrame.new(-0.085, -0.03, 0.01), "Arm")
		else
			local isSniper = (stats.Category == "Sniper")
			local isSmg = (stats.Category == "SMG")
			local bodyLen = if isSniper then 1.05 elseif isSmg then 0.72 else 0.88
			local handguardLen = if isSniper then 0.72 elseif isSmg then 0.44 else 0.68
			local hgZ = -(bodyLen * 0.5 + handguardLen * 0.48)
			local hasVertGrip = (stats.ModelStyle == "AR_M4" or stats.ModelStyle == "AR_SCAR" or stats.ModelStyle == "SMG_VECTOR")

			-- MAIN DROITE : poignée pistolet (à Z = 0.28, Y = -0.22)
			local rWrist = Vector3.new(0.11, -0.26, 0.44)
			local rElbow = Vector3.new(0.56, -0.64, 1.32)
			addForearmSegment("RightArm", rElbow, rWrist, 0.23, false)

			addPart("RightPalm", Vector3.new(0.08, 0.17, 0.19), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.085, -0.20, 0.30) * CFrame.Angles(math.rad(-16), 0, 0), "Arm")
			addPart("RightKnuckles", Vector3.new(0.035, 0.14, 0.10), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(0.118, -0.19, 0.25) * CFrame.Angles(math.rad(-16), 0, 0), "Arm")
			addPart("RightFingers", Vector3.new(0.14, 0.15, 0.075), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.0, -0.24, 0.18) * CFrame.Angles(math.rad(-16), 0, 0), "Arm")
			addPart("RightTriggerFinger", Vector3.new(0.04, 0.04, 0.17), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.088, -0.09, 0.13), "Arm")
			addPart("RightThumb", Vector3.new(0.055, 0.055, 0.14), gloveBaseColor, Enum.Material.Leather, CFrame.new(-0.075, -0.09, 0.24) * CFrame.Angles(math.rad(8), math.rad(14), 0), "Arm")

			-- MAIN GAUCHE : soutient le garde-main ou la poignée verticale (paume tournée vers l'arme, jamais inversée)
			local supportY = if hasVertGrip then -0.15 else -0.04
			local lWrist = Vector3.new(-0.14, supportY - 0.09, hgZ + 0.18)
			local lElbow = Vector3.new(-0.62, -0.58, 0.72)
			addForearmSegment("LeftArm", lElbow, lWrist, 0.22, true)

			if hasVertGrip then
				-- Main gauche serrée proprement autour de la poignée verticale
				addPart("LeftPalm", Vector3.new(0.075, 0.17, 0.16), gloveBaseColor, Enum.Material.Leather, CFrame.new(-0.075, supportY, hgZ + 0.02), "Arm")
				addPart("LeftKnuckles", Vector3.new(0.035, 0.14, 0.09), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(-0.108, supportY, hgZ - 0.01), "Arm")
				addPart("LeftFingers", Vector3.new(0.13, 0.16, 0.065), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.0, supportY, hgZ - 0.07), "Arm")
				addPart("LeftThumb", Vector3.new(0.055, 0.055, 0.15), gloveBaseColor, Enum.Material.Leather, CFrame.new(-0.085, 0.02, hgZ - 0.04), "Arm")
			else
				-- Paume sous le garde-main, pouce gauche en appui sur le côté gauche, doigts remontant à droite
				addPart("LeftPalm", Vector3.new(0.17, 0.075, 0.20), gloveBaseColor, Enum.Material.Leather, CFrame.new(-0.02, -0.055, hgZ + 0.02), "Arm")
				addPart("LeftKnuckles", Vector3.new(0.04, 0.11, 0.12), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(-0.105, -0.01, hgZ + 0.01), "Arm")
				addPart("LeftFingers", Vector3.new(0.065, 0.13, 0.17), gloveBaseColor, Enum.Material.Leather, CFrame.new(0.10, 0.01, hgZ - 0.01), "Arm")
				addPart("LeftThumb", Vector3.new(0.055, 0.055, 0.18), gloveBaseColor, Enum.Material.Leather, CFrame.new(-0.105, 0.08, hgZ - 0.06), "Arm")
			end
		end
	end

	return {
		Container = container,
		Root = root,
		Muzzle = muzzle,
		Parts = parts,
	}
end

function WeaponModelBuilder.BuildGrenadePreview(gStats: WeaponConfig.GrenadeStats): Model
	local model = Instance.new("Model")
	model.Name = "GrenadePreview_" .. gStats.Id

	local body = createSubPart(model, "Body", Vector3.new(0.42, 0.56, 0.42), gStats.Color, Enum.Material.Metal)
	body.CFrame = CFrame.new(0, 0, 0)

	local band = createSubPart(model, "Band", Vector3.new(0.45, 0.10, 0.45), Color3.fromRGB(234, 136, 46), Enum.Material.SmoothPlastic)
	band.CFrame = CFrame.new(0, 0.06, 0)

	local neck = createSubPart(model, "Neck", Vector3.new(0.20, 0.16, 0.20), Color3.fromRGB(48, 52, 58), Enum.Material.Metal)
	neck.CFrame = CFrame.new(0, 0.34, 0)

	local spoon = createSubPart(model, "Spoon", Vector3.new(0.08, 0.42, 0.10), Color3.fromRGB(72, 76, 82), Enum.Material.Metal)
	spoon.CFrame = CFrame.new(0.22, 0.14, 0) * CFrame.Angles(0, 0, math.rad(-14))

	local ring = createSubPart(model, "PinRing", Vector3.new(0.14, 0.14, 0.04), Color3.fromRGB(210, 214, 220), Enum.Material.Metal)
	ring.CFrame = CFrame.new(-0.16, 0.36, 0)

	model.PrimaryPart = body
	return model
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
