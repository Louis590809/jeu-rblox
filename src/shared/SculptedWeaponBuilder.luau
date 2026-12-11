--!strict

local WeaponConfig = require(script.Parent.WeaponConfig)

type WeaponStats = WeaponConfig.WeaponStats

export type SculptPartFn = (
	name: string,
	size: Vector3,
	defaultColor: Color3,
	defaultMaterial: Enum.Material,
	localOffset: CFrame,
	skinSlot: string,
	role: string?,
	shape: ("Block" | "Cylinder" | "Wedge")?,
	transparency: number?,
	reflectance: number?
) -> ()

local SculptedWeaponBuilder = {}

local STEEL_DARK = Color3.fromRGB(34, 36, 42)
local STEEL_MID = Color3.fromRGB(56, 60, 68)
local STEEL_BRIGHT = Color3.fromRGB(132, 136, 144)
local POLY_DARK = Color3.fromRGB(28, 30, 36)
local WOOD_WARM = Color3.fromRGB(128, 76, 40)
local TRITIUM_ORANGE = Color3.fromRGB(255, 86, 48)
local TRITIUM_GREEN = Color3.fromRGB(115, 255, 130)
local SCOPE_GLASS = Color3.fromRGB(58, 125, 168)

local function addTubeZ(
	p: SculptPartFn,
	name: string,
	length: number,
	diameter: number,
	color: Color3,
	mat: Enum.Material,
	cf: CFrame,
	slot: string,
	role: string?
): ()
	p(name, Vector3.new(length, diameter, diameter), color, mat, cf * CFrame.Angles(0, math.rad(90), 0), slot, role, "Cylinder")
end

local function addTubeY(
	p: SculptPartFn,
	name: string,
	height: number,
	diameter: number,
	color: Color3,
	mat: Enum.Material,
	cf: CFrame,
	slot: string,
	role: string?
): ()
	p(name, Vector3.new(height, diameter, diameter), color, mat, cf * CFrame.Angles(0, 0, math.rad(90)), slot, role, "Cylinder")
end

local function addCurvedMag(
	p: SculptPartFn,
	prefix: string,
	topPos: Vector3,
	width: number,
	depth: number,
	segLen: number,
	angleDeg1: number,
	angleDeg2: number,
	color: Color3
): ()
	local cf1 = CFrame.new(topPos) * CFrame.Angles(math.rad(angleDeg1), 0, 0)
	p(prefix .. "_Top", Vector3.new(width, segLen, depth), color, Enum.Material.Metal, cf1 * CFrame.new(0, -segLen * 0.5, 0), "Steel", "Magazine")
	local joint = cf1 * CFrame.new(0, -segLen, 0)
	local cf2 = joint * CFrame.Angles(math.rad(angleDeg2), 0, 0)
	p(prefix .. "_Bot", Vector3.new(width * 0.96, segLen, depth * 0.96), color, Enum.Material.Metal, cf2 * CFrame.new(0, -segLen * 0.45, 0), "Steel", "Magazine")
	p(prefix .. "_Plate", Vector3.new(width * 1.08, 0.025, depth * 1.08), STEEL_DARK, Enum.Material.Metal, cf2 * CFrame.new(0, -segLen * 0.92, 0), "Steel", "Magazine")
end

local function buildM4A1(p: SculptPartFn, stats: WeaponStats, hasOptic: boolean): ()
	local mainCol = stats.ViewmodelColor
	local accCol = stats.AccentColor
	local sy = stats.SightAlignOffset.Y

	-- Boîtier supérieur / inférieur (m4a1_rifle.glb)
	p("LowerReceiver", Vector3.new(0.105, 0.14, 0.42), mainCol, Enum.Material.Metal, CFrame.new(0, -0.01, 0.06), "Primary", "Body")
	p("UpperReceiver", Vector3.new(0.098, 0.105, 0.44), mainCol, Enum.Material.Metal, CFrame.new(0, 0.09, 0.05), "Primary", "Body")
	p("TopRail", Vector3.new(0.068, 0.022, 0.42), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.145, 0.05), "Steel", "Body")
	p("Magwell", Vector3.new(0.092, 0.11, 0.15), mainCol, Enum.Material.Metal, CFrame.new(0, -0.06, -0.06), "Primary", "Body")
	p("ChargingHandle", Vector3.new(0.075, 0.032, 0.06), STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.12, 0.28), "Steel", "Bolt")
	p("EjectionPort", Vector3.new(0.014, 0.048, 0.13), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0.052, 0.09, 0.03), "Steel", "Bolt")
	p("TriggerGuard", Vector3.new(0.032, 0.016, 0.14), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.105, 0.11), "Steel", "Body")
	p("PistolGrip", Vector3.new(0.082, 0.25, 0.11), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.17, 0.22) * CFrame.Angles(math.rad(-20), 0, 0), "Accent", "Body")
	addCurvedMag(p, "StanagMag", Vector3.new(0, -0.09, -0.06), 0.074, 0.13, 0.16, 8, 12, STEEL_MID)

	-- Crosse M4 télescopique + tube buffer
	addTubeZ(p, "BufferTube", 0.48, 0.082, STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.08, 0.49), "Steel", "Body")
	p("StockBody", Vector3.new(0.086, 0.12, 0.40), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.07, 0.74), "Accent", "Body")
	p("StockSlope", Vector3.new(0.082, 0.17, 0.34), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.04, 0.78), "Accent", "Body", "Wedge")
	p("StockButt", Vector3.new(0.094, 0.28, 0.05), POLY_DARK, Enum.Material.Rubber, CFrame.new(0, -0.01, 0.95), "Accent", "Body")

	-- Garde-main rond côtelé + anneau delta
	addTubeZ(p, "DeltaRing", 0.06, 0.135, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.075, -0.18), "Steel", "Body")
	addTubeZ(p, "HandguardCore", 0.42, 0.132, accCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.075, -0.41), "Accent", "Body")
	p("HandguardRibTop", Vector3.new(0.076, 0.03, 0.40), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.132, -0.41), "Accent", "Body")
	p("HandguardCap", Vector3.new(0.11, 0.12, 0.03), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.075, -0.63), "Steel", "Body")

	-- Canon + guidon triangle A-frame + cache-flamme
	addTubeZ(p, "Barrel", 0.56, 0.044, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.075, -0.89), "Steel", "Body")
	addTubeZ(p, "FlashHider", 0.11, 0.058, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.075, -1.12), "Steel", "Body")
	p("FrontSightBase", Vector3.new(0.048, 0.07, 0.12), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.095, -0.69), "Steel", "Body")
	p("FrontSightAFrame", Vector3.new(0.038, 0.11, 0.09), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.04, -0.69), "Steel", "Body", "Wedge")
	p("FrontSightWingL", Vector3.new(0.010, 0.055, 0.025), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.020, sy - 0.005, -0.69), "Steel", "Body")
	p("FrontSightWingR", Vector3.new(0.010, 0.055, 0.025), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.020, sy - 0.005, -0.69), "Steel", "Body")
	p("FrontSightPost", Vector3.new(0.008, 0.034, 0.012), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0, sy - 0.014, -0.69), "Steel", "Body")

	-- Poignée de transport détachable + oeilleton (masquée si optique montée)
	if not hasOptic then
		p("CarryHandleBar", Vector3.new(0.058, 0.028, 0.34), STEEL_MID, Enum.Material.Metal, CFrame.new(0, sy + 0.038, 0.08), "Steel", "IronSight")
		p("CarryHandleFrontLeg", Vector3.new(0.056, 0.11, 0.055), STEEL_MID, Enum.Material.Metal, CFrame.new(0, sy - 0.03, -0.06), "Steel", "IronSight")
		p("CarryHandleRearBase", Vector3.new(0.068, 0.09, 0.095), STEEL_MID, Enum.Material.Metal, CFrame.new(0, sy - 0.045, 0.22), "Steel", "IronSight")
		p("CarryRearPostL", Vector3.new(0.016, 0.05, 0.045), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.026, sy + 0.004, 0.23), "Steel", "IronSight")
		p("CarryRearPostR", Vector3.new(0.016, 0.05, 0.045), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.026, sy + 0.004, 0.23), "Steel", "IronSight")
	end
end

local function buildAK47(p: SculptPartFn, stats: WeaponStats, hasOptic: boolean): ()
	local mainCol = stats.ViewmodelColor
	local woodCol = WOOD_WARM
	local sy = stats.SightAlignOffset.Y

	-- Boîtier acier embouti + capot nervuré
	p("Receiver", Vector3.new(0.098, 0.12, 0.48), mainCol, Enum.Material.Metal, CFrame.new(0, 0.03, 0.06), "Primary", "Body")
	p("DustCover", Vector3.new(0.090, 0.052, 0.44), mainCol, Enum.Material.Metal, CFrame.new(0, 0.11, 0.07), "Primary", "Body")
	p("BoltCarrier", Vector3.new(0.022, 0.038, 0.24), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0.052, 0.085, -0.02), "Steel", "Bolt")
	p("BoltKnob", Vector3.new(0.042, 0.024, 0.032), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0.075, 0.085, 0.06), "Steel", "Bolt")
	p("TriggerGuard", Vector3.new(0.034, 0.014, 0.14), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.065, 0.13), "Steel", "Body")

	-- Garnitures bois AK-47 (crosse inclinée, poignée, garde-main)
	p("WoodGrip", Vector3.new(0.074, 0.24, 0.095), woodCol, Enum.Material.Wood, CFrame.new(0, -0.14, 0.23) * CFrame.Angles(math.rad(-20), 0, 0), "Accent", "Body")
	p("WoodStockNeck", Vector3.new(0.082, 0.11, 0.34), woodCol, Enum.Material.Wood, CFrame.new(0, 0.01, 0.48) * CFrame.Angles(math.rad(-10), 0, 0), "Accent", "Body")
	p("WoodStockBody", Vector3.new(0.086, 0.20, 0.42), woodCol, Enum.Material.Wood, CFrame.new(0, -0.05, 0.80) * CFrame.Angles(math.rad(-8), 0, 0), "Accent", "Body")
	p("StockButtPlate", Vector3.new(0.088, 0.22, 0.032), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.08, 1.00), "Steel", "Body")

	p("WoodLowerHandguard", Vector3.new(0.092, 0.085, 0.38), woodCol, Enum.Material.Wood, CFrame.new(0, 0.015, -0.37), "Accent", "Body")
	p("WoodUpperHandguard", Vector3.new(0.076, 0.055, 0.34), woodCol, Enum.Material.Wood, CFrame.new(0, 0.082, -0.37), "Accent", "Body")

	-- Chargeur banane courbe emblématique
	addCurvedMag(p, "AkBananaMag", Vector3.new(0, -0.03, -0.07), 0.068, 0.145, 0.20, 14, 18, STEEL_DARK)

	-- Tube gaz + canon + guidon AK + frein de bouche biseauté
	addTubeZ(p, "GasTube", 0.38, 0.044, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.095, -0.58), "Steel", "Body")
	p("GasBlock", Vector3.new(0.054, 0.085, 0.07), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.075, -0.74), "Steel", "Body")
	addTubeZ(p, "Barrel", 0.68, 0.044, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.052, -0.88), "Steel", "Body")
	addTubeZ(p, "CleaningRod", 0.56, 0.018, STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.016, -0.82), "Steel", "Body")
	p("MuzzleBrake", Vector3.new(0.052, 0.052, 0.08), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.052, -1.19), "Steel", "Body")

	-- Visée mire AK (hausse tangente + guidon protégé avant)
	if not hasOptic then
		p("RearSightBlock", Vector3.new(0.064, 0.055, 0.10), STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.16, -0.14), "Steel", "IronSight")
		p("RearSightL", Vector3.new(0.016, 0.048, 0.036), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.022, sy - 0.008, -0.12), "Steel", "IronSight")
		p("RearSightR", Vector3.new(0.016, 0.048, 0.036), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.022, sy - 0.008, -0.12), "Steel", "IronSight")
		p("FrontSightTower", Vector3.new(0.048, 0.11, 0.06), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.12, -1.08), "Steel", "IronSight")
		p("FrontSightHoodL", Vector3.new(0.010, 0.055, 0.03), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.018, sy - 0.006, -1.08), "Steel", "IronSight")
		p("FrontSightHoodR", Vector3.new(0.010, 0.055, 0.03), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.018, sy - 0.006, -1.08), "Steel", "IronSight")
		p("FrontSightPin", Vector3.new(0.008, 0.038, 0.012), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0, sy - 0.014, -1.08), "Steel", "IronSight")
	end
end

local function buildHK33(p: SculptPartFn, stats: WeaponStats, hasOptic: boolean): ()
	local mainCol = stats.ViewmodelColor
	local accCol = stats.AccentColor
	local sy = stats.SightAlignOffset.Y

	-- Boîtier HK flûté + tube d'armement supérieur
	p("Receiver", Vector3.new(0.102, 0.13, 0.48), mainCol, Enum.Material.Metal, CFrame.new(0, 0.03, 0.04), "Primary", "Body")
	p("LowerTriggerPack", Vector3.new(0.088, 0.09, 0.34), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.06, 0.12), "Accent", "Body")
	p("PistolGrip", Vector3.new(0.082, 0.25, 0.10), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.18, 0.24) * CFrame.Angles(math.rad(-18), 0, 0), "Accent", "Body")
	addCurvedMag(p, "HkMag", Vector3.new(0, -0.05, -0.10), 0.070, 0.135, 0.19, 6, 10, STEEL_DARK)

	-- Tube d'armement HK + levier rabattable à gauche
	addTubeZ(p, "CockingTube", 0.56, 0.064, mainCol, Enum.Material.Metal, CFrame.new(0, 0.105, -0.45), "Primary", "Body")
	p("ChargingHandle", Vector3.new(0.06, 0.026, 0.05), STEEL_MID, Enum.Material.Metal, CFrame.new(-0.045, 0.115, -0.62), "Steel", "Bolt")

	-- Garde-main mince tactique HK33 + crosse inclinée
	p("Handguard", Vector3.new(0.094, 0.105, 0.50), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.025, -0.44), "Accent", "Body")
	p("HandguardSlope", Vector3.new(0.088, 0.06, 0.22), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.03, -0.74), "Accent", "Body", "Wedge")
	p("StockTop", Vector3.new(0.086, 0.12, 0.64), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.02, 0.64) * CFrame.Angles(math.rad(-8), 0, 0), "Accent", "Body")
	p("StockButt", Vector3.new(0.090, 0.24, 0.055), POLY_DARK, Enum.Material.Rubber, CFrame.new(0, -0.08, 0.98), "Accent", "Body")

	addTubeZ(p, "Barrel", 0.52, 0.044, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.05, -0.90), "Steel", "Body")
	addTubeZ(p, "FlashHider", 0.11, 0.056, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.05, -1.14), "Steel", "Body")

	-- Dioptre HK arrière + guidon tunnel avant
	if not hasOptic then
		p("DiopterBase", Vector3.new(0.072, 0.05, 0.07), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.035, 0.18), "Steel", "IronSight")
		p("DiopterDrumL", Vector3.new(0.016, 0.044, 0.042), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.024, sy + 0.002, 0.18), "Steel", "IronSight")
		p("DiopterDrumR", Vector3.new(0.016, 0.044, 0.042), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.024, sy + 0.002, 0.18), "Steel", "IronSight")
		p("FrontHoodBase", Vector3.new(0.048, 0.08, 0.05), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.05, -0.82), "Steel", "IronSight")
		p("FrontHoodTop", Vector3.new(0.048, 0.010, 0.042), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy + 0.028, -0.82), "Steel", "IronSight")
		p("FrontHoodL", Vector3.new(0.010, 0.056, 0.042), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.020, sy, -0.82), "Steel", "IronSight")
		p("FrontHoodR", Vector3.new(0.010, 0.056, 0.042), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.020, sy, -0.82), "Steel", "IronSight")
		p("FrontPost", Vector3.new(0.008, 0.028, 0.012), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0, sy - 0.014, -0.82), "Steel", "IronSight")
	end
end

local function buildHoneyBadger(p: SculptPartFn, stats: WeaponStats, hasOptic: boolean): ()
	local tanCol = stats.ViewmodelColor
	local darkCol = stats.AccentColor
	local sy = stats.SightAlignOffset.Y

	-- Boîtier Q Honey Badger FDE/Sable + rail complet
	p("LowerReceiver", Vector3.new(0.104, 0.13, 0.42), tanCol, Enum.Material.Metal, CFrame.new(0, -0.01, 0.05), "Primary", "Body")
	p("UpperReceiver", Vector3.new(0.098, 0.105, 0.44), tanCol, Enum.Material.Metal, CFrame.new(0, 0.09, 0.04), "Primary", "Body")
	p("TopRailFull", Vector3.new(0.068, 0.022, 0.90), darkCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.148, -0.18), "Accent", "Body")
	p("ChargingHandle", Vector3.new(0.082, 0.028, 0.05), Color3.fromRGB(115, 110, 96), Enum.Material.Metal, CFrame.new(0, 0.125, 0.27), "Steel", "Bolt")
	p("BoltPort", Vector3.new(0.012, 0.044, 0.12), Color3.fromRGB(115, 110, 96), Enum.Material.Metal, CFrame.new(0.052, 0.09, 0.02), "Steel", "Bolt")
	p("PistolGrip", Vector3.new(0.080, 0.24, 0.105), darkCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.17, 0.21) * CFrame.Angles(math.rad(-18), 0, 0), "Accent", "Body")
	addCurvedMag(p, "Mag300", Vector3.new(0, -0.08, -0.07), 0.072, 0.135, 0.16, 6, 10, STEEL_DARK)

	-- Garde-main ajouré gris sombre + silencieux intégral FDE qui dépasse
	p("MLokHandguard", Vector3.new(0.114, 0.132, 0.56), darkCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.075, -0.45), "Accent", "Body")
	addTubeZ(p, "IntegralSuppressor", 0.52, 0.102, tanCol, Enum.Material.Metal, CFrame.new(0, 0.075, -0.88), "Primary", "Body")

	-- Crosse rétractable PDW 2 barres
	p("StockRodL", Vector3.new(0.020, 0.024, 0.58), darkCol, Enum.Material.Metal, CFrame.new(-0.052, 0.06, 0.58), "Accent", "Body")
	p("StockRodR", Vector3.new(0.020, 0.024, 0.58), darkCol, Enum.Material.Metal, CFrame.new(0.052, 0.06, 0.58), "Accent", "Body")
	p("StockCoreTube", Vector3.new(0.076, 0.076, 0.24), tanCol, Enum.Material.Metal, CFrame.new(0, 0.07, 0.36), "Primary", "Body")
	p("StockButt", Vector3.new(0.082, 0.22, 0.048), darkCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.01, 0.88), "Accent", "Body")

	-- Mires rabattables flip-up
	if not hasOptic then
		p("FlipRearBase", Vector3.new(0.068, 0.03, 0.07), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.045, 0.16), "Steel", "IronSight")
		p("FlipRearL", Vector3.new(0.014, 0.048, 0.032), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.024, sy, 0.16), "Steel", "IronSight")
		p("FlipRearR", Vector3.new(0.014, 0.048, 0.032), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.024, sy, 0.16), "Steel", "IronSight")
		p("FlipFrontBase", Vector3.new(0.064, 0.03, 0.06), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.045, -0.68), "Steel", "IronSight")
		p("FlipFrontL", Vector3.new(0.012, 0.048, 0.028), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.022, sy, -0.68), "Steel", "IronSight")
		p("FlipFrontR", Vector3.new(0.012, 0.048, 0.028), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.022, sy, -0.68), "Steel", "IronSight")
		p("FlipFrontPost", Vector3.new(0.008, 0.030, 0.012), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0, sy - 0.014, -0.68), "Steel", "IronSight")
	end
end

local function buildSKS(p: SculptPartFn, stats: WeaponStats, hasOptic: boolean): ()
	local mainCol = stats.ViewmodelColor
	local woodCol = WOOD_WARM
	local sy = stats.SightAlignOffset.Y

	-- Longue crosse bois monobloc type carabine SKS
	p("WoodButtStock", Vector3.new(0.088, 0.21, 0.56), woodCol, Enum.Material.Wood, CFrame.new(0, -0.06, 0.80) * CFrame.Angles(math.rad(-8), 0, 0), "Accent", "Body")
	p("WoodWrist", Vector3.new(0.084, 0.12, 0.34), woodCol, Enum.Material.Wood, CFrame.new(0, -0.02, 0.42) * CFrame.Angles(math.rad(-14), 0, 0), "Accent", "Body")
	p("WoodBody", Vector3.new(0.098, 0.11, 0.50), woodCol, Enum.Material.Wood, CFrame.new(0, 0.01, 0.04), "Accent", "Body")
	p("WoodForend", Vector3.new(0.088, 0.085, 0.66), woodCol, Enum.Material.Wood, CFrame.new(0, 0.025, -0.44), "Accent", "Body")
	p("WoodHandguardTop", Vector3.new(0.064, 0.04, 0.34), woodCol, Enum.Material.Wood, CFrame.new(0, 0.088, -0.38), "Accent", "Body")

	-- Boîtier acier + culasse chromée SKS + chargeur fixe incliné 10 coups
	p("Receiver", Vector3.new(0.086, 0.085, 0.44), mainCol, Enum.Material.Metal, CFrame.new(0, 0.085, 0.06), "Primary", "Body")
	p("ChromeBolt", Vector3.new(0.056, 0.045, 0.24), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0.016, 0.11, -0.02), "Steel", "Bolt")
	p("ChargingKnob", Vector3.new(0.045, 0.022, 0.03), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0.062, 0.11, -0.02), "Steel", "Bolt")
	p("InternalBoxMag", Vector3.new(0.064, 0.12, 0.24), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.08, -0.05) * CFrame.Angles(math.rad(-16), 0, 0), "Steel", "Magazine")
	p("TriggerGuard", Vector3.new(0.032, 0.014, 0.13), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.075, 0.18), "Steel", "Body")

	-- Long canon mince + tige de nettoyage + baïonnette pliée dessous
	addTubeZ(p, "Barrel", 0.72, 0.040, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.075, -0.86), "Steel", "Body")
	addTubeZ(p, "BayonetFolded", 0.52, 0.024, STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.036, -0.84), "Steel", "Body")

	if not hasOptic then
		p("RearSightLeaf", Vector3.new(0.048, 0.045, 0.08), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.02, -0.14), "Steel", "IronSight")
		p("RearNotchL", Vector3.new(0.014, 0.032, 0.028), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.017, sy - 0.002, -0.14), "Steel", "IronSight")
		p("RearNotchR", Vector3.new(0.014, 0.032, 0.028), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.017, sy - 0.002, -0.14), "Steel", "IronSight")
		p("FrontHoodBase", Vector3.new(0.040, 0.08, 0.045), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.05, -1.14), "Steel", "IronSight")
		p("FrontHoodPin", Vector3.new(0.008, 0.034, 0.010), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0, sy - 0.014, -1.14), "Steel", "IronSight")
	end
end

local function buildMAC10(p: SculptPartFn, stats: WeaponStats, hasOptic: boolean): ()
	local mainCol = stats.ViewmodelColor
	local accCol = stats.AccentColor
	local sy = stats.SightAlignOffset.Y

	-- Boîtier carré MAC-10 compact en tôle emboutie
	p("UpperReceiver", Vector3.new(0.135, 0.145, 0.66), mainCol, Enum.Material.Metal, CFrame.new(0, 0.11, -0.02), "Primary", "Body")
	p("LowerReceiver", Vector3.new(0.128, 0.095, 0.62), mainCol, Enum.Material.Metal, CFrame.new(0, 0.0, 0.01), "Primary", "Body")
	addTubeY(p, "TopChargingKnob", 0.07, 0.052, STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0, 0.21, -0.04), "Steel", "Bolt")
	p("TriggerGuard", Vector3.new(0.034, 0.016, 0.15), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.08, -0.14), "Steel", "Body")

	-- Poignée verticale droite + long chargeur droit + sangle olive devant
	p("GripHousing", Vector3.new(0.115, 0.34, 0.15), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.20, 0.16) * CFrame.Angles(math.rad(-6), 0, 0), "Accent", "Body")
	p("LongStickMag", Vector3.new(0.078, 0.56, 0.115), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.58, 0.19) * CFrame.Angles(math.rad(-6), 0, 0), "Steel", "Magazine")
	p("FrontSlingLoop", Vector3.new(0.045, 0.14, 0.075), Color3.fromRGB(52, 74, 52), Enum.Material.Fabric, CFrame.new(0, -0.10, -0.34), "Accent", "Body")

	-- Canon court fileté + crosse filaire repliée dessus/arrière
	addTubeZ(p, "ThreadedBarrel", 0.24, 0.068, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.10, -0.44), "Steel", "Body")
	p("WireStockTop", Vector3.new(0.11, 0.020, 0.42), STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.24, 0.32), "Steel", "Bolt")
	p("WireStockBack", Vector3.new(0.115, 0.14, 0.025), STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.16, 0.52), "Steel", "Bolt")

	if not hasOptic then
		p("RearPeepPlate", Vector3.new(0.056, 0.075, 0.022), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.02, 0.28), "Steel", "IronSight")
		p("FrontBlade", Vector3.new(0.022, 0.070, 0.028), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.022, -0.32), "Steel", "IronSight")
	end
end

local function buildSTERLING(p: SculptPartFn, stats: WeaponStats, hasOptic: boolean): ()
	local mainCol = stats.ViewmodelColor
	local accCol = stats.AccentColor
	local sy = stats.SightAlignOffset.Y

	-- Tube cylindrique Sterling + manchon perforé de refroidissement
	addTubeZ(p, "ReceiverTube", 1.18, 0.142, mainCol, Enum.Material.Metal, CFrame.new(0, 0.075, -0.34), "Primary", "Body")
	addTubeZ(p, "FrontBarrelTip", 0.12, 0.068, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.075, -0.94), "Steel", "Body")
	-- Bandes de ventilation / trous visuels sur le manchon avant
	for i = 0, 5 do
		local vz = -0.36 - i * 0.095
		p("VentBand_" .. tostring(i), Vector3.new(0.146, 0.055, 0.036), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.075, vz), "Steel", "Body")
	end
	p("BoltChargingHandle", Vector3.new(0.055, 0.026, 0.045), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0.08, 0.10, -0.05), "Steel", "Bolt")

	-- Poignée pistolet + bloc détente
	p("TriggerHousing", Vector3.new(0.085, 0.07, 0.24), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.01, 0.04), "Accent", "Body")
	p("PistolGrip", Vector3.new(0.076, 0.22, 0.095), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.14, 0.12) * CFrame.Angles(math.rad(-22), 0, 0), "Accent", "Body")

	-- Chargeur courbe latéral emblématique sur la GAUCHE (-X)
	p("SideMagWell", Vector3.new(0.11, 0.074, 0.096), mainCol, Enum.Material.Metal, CFrame.new(-0.08, 0.075, -0.26), "Primary", "Body")
	p("SideMag_1", Vector3.new(0.22, 0.060, 0.088), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.20, 0.075, -0.26) * CFrame.Angles(0, math.rad(-10), 0), "Steel", "Magazine")
	p("SideMag_2", Vector3.new(0.18, 0.058, 0.086), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.37, 0.075, -0.29) * CFrame.Angles(0, math.rad(-20), 0), "Steel", "Magazine")

	-- Crosse squelette pliante triangulaire à l'arrière
	p("StockTopArm", Vector3.new(0.032, 0.038, 0.48), accCol, Enum.Material.Metal, CFrame.new(0, 0.04, 0.46) * CFrame.Angles(math.rad(-10), 0, 0), "Accent", "Body")
	p("StockBottomArm", Vector3.new(0.028, 0.030, 0.44), accCol, Enum.Material.Metal, CFrame.new(0, -0.08, 0.46) * CFrame.Angles(math.rad(14), 0, 0), "Accent", "Body")
	p("StockButt", Vector3.new(0.048, 0.20, 0.040), accCol, Enum.Material.Metal, CFrame.new(0, -0.06, 0.69), "Accent", "Body")

	if not hasOptic then
		p("RearFlipSight", Vector3.new(0.052, 0.048, 0.036), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.01, 0.16), "Steel", "IronSight")
		p("FrontBladeGuard", Vector3.new(0.042, 0.048, 0.034), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.01, -0.86), "Steel", "IronSight")
	end
end

local function buildBARRETT50(p: SculptPartFn, stats: WeaponStats): ()
	local mainCol = stats.ViewmodelColor
	local accCol = stats.AccentColor
	local sy = stats.SightAlignOffset.Y

	-- Châssis massif .50 BMG + long rail
	p("UpperChassis", Vector3.new(0.125, 0.135, 1.02), mainCol, Enum.Material.Metal, CFrame.new(0, 0.06, 0.22), "Primary", "Body")
	p("LowerChassis", Vector3.new(0.118, 0.095, 0.88), mainCol, Enum.Material.Metal, CFrame.new(0, -0.04, 0.28), "Primary", "Body")
	p("TopRail", Vector3.new(0.072, 0.024, 0.96), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.138, 0.16), "Steel", "Body")
	p("ButtPad", Vector3.new(0.128, 0.24, 0.07), POLY_DARK, Enum.Material.Rubber, CFrame.new(0, -0.01, 1.22), "Accent", "Body")
	p("CheekRest", Vector3.new(0.124, 0.04, 0.42), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.13, 0.95), "Accent", "Body")
	p("PistolGrip", Vector3.new(0.084, 0.25, 0.11), accCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.17, 0.34) * CFrame.Angles(math.rad(-18), 0, 0), "Accent", "Body")
	p("ChargingBolt", Vector3.new(0.055, 0.032, 0.08), STEEL_BRIGHT, Enum.Material.Metal, CFrame.new(0.078, 0.06, 0.24), "Steel", "Bolt")

	-- Énorme chargeur .50 cal + poignée de transport + bipied plié
	p("BoxMag50", Vector3.new(0.092, 0.30, 0.24), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.18, 0.02) * CFrame.Angles(math.rad(6), 0, 0), "Steel", "Magazine")
	p("CarryHandle", Vector3.new(0.042, 0.026, 0.24), accCol, Enum.Material.SmoothPlastic, CFrame.new(0.06, -0.02, -0.15), "Accent", "Body")

	-- Long canon flûté + frein de bouche flèche double chambre .50 BMG
	addTubeZ(p, "HeavyBarrel", 1.32, 0.066, STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.06, -0.92), "Steel", "Body")
	p("MuzzleBrakeBody", Vector3.new(0.135, 0.095, 0.22), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.06, -1.58), "Steel", "Body")
	p("BipodLegL", Vector3.new(0.026, 0.026, 0.38), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.062, -0.02, -0.62), "Steel", "Body")
	p("BipodLegR", Vector3.new(0.026, 0.026, 0.38), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.062, -0.02, -0.62), "Steel", "Body")

	-- Lunette de précision Barrett .50
	p("ScopeMount", Vector3.new(0.068, 0.055, 0.34), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy - 0.048, 0.08), "Steel", "Body")
	addTubeZ(p, "ScopeTube", 0.62, 0.078, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy, 0.08), "Steel", "Body")
	addTubeZ(p, "ScopeFrontBell", 0.16, 0.118, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy, -0.26), "Steel", "Body")
	addTubeZ(p, "ScopeRearOcular", 0.13, 0.098, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, sy, 0.38), "Steel", "Body")
	addTubeZ(p, "ScopeGlassFront", 0.018, 0.096, SCOPE_GLASS, Enum.Material.Glass, CFrame.new(0, sy, -0.335), "Glass", "Body", 0.35, 0.45)
	addTubeZ(p, "ScopeGlassRear", 0.018, 0.080, SCOPE_GLASS, Enum.Material.Glass, CFrame.new(0, sy, 0.44), "Glass", "Body", 0.35, 0.45)
end

local function buildSHOTGUN(p: SculptPartFn, stats: WeaponStats): ()
	local mainCol = stats.ViewmodelColor
	local accCol = stats.AccentColor

	-- Crosse pompe inclinée tactique + boîtier lisse
	p("Receiver", Vector3.new(0.104, 0.135, 0.46), mainCol, Enum.Material.Metal, CFrame.new(0, 0.02, 0.02), "Primary", "Body")
	p("StockNeck", Vector3.new(0.086, 0.11, 0.32), mainCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.04, 0.36) * CFrame.Angles(math.rad(-20), 0, 0), "Primary", "Body")
	p("StockBody", Vector3.new(0.092, 0.21, 0.56), mainCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.13, 0.70) * CFrame.Angles(math.rad(-8), 0, 0), "Primary", "Body")
	p("StockPad", Vector3.new(0.096, 0.23, 0.045), POLY_DARK, Enum.Material.Rubber, CFrame.new(0, -0.16, 0.96), "Accent", "Body")
	p("TriggerGuard", Vector3.new(0.032, 0.014, 0.13), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.075, 0.14), "Steel", "Body")

	-- Canon supérieur + tube magasin inférieur + pompe coulissante (Bolt)
	addTubeZ(p, "TopBarrel", 0.96, 0.058, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.078, -0.68), "Steel", "Body")
	addTubeZ(p, "MagTube", 0.88, 0.052, STEEL_DARK, Enum.Material.Metal, CFrame.new(0, 0.015, -0.64), "Steel", "Body")
	p("BarrelClamp", Vector3.new(0.064, 0.125, 0.045), STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.045, -1.04), "Steel", "Body")
	addTubeZ(p, "PumpForend", 0.38, 0.104, accCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.012, -0.46), "Accent", "Bolt")
end

local function buildG34(p: SculptPartFn, stats: WeaponStats, hasOptic: boolean): ()
	local slideCol = stats.ViewmodelColor
	local frameCol = stats.AccentColor
	local sy = stats.SightAlignOffset.Y

	-- Carcasse polymère Glock 34 + rail Picatinny avant + pontet
	p("PolymerFrame", Vector3.new(0.092, 0.074, 0.64), frameCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.045, -0.05), "Accent", "Body")
	p("TriggerGuard", Vector3.new(0.036, 0.016, 0.16), frameCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.015, 0.06), "Accent", "Body")
	p("PistolGrip", Vector3.new(0.094, 0.32, 0.145), frameCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.15, 0.22) * CFrame.Angles(math.rad(-18), 0, 0), "Accent", "Body")
	p("MagwellFlare", Vector3.new(0.106, 0.024, 0.165), frameCol, Enum.Material.SmoothPlastic, CFrame.new(0, -0.30, 0.27) * CFrame.Angles(math.rad(-18), 0, 0), "Accent", "Body")

	-- Chargeur G34 dans la poignée
	p("GlockMag", Vector3.new(0.072, 0.30, 0.11), STEEL_DARK, Enum.Material.Metal, CFrame.new(0, -0.18, 0.23) * CFrame.Angles(math.rad(-18), 0, 0), "Steel", "Magazine")

	-- Longue culasse compétition Glock 34 (Bolt) + canon
	p("LongSlide", Vector3.new(0.096, 0.088, 0.72), slideCol, Enum.Material.Metal, CFrame.new(0, 0.115, -0.05), "Primary", "Bolt")
	addTubeZ(p, "BarrelInside", 0.24, 0.048, STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.112, -0.35), "Steel", "Body")

	-- Mires Glock : cran U arrière + point lumineux orange Tritium avant
	if not hasOptic then
		p("RearSightL", Vector3.new(0.022, 0.030, 0.032), STEEL_DARK, Enum.Material.Metal, CFrame.new(-0.024, sy - 0.008, 0.24), "Steel", "IronSight")
		p("RearSightR", Vector3.new(0.022, 0.030, 0.032), STEEL_DARK, Enum.Material.Metal, CFrame.new(0.024, sy - 0.008, 0.24), "Steel", "IronSight")
		p("FrontTritiumSight", Vector3.new(0.014, 0.026, 0.040), TRITIUM_ORANGE, Enum.Material.Neon, CFrame.new(0, sy - 0.008, -0.37), "Tritium", "IronSight")
	end
end

local function buildKARAMBIT(p: SculptPartFn, stats: WeaponStats): ()
	local bladeCol = stats.ViewmodelColor
	local handleCol = stats.AccentColor

	-- Anneau de rétention arrière (+Z)
	p("RingTop", Vector3.new(0.032, 0.022, 0.09), STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.095, 0.19), "Primary", "Body")
	p("RingBot", Vector3.new(0.032, 0.022, 0.09), STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.005, 0.19), "Primary", "Body")
	p("RingBack", Vector3.new(0.032, 0.095, 0.024), STEEL_MID, Enum.Material.Metal, CFrame.new(0, 0.05, 0.23), "Primary", "Body")

	-- Poignée ergonomique noire
	p("HandleBody", Vector3.new(0.046, 0.095, 0.28), handleCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.06, 0.03) * CFrame.Angles(math.rad(-8), 0, 0), "Accent", "Body")
	p("HandleGuard", Vector3.new(0.050, 0.105, 0.055), handleCol, Enum.Material.SmoothPlastic, CFrame.new(0, 0.02, -0.10), "Accent", "Body")

	-- Lame courbe karambit en segments inclinés
	p("BladeBase", Vector3.new(0.022, 0.11, 0.18), bladeCol, Enum.Material.Metal, CFrame.new(0, 0.02, -0.20) * CFrame.Angles(math.rad(16), 0, 0), "Primary", "Body")
	p("BladeMid", Vector3.new(0.018, 0.095, 0.16), bladeCol, Enum.Material.Metal, CFrame.new(0, -0.04, -0.33) * CFrame.Angles(math.rad(36), 0, 0), "Primary", "Body")
	p("BladeTip", Vector3.new(0.014, 0.075, 0.14), bladeCol, Enum.Material.Metal, CFrame.new(0, -0.11, -0.43) * CFrame.Angles(math.rad(56), 0, 0), "Primary", "Body", "Wedge")
end

function SculptedWeaponBuilder.AppendWeapon(
	addStyledPart: SculptPartFn,
	stats: WeaponStats,
	hasOptic: boolean
): ()
	local id = stats.Id
	if id == "M4A1" then
		buildM4A1(addStyledPart, stats, hasOptic)
	elseif id == "AK47" then
		buildAK47(addStyledPart, stats, hasOptic)
	elseif id == "HK33" then
		buildHK33(addStyledPart, stats, hasOptic)
	elseif id == "HONEY_BADGER" then
		buildHoneyBadger(addStyledPart, stats, hasOptic)
	elseif id == "SKS" then
		buildSKS(addStyledPart, stats, hasOptic)
	elseif id == "MAC10" then
		buildMAC10(addStyledPart, stats, hasOptic)
	elseif id == "STERLING" then
		buildSTERLING(addStyledPart, stats, hasOptic)
	elseif id == "BARRETT50" then
		buildBARRETT50(addStyledPart, stats)
	elseif id == "SHOTGUN" then
		buildSHOTGUN(addStyledPart, stats)
	elseif id == "G34" then
		buildG34(addStyledPart, stats, hasOptic)
	elseif id == "KARAMBIT" then
		buildKARAMBIT(addStyledPart, stats)
	else
		buildM4A1(addStyledPart, stats, hasOptic)
	end
end

return SculptedWeaponBuilder
