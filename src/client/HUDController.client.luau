--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local AudioManager = require(script.Parent.AudioManager)
local FPSState = require(script.Parent.FPSState)
local FlockoTheme = require(script.Parent.FlockoTheme)

type CombatFeedbackPayload = WeaponConfig.CombatFeedbackPayload
type Snapshot = FPSState.Snapshot

local Colors = FlockoTheme.Colors
local Fonts = FlockoTheme.Fonts

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local combatFeedbackRemote = remotesFolder:WaitForChild("CombatFeedback") :: RemoteEvent

-- Nettoyage d'un éventuel ancien HUD
for _, oldName in { "CoD_HUD", "FlockoWar_HUD" } do
	local existing = playerGui:FindFirstChild(oldName)
	if existing ~= nil then
		existing:Destroy()
	end
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "FlockoWar_HUD"
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 5
screenGui.Parent = playerGui

-- ============================================================
-- 1. SURCOUCHES PLEIN ÉCRAN (DÉGÂTS SUBIS & LUNETTE SNIPER)
-- ============================================================
local damageEdgeFrame = Instance.new("Frame")
damageEdgeFrame.Name = "DamageEdge"
damageEdgeFrame.Size = UDim2.fromScale(1, 1)
damageEdgeFrame.BackgroundTransparency = 1
damageEdgeFrame.BorderSizePixel = 0
damageEdgeFrame.ZIndex = 1
damageEdgeFrame.Parent = screenGui

local damageStroke = Instance.new("UIStroke")
damageStroke.Color = Colors.Danger
damageStroke.Thickness = 18
damageStroke.Transparency = 1
damageStroke.Parent = damageEdgeFrame

-- Optique sniper tactique (affichée uniquement en ADS complet sur INTERVENTION)
local sniperScopeRoot = Instance.new("Frame")
sniperScopeRoot.Name = "SniperOptic"
sniperScopeRoot.Size = UDim2.fromScale(1, 1)
sniperScopeRoot.BackgroundTransparency = 1
sniperScopeRoot.BorderSizePixel = 0
sniperScopeRoot.Visible = false
sniperScopeRoot.ZIndex = 2
sniperScopeRoot.Parent = screenGui

local scopeAperture = Instance.new("Frame")
scopeAperture.Name = "Aperture"
scopeAperture.AnchorPoint = Vector2.new(0.5, 0.5)
scopeAperture.Position = UDim2.fromScale(0.5, 0.5)
scopeAperture.Size = UDim2.fromScale(0.76, 0.76)
scopeAperture.BackgroundTransparency = 1
scopeAperture.BorderSizePixel = 0
scopeAperture.Parent = sniperScopeRoot

local scopeAspect = Instance.new("UIAspectRatioConstraint")
scopeAspect.AspectRatio = 1
scopeAspect.Parent = scopeAperture

local scopeBorder = Instance.new("UIStroke")
scopeBorder.Color = Color3.fromRGB(8, 9, 8)
scopeBorder.Thickness = 2
scopeBorder.Transparency = 0.05
scopeBorder.Parent = scopeAperture

-- Masques périphériques noirs ancrés directement aux 4 bords de la fenêtre optique (zéro fente quel que soit le ratio d'écran)
local function makeScopeMask(name: string, pos: UDim2, size: UDim2, anchor: Vector2): ()
	local mask = Instance.new("Frame")
	mask.Name = name
	mask.AnchorPoint = anchor
	mask.Position = pos
	mask.Size = size
	mask.BackgroundColor3 = Color3.fromRGB(6, 7, 6)
	mask.BackgroundTransparency = 0.08
	mask.BorderSizePixel = 0
	mask.Parent = scopeAperture
end

makeScopeMask("MaskTop", UDim2.fromScale(0.5, 0), UDim2.fromOffset(4000, 2000), Vector2.new(0.5, 1))
makeScopeMask("MaskBottom", UDim2.fromScale(0.5, 1), UDim2.fromOffset(4000, 2000), Vector2.new(0.5, 0))
makeScopeMask("MaskLeft", UDim2.fromScale(0, 0.5), UDim2.fromOffset(2000, 4000), Vector2.new(1, 0.5))
makeScopeMask("MaskRight", UDim2.fromScale(1, 0.5), UDim2.fromOffset(2000, 4000), Vector2.new(0, 0.5))

-- Croix balistique & graduations mil-dot
FlockoTheme.AddHairline(scopeAperture, UDim2.fromScale(0, 0.5), UDim2.new(1, 0, 0, 1), Color3.fromRGB(10, 12, 10), 0.1)
FlockoTheme.AddHairline(scopeAperture, UDim2.fromScale(0.5, 0), UDim2.new(0, 1, 1, 0), Color3.fromRGB(10, 12, 10), 0.1)

for _, step in { -0.24, -0.16, -0.08, 0.08, 0.16, 0.24 } do
	FlockoTheme.AddHairline(
		scopeAperture,
		UDim2.new(0.5 + step, 0, 0.5, -5),
		UDim2.fromOffset(1, 10),
		Color3.fromRGB(16, 18, 16),
		0.15
	)
	FlockoTheme.AddHairline(
		scopeAperture,
		UDim2.new(0.5, -5, 0.5 + step, 0),
		UDim2.fromOffset(10, 1),
		Color3.fromRGB(16, 18, 16),
		0.15
	)
end

local opticTag = FlockoTheme.MakeLabel(
	scopeAperture,
	"OPTIQUE 4.0X // INTERVENTION",
	Fonts.Mono,
	11,
	Colors.Accent,
	Enum.TextXAlignment.Left
)
opticTag.Position = UDim2.new(0, 14, 1, -24)
opticTag.Size = UDim2.fromOffset(220, 16)

-- ============================================================
-- 2. BOUSSOLE TACTIQUE SUPÉRIEURE (TOP COMPASS)
-- ============================================================
local compassRoot = Instance.new("Frame")
compassRoot.Name = "TacticalCompass"
compassRoot.AnchorPoint = Vector2.new(0.5, 0)
compassRoot.Position = UDim2.new(0.5, 0, 0, 16)
compassRoot.Size = UDim2.fromOffset(340, 44)
compassRoot.BackgroundTransparency = 1
compassRoot.BorderSizePixel = 0
compassRoot.Visible = false
compassRoot.Parent = screenGui
FlockoTheme.AttachResponsiveScale(compassRoot)

local compassStrip = Instance.new("Frame")
compassStrip.Name = "Strip"
compassStrip.AnchorPoint = Vector2.new(0.5, 0)
compassStrip.Position = UDim2.fromScale(0.5, 0)
compassStrip.Size = UDim2.fromOffset(320, 22)
compassStrip.BackgroundColor3 = Colors.BgDark
compassStrip.BackgroundTransparency = 0.42
compassStrip.BorderSizePixel = 0
compassStrip.ClipsDescendants = true
compassStrip.Parent = compassRoot

FlockoTheme.AddHairline(compassStrip, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.BorderStrong, 0.25)

-- Repère de cap central ambré
local compassNeedle = Instance.new("Frame")
compassNeedle.Name = "CenterMarker"
compassNeedle.AnchorPoint = Vector2.new(0.5, 0)
compassNeedle.Position = UDim2.new(0.5, 0, 0, 0)
compassNeedle.Size = UDim2.fromOffset(2, 7)
compassNeedle.BackgroundColor3 = Colors.Accent
compassNeedle.BorderSizePixel = 0
compassNeedle.ZIndex = 4
compassNeedle.Parent = compassStrip

local headingBox = Instance.new("Frame")
headingBox.Name = "HeadingBox"
headingBox.AnchorPoint = Vector2.new(0.5, 0)
headingBox.Position = UDim2.new(0.5, 0, 0, 24)
headingBox.Size = UDim2.fromOffset(46, 16)
headingBox.BackgroundColor3 = Colors.BgDark
headingBox.BackgroundTransparency = 0.28
headingBox.BorderSizePixel = 0
headingBox.Parent = compassRoot

local headingLabel = FlockoTheme.MakeLabel(headingBox, "000", Fonts.Mono, 11, Colors.Accent, Enum.TextXAlignment.Center)
headingLabel.Size = UDim2.fromScale(1, 1)

type CompassMark = {
	AngleDeg: number,
	Label: TextLabel,
	Tick: Frame,
}

local compassMarks: { CompassMark } = {}
local cardinalNames: { [number]: string } = {
	[0] = "N",
	[45] = "NE",
	[90] = "E",
	[135] = "SE",
	[180] = "S",
	[225] = "SO",
	[270] = "O",
	[315] = "NO",
}

for deg = 0, 345, 15 do
	local cardinal = cardinalNames[deg]
	local isMainCardinal = (deg % 90 == 0)
	local textValue = if cardinal ~= nil then cardinal else string.format("%03d", deg)
	local markColor = if deg == 0
		then Colors.Accent
		elseif isMainCardinal then Colors.TextPrimary
		elseif cardinal ~= nil then Colors.TextSecondary
		else Colors.TextMuted

	local lbl = FlockoTheme.MakeLabel(
		compassStrip,
		textValue,
		if isMainCardinal then Fonts.Display else Fonts.Mono,
		if isMainCardinal then 14 else 10,
		markColor,
		Enum.TextXAlignment.Center
	)
	lbl.AnchorPoint = Vector2.new(0.5, 0)
	lbl.Size = UDim2.fromOffset(28, 16)
	lbl.Position = UDim2.new(0.5, 0, 0, 4)

	local tick = Instance.new("Frame")
	tick.AnchorPoint = Vector2.new(0.5, 1)
	tick.Position = UDim2.new(0.5, 0, 1, -1)
	tick.Size = UDim2.fromOffset(1, if isMainCardinal then 4 else 2)
	tick.BackgroundColor3 = markColor
	tick.BackgroundTransparency = 0.35
	tick.BorderSizePixel = 0
	tick.Parent = compassStrip

	table.insert(compassMarks, {
		AngleDeg = deg,
		Label = lbl,
		Tick = tick,
	})
end

local PIXELS_PER_DEGREE = 3.0

local function updateCompass(camera: Camera): ()
	local look = camera.CFrame.LookVector
	local headingDeg = (math.deg(math.atan2(look.X, -look.Z)) + 360) % 360
	headingLabel.Text = string.format("%03d", math.floor(headingDeg + 0.5) % 360)

	for _, mark in compassMarks do
		local delta = (mark.AngleDeg - headingDeg + 540) % 360 - 180
		local offsetX = delta * PIXELS_PER_DEGREE
		local inRange = math.abs(offsetX) <= 170
		mark.Label.Visible = inRange
		mark.Tick.Visible = inRange
		if inRange then
			mark.Label.Position = UDim2.new(0.5, offsetX, 0, 3)
			mark.Tick.Position = UDim2.new(0.5, offsetX, 1, -1)
			local edgeFade = math.clamp((math.abs(offsetX) - 110) / 55, 0, 1)
			mark.Label.TextTransparency = edgeFade
			mark.Tick.BackgroundTransparency = 0.35 + edgeFade * 0.65
		end
	end
end

-- ============================================================
-- 3. RÉTICULE DYNAMIQUE & HITMARKER X
-- ============================================================
local reticleRoot = Instance.new("Frame")
reticleRoot.Name = "ReticleRoot"
reticleRoot.AnchorPoint = Vector2.new(0.5, 0.5)
reticleRoot.Position = UDim2.fromScale(0.5, 0.5)
reticleRoot.Size = UDim2.fromOffset(140, 140)
reticleRoot.BackgroundTransparency = 1
reticleRoot.BorderSizePixel = 0
reticleRoot.ZIndex = 4
reticleRoot.Parent = screenGui

local centerDot = Instance.new("Frame")
centerDot.Name = "CenterDot"
centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
centerDot.Position = UDim2.fromScale(0.5, 0.5)
centerDot.Size = UDim2.fromOffset(3, 3)
centerDot.BackgroundColor3 = Colors.TextPrimary
centerDot.BorderSizePixel = 0
centerDot.Parent = reticleRoot

local function makeCrosshairBar(name: string, sizeX: number, sizeY: number): Frame
	local bar = Instance.new("Frame")
	bar.Name = name
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Size = UDim2.fromOffset(sizeX, sizeY)
	bar.BackgroundColor3 = Colors.TextPrimary
	bar.BorderSizePixel = 0
	bar.Parent = reticleRoot

	local outline = Instance.new("UIStroke")
	outline.Color = Color3.fromRGB(10, 12, 10)
	outline.Thickness = 1
	outline.Transparency = 0.35
	outline.Parent = bar

	return bar
end

local barTop = makeCrosshairBar("Top", 2, 11)
local barBottom = makeCrosshairBar("Bottom", 2, 11)
local barLeft = makeCrosshairBar("Left", 11, 2)
local barRight = makeCrosshairBar("Right", 11, 2)

-- Hitmarker X net
local hitmarkerRoot = Instance.new("Frame")
hitmarkerRoot.Name = "HitmarkerRoot"
hitmarkerRoot.AnchorPoint = Vector2.new(0.5, 0.5)
hitmarkerRoot.Position = UDim2.fromScale(0.5, 0.5)
hitmarkerRoot.Size = UDim2.fromOffset(48, 48)
hitmarkerRoot.BackgroundTransparency = 1
hitmarkerRoot.ZIndex = 6
hitmarkerRoot.Parent = screenGui

type HitTick = {
	Bar: Frame,
	DirX: number,
	DirY: number,
}

local hitTicks: { HitTick } = {}
local tickSpecs = {
	{ X = -1, Y = -1, Rot = 45 },
	{ X = 1, Y = -1, Rot = -45 },
	{ X = -1, Y = 1, Rot = -45 },
	{ X = 1, Y = 1, Rot = 45 },
}

for idx, spec in tickSpecs do
	local bar = Instance.new("Frame")
	bar.Name = "HitTick_" .. tostring(idx)
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Size = UDim2.fromOffset(2, 11)
	bar.Rotation = spec.Rot
	bar.BackgroundColor3 = Colors.TextPrimary
	bar.BackgroundTransparency = 1
	bar.BorderSizePixel = 0
	bar.Position = UDim2.new(0.5, spec.X * 10, 0.5, spec.Y * 10)
	bar.Parent = hitmarkerRoot
	table.insert(hitTicks, { Bar = bar, DirX = spec.X, DirY = spec.Y })
end

local hitmarkerAlpha = 0

local function triggerHitmarker(isKill: boolean, isHeadshot: boolean): ()
	local markerColor = if isKill
		then Colors.Danger
		elseif isHeadshot then Colors.Accent
		else Colors.TextPrimary

	local spreadPx = if isKill then 13 else 10
	local lengthPx = if isKill then 13 else 10

	hitmarkerAlpha = 1
	for _, tickItem in hitTicks do
		tickItem.Bar.BackgroundColor3 = markerColor
		tickItem.Bar.Size = UDim2.fromOffset(if isKill then 3 else 2, lengthPx)
		tickItem.Bar.Position = UDim2.new(0.5, tickItem.DirX * spreadPx, 0.5, tickItem.DirY * spreadPx)
		tickItem.Bar.BackgroundTransparency = 0
	end
end

-- ============================================================
-- 4. INDICATEUR DE RECHARGEMENT & CONFIRMATION D'ÉLIMINATION
-- ============================================================
local reloadCluster = Instance.new("Frame")
reloadCluster.Name = "ReloadIndicator"
reloadCluster.AnchorPoint = Vector2.new(0.5, 0.5)
reloadCluster.Position = UDim2.fromScale(0.5, 0.575)
reloadCluster.Size = UDim2.fromOffset(186, 26)
reloadCluster.BackgroundColor3 = Colors.BgDark
reloadCluster.BackgroundTransparency = 0.25
reloadCluster.BorderSizePixel = 0
reloadCluster.Visible = false
reloadCluster.ZIndex = 5
reloadCluster.Parent = screenGui
FlockoTheme.AttachResponsiveScale(reloadCluster)

local reloadAccent = FlockoTheme.AddAccentBar(reloadCluster, "Left", 2, Colors.Accent)

local reloadTextLabel = FlockoTheme.MakeLabel(
	reloadCluster,
	"RECHARGEMENT",
	Fonts.Mono,
	11,
	Colors.Accent,
	Enum.TextXAlignment.Center
)
reloadTextLabel.Position = UDim2.fromOffset(0, 2)
reloadTextLabel.Size = UDim2.new(1, 0, 0, 16)

local reloadTrack = Instance.new("Frame")
reloadTrack.Position = UDim2.fromOffset(8, 20)
reloadTrack.Size = UDim2.new(1, -16, 0, 2)
reloadTrack.BackgroundColor3 = Colors.Border
reloadTrack.BorderSizePixel = 0
reloadTrack.Parent = reloadCluster

local reloadFill = Instance.new("Frame")
reloadFill.Size = UDim2.fromScale(0, 1)
reloadFill.BackgroundColor3 = Colors.Accent
reloadFill.BorderSizePixel = 0
reloadFill.Parent = reloadTrack

-- Confirmation d'élimination sobre sous le centre
local confirmContainer = Instance.new("Frame")
confirmContainer.Name = "KillConfirmStack"
confirmContainer.AnchorPoint = Vector2.new(0.5, 0)
confirmContainer.Position = UDim2.fromScale(0.5, 0.625)
confirmContainer.Size = UDim2.fromOffset(340, 130)
confirmContainer.BackgroundTransparency = 1
confirmContainer.Parent = screenGui
FlockoTheme.AttachResponsiveScale(confirmContainer)

local confirmLayout = Instance.new("UIListLayout")
confirmLayout.SortOrder = Enum.SortOrder.LayoutOrder
confirmLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
confirmLayout.Padding = UDim.new(0, 4)
confirmLayout.Parent = confirmContainer

local confirmCounter = 0

local function showEliminationConfirm(victimName: string, isHeadshot: boolean, damage: number): ()
	confirmCounter += 1

	local strip = Instance.new("Frame")
	strip.Name = "KillConfirm"
	strip.LayoutOrder = -confirmCounter
	strip.Size = UDim2.fromOffset(310, 30)
	strip.BackgroundColor3 = Colors.BgDark
	strip.BackgroundTransparency = 0.2
	strip.BorderSizePixel = 0
	strip.Parent = confirmContainer

	local accentCol = if isHeadshot then Colors.Accent else Colors.Danger
	FlockoTheme.AddAccentBar(strip, "Left", 3, accentCol)
	FlockoTheme.AddHairline(strip, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.Border, 0.45)

	local ptsText = if isHeadshot then "+150 TIR TÊTE" else "+100 ÉLIMINÉ"
	local leftLbl = FlockoTheme.MakeLabel(strip, ptsText, Fonts.Display, 16, accentCol, Enum.TextXAlignment.Left)
	leftLbl.Position = UDim2.fromOffset(10, 0)
	leftLbl.Size = UDim2.fromOffset(122, 30)

	local rightLbl = FlockoTheme.MakeLabel(
		strip,
		string.format("%s  [-%d]", string.upper(victimName), damage),
		Fonts.Mono,
		11,
		Colors.TextPrimary,
		Enum.TextXAlignment.Right
	)
	rightLbl.Position = UDim2.fromOffset(132, 0)
	rightLbl.Size = UDim2.new(1, -142, 1, 0)

	task.delay(2.4, function()
		if strip.Parent == nil then
			return
		end
		local info = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local fadeBg = TweenService:Create(strip, info, { BackgroundTransparency = 1 })
		TweenService:Create(leftLbl, info, { TextTransparency = 1 }):Play()
		TweenService:Create(rightLbl, info, { TextTransparency = 1 }):Play()
		fadeBg:Play()
		fadeBg.Completed:Once(function()
			if strip.Parent ~= nil then
				strip:Destroy()
			end
		end)
	end)
end

-- ============================================================
-- 5. MODULE SANTÉ & POSTURE (BAS GAUCHE — SEGMENTÉ, 0PX RADIUS)
-- ============================================================
local healthCluster = Instance.new("Frame")
healthCluster.Name = "HealthCluster"
healthCluster.AnchorPoint = Vector2.new(0, 1)
healthCluster.Position = UDim2.new(0, 26, 1, -24)
healthCluster.Size = UDim2.fromOffset(270, 74)
healthCluster.BackgroundColor3 = Colors.BgDark
healthCluster.BackgroundTransparency = 0.22
healthCluster.BorderSizePixel = 0
healthCluster.Visible = false
healthCluster.Parent = screenGui
FlockoTheme.AttachResponsiveScale(healthCluster)
FlockoTheme.AddFadeGradient(healthCluster, "LeftToRight")

local healthAccentBar = FlockoTheme.AddAccentBar(healthCluster, "Left", 3, Colors.HealthOk)
FlockoTheme.AddHairline(healthCluster, UDim2.fromOffset(0, 0), UDim2.fromOffset(110, 1), Colors.BorderStrong, 0.4)

local healthNumberLabel = FlockoTheme.MakeLabel(healthCluster, "100", Fonts.Display, 40, Colors.TextPrimary)
healthNumberLabel.Position = UDim2.fromOffset(14, 2)
healthNumberLabel.Size = UDim2.fromOffset(72, 42)

local healthUnitLabel = FlockoTheme.MakeLabel(healthCluster, "PV", Fonts.Mono, 12, Colors.TextSecondary)
healthUnitLabel.Position = UDim2.fromOffset(82, 22)
healthUnitLabel.Size = UDim2.fromOffset(30, 16)

local postureLabel = FlockoTheme.MakeLabel(
	healthCluster,
	"DEBOUT",
	Fonts.Mono,
	11,
	Colors.TextSecondary,
	Enum.TextXAlignment.Right
)
postureLabel.Position = UDim2.fromOffset(118, 22)
postureLabel.Size = UDim2.fromOffset(124, 16)

-- Jauge de santé en 10 segments tactiques
local segmentContainer = Instance.new("Frame")
segmentContainer.Name = "HealthSegments"
segmentContainer.Position = UDim2.fromOffset(14, 48)
segmentContainer.Size = UDim2.fromOffset(228, 10)
segmentContainer.BackgroundTransparency = 1
segmentContainer.Parent = healthCluster

local SEGMENT_COUNT = 10
local healthSegments: { Frame } = {}
local segWidth = 20
local segGap = 3

for i = 1, SEGMENT_COUNT do
	local seg = Instance.new("Frame")
	seg.Name = "Seg_" .. tostring(i)
	seg.Position = UDim2.fromOffset((i - 1) * (segWidth + segGap), 0)
	seg.Size = UDim2.fromOffset(segWidth, 8)
	seg.BackgroundColor3 = Colors.HealthOk
	seg.BorderSizePixel = 0
	seg.Parent = segmentContainer
	table.insert(healthSegments, seg)
end

local healthStatusHint = FlockoTheme.MakeLabel(healthCluster, "ÉTAT NOMINAL", Fonts.Mono, 10, Colors.TextMuted)
healthStatusHint.Position = UDim2.fromOffset(14, 59)
healthStatusHint.Size = UDim2.fromOffset(200, 13)

-- ============================================================
-- 6. MODULE ARME, MUNITIONS & RACK D'ÉQUIPEMENT (BAS DROITE)
-- ============================================================
local ammoGroup = Instance.new("Frame")
ammoGroup.Name = "AmmoGroup"
ammoGroup.AnchorPoint = Vector2.new(1, 1)
ammoGroup.Position = UDim2.new(1, -26, 1, -24)
ammoGroup.Size = UDim2.fromOffset(286, 136)
ammoGroup.BackgroundTransparency = 1
ammoGroup.Visible = false
ammoGroup.Parent = screenGui
FlockoTheme.AttachResponsiveScale(ammoGroup)

-- Rack discret des 3 armes au-dessus du panneau munitions
type RackRow = {
	Root: Frame,
	KeyLbl: TextLabel,
	NameLbl: TextLabel,
	Marker: Frame,
}
local weaponRackRows: { [string]: RackRow } = {}

for slotIndex, weaponId in WeaponConfig.LoadoutOrder do
	local stats = WeaponConfig.Weapons[weaponId]
	local row = Instance.new("Frame")
	row.Name = "Rack_" .. weaponId
	row.AnchorPoint = Vector2.new(1, 0)
	row.Position = UDim2.new(1, 0, 0, (slotIndex - 1) * 16)
	row.Size = UDim2.fromOffset(180, 14)
	row.BackgroundTransparency = 1
	row.Parent = ammoGroup

	local marker = Instance.new("Frame")
	marker.AnchorPoint = Vector2.new(1, 0.5)
	marker.Position = UDim2.new(1, 0, 0.5, 0)
	marker.Size = UDim2.fromOffset(3, 10)
	marker.BackgroundColor3 = Colors.Accent
	marker.BorderSizePixel = 0
	marker.Parent = row

	local nameLbl = FlockoTheme.MakeLabel(
		row,
		string.upper(stats.Id),
		Fonts.Mono,
		11,
		Colors.TextMuted,
		Enum.TextXAlignment.Right
	)
	nameLbl.Position = UDim2.fromOffset(0, 0)
	nameLbl.Size = UDim2.new(1, -34, 1, 0)

	local keyLbl = FlockoTheme.MakeLabel(
		row,
		string.format("[%d]", slotIndex),
		Fonts.Mono,
		11,
		Colors.TextMuted,
		Enum.TextXAlignment.Right
	)
	keyLbl.Position = UDim2.new(1, -30, 0, 0)
	keyLbl.Size = UDim2.fromOffset(22, 14)

	weaponRackRows[weaponId] = {
		Root = row,
		KeyLbl = keyLbl,
		NameLbl = nameLbl,
		Marker = marker,
	}
end

-- Panneau principal munitions (0px radius, dégradé de fondu vers la gauche)
local ammoPanel = Instance.new("Frame")
ammoPanel.Name = "AmmoPanel"
ammoPanel.AnchorPoint = Vector2.new(1, 1)
ammoPanel.Position = UDim2.fromScale(1, 1)
ammoPanel.Size = UDim2.fromOffset(286, 80)
ammoPanel.BackgroundColor3 = Colors.BgDark
ammoPanel.BackgroundTransparency = 0.22
ammoPanel.BorderSizePixel = 0
ammoPanel.Parent = ammoGroup
FlockoTheme.AddFadeGradient(ammoPanel, "RightToLeft")

local ammoAccentBar = FlockoTheme.AddAccentBar(ammoPanel, "Right", 3, Colors.Accent)
FlockoTheme.AddHairline(ammoPanel, UDim2.new(1, -140, 0, 0), UDim2.fromOffset(140, 1), Colors.BorderStrong, 0.4)

local weaponNameLabel = FlockoTheme.MakeLabel(
	ammoPanel,
	"M4A1 TACTICAL",
	Fonts.Display,
	18,
	Colors.TextPrimary,
	Enum.TextXAlignment.Right
)
weaponNameLabel.Position = UDim2.fromOffset(10, 4)
weaponNameLabel.Size = UDim2.new(1, -86, 0, 22)

local fireModeBadge = FlockoTheme.MakeLabel(
	ammoPanel,
	"AUTO",
	Fonts.Mono,
	11,
	Colors.Accent,
	Enum.TextXAlignment.Right
)
fireModeBadge.Position = UDim2.new(1, -72, 0, 8)
fireModeBadge.Size = UDim2.fromOffset(58, 16)

local magAmmoLabel = FlockoTheme.MakeLabel(
	ammoPanel,
	"30",
	Fonts.Display,
	46,
	Colors.TextPrimary,
	Enum.TextXAlignment.Right
)
magAmmoLabel.Position = UDim2.fromOffset(66, 22)
magAmmoLabel.Size = UDim2.fromOffset(118, 44)

local slashDivider = Instance.new("Frame")
slashDivider.Position = UDim2.fromOffset(194, 34)
slashDivider.Size = UDim2.fromOffset(1, 26)
slashDivider.BackgroundColor3 = Colors.BorderStrong
slashDivider.BorderSizePixel = 0
slashDivider.Parent = ammoPanel

local reserveAmmoLabel = FlockoTheme.MakeLabel(
	ammoPanel,
	"120",
	Fonts.Mono,
	20,
	Colors.TextSecondary,
	Enum.TextXAlignment.Left
)
reserveAmmoLabel.Position = UDim2.fromOffset(204, 35)
reserveAmmoLabel.Size = UDim2.fromOffset(68, 26)

local magBarBg = Instance.new("Frame")
magBarBg.Position = UDim2.fromOffset(48, 69)
magBarBg.Size = UDim2.new(1, -62, 0, 3)
magBarBg.BackgroundColor3 = Colors.Border
magBarBg.BackgroundTransparency = 0.35
magBarBg.BorderSizePixel = 0
magBarBg.Parent = ammoPanel

local magBarFill = Instance.new("Frame")
magBarFill.AnchorPoint = Vector2.new(1, 0)
magBarFill.Position = UDim2.fromScale(1, 0)
magBarFill.Size = UDim2.fromScale(1, 1)
magBarFill.BackgroundColor3 = Colors.Accent
magBarFill.BorderSizePixel = 0
magBarFill.Parent = magBarBg

-- ============================================================
-- 7. MISE À JOUR DE L'ÉTAT FPS -> HUD
-- ============================================================
local lastHealthValue = 100
local damageFlashAlpha = 0
local isLowHealth = false
local isRegenerating = false
local regenHintEndClock = 0

local function applySnapshotToHUD(snap: Snapshot): ()
	local showCombatHud = (snap.MatchPhase == "InProgress" or snap.MatchPhase == "Countdown")
	local inProgress = (snap.MatchPhase == "InProgress")

	compassRoot.Visible = showCombatHud
	healthCluster.Visible = showCombatHud
	ammoGroup.Visible = showCombatHud

	local stats = WeaponConfig.Weapons[snap.WeaponId]
	local showSniperOptic = inProgress and (snap.WeaponId == "INTERVENTION") and (snap.AdsAlpha > 0.68)
	sniperScopeRoot.Visible = showSniperOptic
	reticleRoot.Visible = inProgress and not showSniperOptic

	if not showCombatHud then
		reloadCluster.Visible = false
		damageStroke.Transparency = 1
		return
	end

	-- Posture / Mouvement
	if snap.IsSliding then
		postureLabel.Text = "GLISSADE"
		postureLabel.TextColor3 = Colors.Accent
	elseif snap.AdsAlpha > 0.45 then
		postureLabel.Text = "VISÉE"
		postureLabel.TextColor3 = Colors.TextPrimary
	elseif snap.IsSprinting then
		postureLabel.Text = "SPRINT"
		postureLabel.TextColor3 = Colors.TextPrimary
	else
		postureLabel.Text = "DEBOUT"
		postureLabel.TextColor3 = Colors.TextSecondary
	end

	-- Panneau arme & munitions
	weaponNameLabel.Text = string.upper(stats.DisplayName)
	fireModeBadge.Text = if stats.FireMode == "Auto" then "AUTO" else "SEMI"
	magAmmoLabel.Text = tostring(snap.MagAmmo)
	reserveAmmoLabel.Text = tostring(snap.ReserveAmmo)

	local magRatio = math.clamp(snap.MagAmmo / math.max(1, stats.MagazineSize), 0, 1)
	magBarFill.Size = UDim2.fromScale(magRatio, 1)

	local lowAmmoThreshold = math.max(1, math.floor(stats.MagazineSize * 0.25))
	if snap.MagAmmo <= lowAmmoThreshold then
		magAmmoLabel.TextColor3 = Colors.Danger
		magBarFill.BackgroundColor3 = Colors.Danger
		ammoAccentBar.BackgroundColor3 = Colors.Danger
	else
		magAmmoLabel.TextColor3 = Colors.TextPrimary
		magBarFill.BackgroundColor3 = Colors.Accent
		ammoAccentBar.BackgroundColor3 = Colors.Accent
	end

	-- Rack des 3 armes
	for weaponId, row in weaponRackRows do
		local active = (weaponId == snap.WeaponId)
		row.Marker.Visible = active
		row.NameLbl.TextColor3 = if active then Colors.TextPrimary else Colors.TextMuted
		row.KeyLbl.TextColor3 = if active then Colors.Accent else Colors.TextMuted
	end

	-- Réticule dynamique
	local gapPx = math.clamp(7 + snap.CurrentSpreadDeg * 6.2, 5, 62)
	local barTransparency = math.clamp(snap.AdsAlpha * 1.15, 0, 1)

	barTop.Position = UDim2.new(0.5, 0, 0.5, -gapPx)
	barBottom.Position = UDim2.new(0.5, 0, 0.5, gapPx)
	barLeft.Position = UDim2.new(0.5, -gapPx, 0.5, 0)
	barRight.Position = UDim2.new(0.5, gapPx, 0.5, 0)

	barTop.BackgroundTransparency = barTransparency
	barBottom.BackgroundTransparency = barTransparency
	barLeft.BackgroundTransparency = barTransparency
	barRight.BackgroundTransparency = barTransparency

	if snap.AdsAlpha > 0.72 then
		centerDot.BackgroundColor3 = Colors.Danger
		centerDot.BackgroundTransparency = 0
	elseif snap.IsSprinting then
		centerDot.BackgroundColor3 = Colors.TextPrimary
		centerDot.BackgroundTransparency = 0.55
	else
		centerDot.BackgroundColor3 = Colors.TextPrimary
		centerDot.BackgroundTransparency = 0.1
	end

	-- Rechargement / chargeur vide
	if snap.IsReloading then
		reloadCluster.Visible = true
		reloadTextLabel.Text = "RECHARGEMENT"
		reloadTextLabel.TextColor3 = Colors.Accent
		reloadAccent.BackgroundColor3 = Colors.Accent
		reloadTrack.Visible = true
	elseif snap.MagAmmo == 0 and snap.ReserveAmmo > 0 then
		reloadCluster.Visible = true
		reloadTextLabel.Text = "CHARGEUR VIDE  [R]"
		reloadTextLabel.TextColor3 = Colors.Danger
		reloadAccent.BackgroundColor3 = Colors.Danger
		reloadTrack.Visible = false
	elseif snap.MagAmmo == 0 and snap.ReserveAmmo == 0 then
		reloadCluster.Visible = true
		reloadTextLabel.Text = "SANS MUNITIONS"
		reloadTextLabel.TextColor3 = Colors.Danger
		reloadAccent.BackgroundColor3 = Colors.Danger
		reloadTrack.Visible = false
	else
		reloadCluster.Visible = false
	end
end

FPSState.Subscribe(applySnapshotToHUD)

-- ============================================================
-- 8. SUIVI SANTÉ DU PERSONNAGE (NETTOYAGE PROPRE AU RESPAWN)
-- ============================================================
local healthConnections: { RBXScriptConnection } = {}

local function updateHealthDisplay(health: number, maxHealth: number, detectDelta: boolean): ()
	local safeMax = math.max(1, maxHealth)
	local clamped = math.clamp(health, 0, safeMax)
	local ratio = clamped / safeMax

	if detectDelta then
		if clamped < lastHealthValue - 0.5 then
			damageFlashAlpha = math.min(1, damageFlashAlpha + 0.75)
			isRegenerating = false
		elseif clamped > lastHealthValue + 0.2 and clamped < safeMax then
			isRegenerating = true
			regenHintEndClock = os.clock() + 0.6
		end
	end
	lastHealthValue = clamped

	healthNumberLabel.Text = tostring(math.ceil(clamped))

	local stateColor: Color3
	if ratio <= 0.30 then
		stateColor = Colors.Danger
		isLowHealth = true
		healthStatusHint.Text = "CRITIQUE"
		healthStatusHint.TextColor3 = Colors.Danger
	elseif ratio <= 0.60 then
		stateColor = Colors.HealthWarn
		isLowHealth = false
		healthStatusHint.Text = if isRegenerating then "RÉGÉNÉRATION" else "EXPOSÉ"
		healthStatusHint.TextColor3 = Colors.HealthWarn
	else
		stateColor = Colors.HealthOk
		isLowHealth = false
		healthStatusHint.Text = if isRegenerating then "RÉGÉNÉRATION" else "ÉTAT NOMINAL"
		healthStatusHint.TextColor3 = if isRegenerating then Colors.Accent else Colors.TextMuted
	end

	healthAccentBar.BackgroundColor3 = stateColor
	healthNumberLabel.TextColor3 = if isLowHealth then Colors.Danger else Colors.TextPrimary

	local litSegments = math.ceil(ratio * SEGMENT_COUNT)
	for i = 1, SEGMENT_COUNT do
		local seg = healthSegments[i]
		if i <= litSegments and clamped > 0 then
			seg.BackgroundColor3 = stateColor
			seg.BackgroundTransparency = 0.08
		else
			seg.BackgroundColor3 = Colors.BgElevated
			seg.BackgroundTransparency = 0.45
		end
	end
end

local function bindCharacterHealth(character: Model): ()
	for _, conn in healthConnections do
		conn:Disconnect()
	end
	table.clear(healthConnections)

	damageFlashAlpha = 0
	isRegenerating = false

	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid ~= nil and humanoid:IsA("Humanoid") then
		lastHealthValue = humanoid.Health
		updateHealthDisplay(humanoid.Health, humanoid.MaxHealth, false)
		table.insert(
			healthConnections,
			humanoid.HealthChanged:Connect(function(newHealth: number)
				updateHealthDisplay(newHealth, humanoid.MaxHealth, true)
			end)
		)
	end
end

localPlayer.CharacterAdded:Connect(bindCharacterHealth)
if localPlayer.Character ~= nil then
	task.spawn(bindCharacterHealth, localPlayer.Character)
end

-- ============================================================
-- 9. HITMARKER SERVEUR & BOUCLE D'ANIMATION LÉGÈRE
-- ============================================================
combatFeedbackRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: CombatFeedbackPayload
	local isKill = (payload.Kind == "Kill")
	triggerHitmarker(isKill, payload.IsHeadshot)

	if payload.IsHeadshot then
		AudioManager.Play2D("Headshot")
	else
		AudioManager.Play2D("Hitmarker")
	end

	if isKill then
		AudioManager.Play2D("KillConfirm")
		showEliminationConfirm(payload.VictimName, payload.IsHeadshot, payload.Damage)
	end
end)

RunService.RenderStepped:Connect(function(dt: number)
	-- Fondu hitmarker
	if hitmarkerAlpha > 0 then
		hitmarkerAlpha = math.max(0, hitmarkerAlpha - dt * 5.6)
		local transparency = 1 - hitmarkerAlpha
		for _, tickItem in hitTicks do
			tickItem.Bar.BackgroundTransparency = transparency
		end
	end

	local snap = FPSState.Get()
	local showCombatHud = (snap.MatchPhase == "InProgress" or snap.MatchPhase == "Countdown")

	if showCombatHud then
		-- Boussole
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			updateCompass(cam)
		end

		-- Barre de rechargement
		if snap.IsReloading and snap.ReloadDuration > 0 then
			local remaining = math.max(0, snap.ReloadEndTime - os.clock())
			local progress = math.clamp(1 - (remaining / snap.ReloadDuration), 0, 1)
			reloadFill.Size = UDim2.fromScale(progress, 1)
		end

		-- Flash dégât + pulsation critique
		if damageFlashAlpha > 0 then
			damageFlashAlpha = math.max(0, damageFlashAlpha - dt * 2.8)
		end
		if isRegenerating and os.clock() > regenHintEndClock then
			isRegenerating = false
			if not isLowHealth then
				healthStatusHint.Text = "ÉTAT NOMINAL"
				healthStatusHint.TextColor3 = Colors.TextMuted
			end
		end

		local critPulse = if isLowHealth then (0.35 + 0.18 * math.sin(os.clock() * 6.5)) else 0
		local combinedAlpha = math.max(damageFlashAlpha * 0.65, critPulse)
		damageStroke.Transparency = if combinedAlpha > 0.01 then (1 - combinedAlpha) else 1
	else
		damageStroke.Transparency = 1
	end
end)
