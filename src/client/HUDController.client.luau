--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local ProgressionConfig = require(ReplicatedStorage.Shared.ProgressionConfig)
local AudioManager = require(script.Parent.AudioManager)
local FlockoTheme = require(script.Parent.FlockoTheme)
local FPSState = require(script.Parent.FPSState)

type CombatFeedbackPayload = WeaponConfig.CombatFeedbackPayload
type ProgressionSyncPayload = ProgressionConfig.ProgressionSyncPayload
type TastyCroustyStatePayload = GameConfig.TastyCroustyStatePayload
type XpGainEvent = ProgressionConfig.XpGainEvent
type Snapshot = FPSState.Snapshot

local Colors = FlockoTheme.Colors
local Fonts = FlockoTheme.Fonts

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local combatFeedbackRemote = remotesFolder:WaitForChild("CombatFeedback") :: RemoteEvent
local grenadeFXRemote = remotesFolder:WaitForChild("GrenadeFX") :: RemoteEvent
local progressionRemote = remotesFolder:WaitForChild("ProgressionUpdate") :: RemoteEvent
local tastyUpdateRemote = remotesFolder:WaitForChild("TastyCroustyUpdate") :: RemoteEvent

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
-- 1. SURCOUCHES PLEIN ÉCRAN (DÉGÂTS, LUNETTE SNIPER & FLASHBANG)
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

-- Overlay blanc de grenade Flash
local flashOverlay = Instance.new("Frame")
flashOverlay.Name = "FlashbangOverlay"
flashOverlay.Size = UDim2.fromScale(1, 1)
flashOverlay.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
flashOverlay.BackgroundTransparency = 1
flashOverlay.BorderSizePixel = 0
flashOverlay.ZIndex = 50
flashOverlay.Parent = screenGui

local flashAlpha = 0

-- Optique sniper tactique (affichée en ADS complet sur les snipers)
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
scopeAperture.BackgroundColor3 = Color3.fromRGB(165, 205, 225)
scopeAperture.BackgroundTransparency = 0.94
scopeAperture.BorderSizePixel = 0
scopeAperture.Parent = sniperScopeRoot

local scopeAspect = Instance.new("UIAspectRatioConstraint")
scopeAspect.AspectRatio = 1
scopeAspect.Parent = scopeAperture

local scopeCircleCorner = Instance.new("UICorner")
scopeCircleCorner.CornerRadius = UDim.new(0.5, 0)
scopeCircleCorner.Parent = scopeAperture

-- Masque noir périphérique net autour de la lentille circulaire
local outerScopeMask = Instance.new("UIStroke")
outerScopeMask.Color = Color3.fromRGB(6, 7, 6)
outerScopeMask.Thickness = 1100
outerScopeMask.Transparency = 0.04
outerScopeMask.Parent = scopeAperture

local innerBevel = Instance.new("Frame")
innerBevel.Size = UDim2.fromScale(1, 1)
innerBevel.BackgroundTransparency = 1
innerBevel.Parent = scopeAperture
local innerCorner = Instance.new("UICorner")
innerCorner.CornerRadius = UDim.new(0.5, 0)
innerCorner.Parent = innerBevel
local innerBevelStroke = Instance.new("UIStroke")
innerBevelStroke.Color = Color3.fromRGB(20, 24, 20)
innerBevelStroke.Thickness = 5
innerBevelStroke.Parent = innerBevel

-- Croix balistique & graduations mil-dot
FlockoTheme.AddHairline(scopeAperture, UDim2.fromScale(0, 0.5), UDim2.new(1, 0, 0, 1), Color3.fromRGB(10, 12, 10), 0.1)
FlockoTheme.AddHairline(scopeAperture, UDim2.fromScale(0.5, 0), UDim2.new(0, 1, 1, 0), Color3.fromRGB(10, 12, 10), 0.1)

-- Piliers extérieurs épais
local function makeStadiaPost(anchor: Vector2, pos: UDim2, size: UDim2): ()
	local post = Instance.new("Frame")
	post.AnchorPoint = anchor
	post.Position = pos
	post.Size = size
	post.BackgroundColor3 = Color3.fromRGB(10, 12, 10)
	post.BorderSizePixel = 0
	post.Parent = scopeAperture
end
makeStadiaPost(Vector2.new(0, 0.5), UDim2.fromScale(0, 0.5), UDim2.new(0.24, 0, 0, 4))
makeStadiaPost(Vector2.new(1, 0.5), UDim2.fromScale(1, 0.5), UDim2.new(0.24, 0, 0, 4))
makeStadiaPost(Vector2.new(0.5, 1), UDim2.fromScale(0.5, 1), UDim2.new(0, 4, 0.24, 0))

for _, step in { -0.21, -0.14, -0.07, 0.07, 0.14, 0.21 } do
	FlockoTheme.AddHairline(
		scopeAperture,
		UDim2.new(0.5 + step, 0, 0.5, -5),
		UDim2.fromOffset(1, 10),
		Color3.fromRGB(16, 18, 16),
		0.12
	)
	FlockoTheme.AddHairline(
		scopeAperture,
		UDim2.new(0.5, -5, 0.5 + step, 0),
		UDim2.fromOffset(10, 1),
		Color3.fromRGB(16, 18, 16),
		0.12
	)
end

local scopeCenterDot = Instance.new("Frame")
scopeCenterDot.AnchorPoint = Vector2.new(0.5, 0.5)
scopeCenterDot.Position = UDim2.fromScale(0.5, 0.5)
scopeCenterDot.Size = UDim2.fromOffset(4, 4)
scopeCenterDot.BackgroundColor3 = Colors.Danger
scopeCenterDot.BorderSizePixel = 0
scopeCenterDot.Parent = scopeAperture
local scopeDotCorner = Instance.new("UICorner")
scopeDotCorner.CornerRadius = UDim.new(1, 0)
scopeDotCorner.Parent = scopeCenterDot

local opticTag = FlockoTheme.MakeLabel(
	scopeAperture,
	"OPTIQUE MIL-DOT // INTERVENTION",
	Fonts.Mono,
	11,
	Colors.Accent,
	Enum.TextXAlignment.Center
)
opticTag.AnchorPoint = Vector2.new(0.5, 0)
opticTag.Position = UDim2.fromScale(0.5, 0.14)
opticTag.Size = UDim2.fromOffset(260, 16)

-- Jauge de souffle (Shift) sous le centre de la lunette
local breathHolder = Instance.new("Frame")
breathHolder.AnchorPoint = Vector2.new(0.5, 0)
breathHolder.Position = UDim2.fromScale(0.5, 0.82)
breathHolder.Size = UDim2.fromOffset(190, 22)
breathHolder.BackgroundTransparency = 1
breathHolder.Parent = scopeAperture

local breathLabel = FlockoTheme.MakeLabel(
	breathHolder,
	"[SHIFT] RETENIR SOUFFLE",
	Fonts.Mono,
	10,
	Colors.TextPrimary,
	Enum.TextXAlignment.Center
)
breathLabel.Size = UDim2.new(1, 0, 0, 14)

local breathBg = Instance.new("Frame")
breathBg.Position = UDim2.fromOffset(15, 16)
breathBg.Size = UDim2.new(1, -30, 0, 3)
breathBg.BackgroundColor3 = Colors.Border
breathBg.BorderSizePixel = 0
breathBg.Parent = breathHolder

local breathFill = Instance.new("Frame")
breathFill.Size = UDim2.fromScale(1, 1)
breathFill.BackgroundColor3 = Colors.Accent
breathFill.BorderSizePixel = 0
breathFill.Parent = breathBg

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
compassStrip.BackgroundTransparency = 0.82
compassStrip.BorderSizePixel = 0
compassStrip.ClipsDescendants = true
compassStrip.Parent = compassRoot

FlockoTheme.AddHairline(compassStrip, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.BorderStrong, 0.45)

local compassNeedle = Instance.new("Frame")
compassNeedle.Name = "CenterMarker"
compassNeedle.AnchorPoint = Vector2.new(0.5, 0)
compassNeedle.Position = UDim2.new(0.5, 0, 0, 0)
compassNeedle.Size = UDim2.fromOffset(2, 6)
compassNeedle.BackgroundColor3 = Colors.Accent
compassNeedle.BorderSizePixel = 0
compassNeedle.ZIndex = 4
compassNeedle.Parent = compassStrip

local headingBox = Instance.new("Frame")
headingBox.Name = "HeadingBox"
headingBox.AnchorPoint = Vector2.new(0.5, 0)
headingBox.Position = UDim2.new(0.5, 0, 0, 23)
headingBox.Size = UDim2.fromOffset(44, 15)
headingBox.BackgroundTransparency = 1
headingBox.BorderSizePixel = 0
headingBox.Parent = compassRoot

local headingLabel = FlockoTheme.MakeLabel(headingBox, "000", Fonts.Mono, 11, Colors.Accent, Enum.TextXAlignment.Center)
headingLabel.Size = UDim2.fromScale(1, 1)
headingLabel.TextStrokeTransparency = 0.45

-- Bandeau minimaliste Défense Tasty Crousty (visible uniquement en mode Tasty Crousty)
local tastyStrip = Instance.new("Frame")
tastyStrip.Name = "TastyCroustyStrip"
tastyStrip.AnchorPoint = Vector2.new(0.5, 0)
tastyStrip.Position = UDim2.new(0.5, 0, 0, 62)
tastyStrip.Size = UDim2.fromOffset(360, 40)
tastyStrip.BackgroundTransparency = 1
tastyStrip.BorderSizePixel = 0
tastyStrip.Visible = false
tastyStrip.Parent = screenGui
FlockoTheme.AttachResponsiveScale(tastyStrip)

local tastyHeaderLbl = FlockoTheme.MakeLabel(
	tastyStrip,
	"TASTY CROUSTY  1500 / 1500 PV",
	Fonts.Display,
	16,
	Colors.TextPrimary,
	Enum.TextXAlignment.Center
)
tastyHeaderLbl.Position = UDim2.fromOffset(0, 0)
tastyHeaderLbl.Size = UDim2.new(1, 0, 0, 18)
tastyHeaderLbl.TextStrokeTransparency = 0.4

local tastyHpTrack = Instance.new("Frame")
tastyHpTrack.Position = UDim2.fromOffset(24, 20)
tastyHpTrack.Size = UDim2.new(1, -48, 0, 5)
tastyHpTrack.BackgroundColor3 = Colors.BgDark
tastyHpTrack.BackgroundTransparency = 0.35
tastyHpTrack.BorderSizePixel = 0
tastyHpTrack.Parent = tastyStrip

local tastyHpFill = Instance.new("Frame")
tastyHpFill.Size = UDim2.fromScale(1, 1)
tastyHpFill.BackgroundColor3 = Colors.Accent
tastyHpFill.BorderSizePixel = 0
tastyHpFill.Parent = tastyHpTrack

local tastyMetaLbl = FlockoTheme.MakeLabel(
	tastyStrip,
	"BARR. 0/3  |  TOURELLES 0/4  |  FRITEUSES +0 $/s",
	Fonts.Mono,
	10,
	Colors.AccentSand,
	Enum.TextXAlignment.Center
)
tastyMetaLbl.Position = UDim2.fromOffset(0, 27)
tastyMetaLbl.Size = UDim2.new(1, 0, 0, 14)
tastyMetaLbl.TextStrokeTransparency = 0.45

local tastyNoticeLbl = FlockoTheme.MakeLabel(
	tastyStrip,
	"",
	Fonts.Mono,
	11,
	Colors.CoinGold,
	Enum.TextXAlignment.Center
)
tastyNoticeLbl.Position = UDim2.fromOffset(0, 44)
tastyNoticeLbl.Size = UDim2.new(1, 0, 0, 16)
tastyNoticeLbl.TextStrokeTransparency = 0.4
tastyNoticeLbl.Visible = false

local tastyActive = false
local tastyNoticeToken = 0

tastyUpdateRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: TastyCroustyStatePayload
	tastyActive = payload.Active
	local snap = FPSState.Get()
	tastyStrip.Visible = tastyActive and (snap.MatchPhase == "InProgress" or snap.MatchPhase == "Countdown")

	local ratio = math.clamp(payload.Health / math.max(1, payload.MaxHealth), 0, 1)
	tastyHeaderLbl.Text = string.format("TASTY CROUSTY   %d / %d PV", payload.Health, payload.MaxHealth)
	tastyHpFill.Size = UDim2.fromScale(ratio, 1)
	if ratio <= 0.30 then
		tastyHpFill.BackgroundColor3 = Colors.Danger
	elseif ratio <= 0.60 then
		tastyHpFill.BackgroundColor3 = Colors.Accent
	else
		tastyHpFill.BackgroundColor3 = Colors.HealthOk
	end

	local tierText = if payload.PlayerWeaponTier > 0
		then string.format("  |  BOOST N%d", payload.PlayerWeaponTier)
		else ""
	tastyMetaLbl.Text = string.format(
		"BARR. %d/3  |  TOURELLES %d/4  |  FRITEUSES +%d $/s%s",
		payload.BarricadeLevel,
		payload.TurretCount,
		payload.IncomePerSec,
		tierText
	)

	if payload.Notice ~= nil and payload.Notice ~= "" then
		tastyNoticeToken += 1
		local token = tastyNoticeToken
		tastyNoticeLbl.Text = payload.Notice
		tastyNoticeLbl.TextTransparency = 0
		tastyNoticeLbl.Visible = true
		AudioManager.Play2D("WallBuy")
		task.delay(2.8, function()
			if token == tastyNoticeToken then
				tastyNoticeLbl.Visible = false
			end
		end)
	end
end)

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
-- 3. RÉTICULE HIPFIRE (MASQUÉ EN IRON SIGHT) & HITMARKER X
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
-- 4. INDICATEUR DE RECHARGEMENT, CUISSON GRENADE & CONFIRMATION KILL
-- ============================================================
local reloadCluster = Instance.new("Frame")
reloadCluster.Name = "ReloadIndicator"
reloadCluster.AnchorPoint = Vector2.new(0.5, 0.5)
reloadCluster.Position = UDim2.fromScale(0.5, 0.575)
reloadCluster.Size = UDim2.fromOffset(196, 26)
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
-- 5. MODULE SANTÉ & POSTURE (BAS GAUCHE — ÉPURÉ FLOKO WAR)
-- ============================================================
local healthCluster = Instance.new("Frame")
healthCluster.Name = "HealthCluster"
healthCluster.AnchorPoint = Vector2.new(0, 1)
healthCluster.Position = UDim2.new(0, 28, 1, -24)
healthCluster.Size = UDim2.fromOffset(250, 68)
healthCluster.BackgroundTransparency = 1
healthCluster.BorderSizePixel = 0
healthCluster.Visible = false
healthCluster.Parent = screenGui
FlockoTheme.AttachResponsiveScale(healthCluster)

local healthAccentBar = FlockoTheme.AddAccentBar(healthCluster, "Left", 2, Colors.HealthOk)

local healthNumberLabel = FlockoTheme.MakeLabel(healthCluster, "100", Fonts.Display, 42, Colors.TextPrimary)
healthNumberLabel.Position = UDim2.fromOffset(12, 0)
healthNumberLabel.Size = UDim2.fromOffset(72, 40)
healthNumberLabel.TextStrokeTransparency = 0.45

local healthUnitLabel = FlockoTheme.MakeLabel(healthCluster, "PV", Fonts.Mono, 11, Colors.AccentSand)
healthUnitLabel.Position = UDim2.fromOffset(80, 21)
healthUnitLabel.Size = UDim2.fromOffset(28, 14)
healthUnitLabel.TextStrokeTransparency = 0.5

local postureLabel = FlockoTheme.MakeLabel(
	healthCluster,
	"DEBOUT",
	Fonts.Mono,
	11,
	Colors.TextSecondary,
	Enum.TextXAlignment.Right
)
postureLabel.Position = UDim2.fromOffset(112, 21)
postureLabel.Size = UDim2.fromOffset(122, 14)
postureLabel.TextStrokeTransparency = 0.5

local segmentContainer = Instance.new("Frame")
segmentContainer.Name = "HealthSegments"
segmentContainer.Position = UDim2.fromOffset(12, 44)
segmentContainer.Size = UDim2.fromOffset(222, 6)
segmentContainer.BackgroundTransparency = 1
segmentContainer.Parent = healthCluster

local SEGMENT_COUNT = 10
local healthSegments: { Frame } = {}
local segWidth = 19
local segGap = 3

for i = 1, SEGMENT_COUNT do
	local seg = Instance.new("Frame")
	seg.Name = "Seg_" .. tostring(i)
	seg.Position = UDim2.fromOffset((i - 1) * (segWidth + segGap), 0)
	seg.Size = UDim2.fromOffset(segWidth, 5)
	seg.BackgroundColor3 = Colors.HealthOk
	seg.BorderSizePixel = 0
	seg.Parent = segmentContainer
	table.insert(healthSegments, seg)
end

local healthStatusHint = FlockoTheme.MakeLabel(healthCluster, "OPÉRATIONNEL", Fonts.Mono, 10, Colors.TextSecondary)
healthStatusHint.Position = UDim2.fromOffset(12, 53)
healthStatusHint.Size = UDim2.fromOffset(200, 13)
healthStatusHint.TextStrokeTransparency = 0.5

-- ============================================================
-- 6. MODULE ARME, MUNITIONS, GRENADE & RACK ÉPURÉ (BAS DROITE)
-- ============================================================
local ammoGroup = Instance.new("Frame")
ammoGroup.Name = "AmmoGroup"
ammoGroup.AnchorPoint = Vector2.new(1, 1)
ammoGroup.Position = UDim2.new(1, -28, 1, -24)
ammoGroup.Size = UDim2.fromOffset(286, 156)
ammoGroup.BackgroundTransparency = 1
ammoGroup.Visible = false
ammoGroup.Parent = screenGui
FlockoTheme.AttachResponsiveScale(ammoGroup)

type RackRow = {
	Root: Frame,
	KeyLbl: TextLabel,
	NameLbl: TextLabel,
	Marker: Frame,
}
local rackRows: { RackRow } = {}

local function makeRackRow(order: number, keyText: string): RackRow
	local row = Instance.new("Frame")
	row.AnchorPoint = Vector2.new(1, 0)
	row.Position = UDim2.new(1, 0, 0, (order - 1) * 16)
	row.Size = UDim2.fromOffset(230, 14)
	row.BackgroundTransparency = 1
	row.Parent = ammoGroup

	local marker = Instance.new("Frame")
	marker.AnchorPoint = Vector2.new(1, 0.5)
	marker.Position = UDim2.new(1, 0, 0.5, 0)
	marker.Size = UDim2.fromOffset(2, 10)
	marker.BackgroundColor3 = Colors.Accent
	marker.BorderSizePixel = 0
	marker.Parent = row

	local nameLbl = FlockoTheme.MakeLabel(row, "", Fonts.Mono, 11, Colors.TextMuted, Enum.TextXAlignment.Right)
	nameLbl.Position = UDim2.fromOffset(0, 0)
	nameLbl.Size = UDim2.new(1, -34, 1, 0)
	nameLbl.TextStrokeTransparency = 0.5

	local keyLbl = FlockoTheme.MakeLabel(row, keyText, Fonts.Mono, 11, Colors.TextMuted, Enum.TextXAlignment.Right)
	keyLbl.Position = UDim2.new(1, -30, 0, 0)
	keyLbl.Size = UDim2.fromOffset(24, 14)
	keyLbl.TextStrokeTransparency = 0.5

	return {
		Root = row,
		KeyLbl = keyLbl,
		NameLbl = nameLbl,
		Marker = marker,
	}
end

rackRows[1] = makeRackRow(1, "[1]")
rackRows[2] = makeRackRow(2, "[2]")
rackRows[3] = makeRackRow(3, "[3]")
rackRows[4] = makeRackRow(4, "[G]")

local ammoPanel = Instance.new("Frame")
ammoPanel.Name = "AmmoPanel"
ammoPanel.AnchorPoint = Vector2.new(1, 1)
ammoPanel.Position = UDim2.fromScale(1, 1)
ammoPanel.Size = UDim2.fromOffset(286, 78)
ammoPanel.BackgroundTransparency = 1
ammoPanel.BorderSizePixel = 0
ammoPanel.Parent = ammoGroup

local ammoAccentBar = FlockoTheme.AddAccentBar(ammoPanel, "Right", 2, Colors.Accent)

local weaponNameLabel = FlockoTheme.MakeLabel(
	ammoPanel,
	"M4A1 TACTICAL",
	Fonts.Display,
	18,
	Colors.TextPrimary,
	Enum.TextXAlignment.Right
)
weaponNameLabel.Position = UDim2.fromOffset(10, 2)
weaponNameLabel.Size = UDim2.new(1, -84, 0, 22)
weaponNameLabel.TextStrokeTransparency = 0.45

local fireModeBadge = FlockoTheme.MakeLabel(
	ammoPanel,
	"AUTO",
	Fonts.Mono,
	11,
	Colors.Accent,
	Enum.TextXAlignment.Right
)
fireModeBadge.Position = UDim2.new(1, -70, 0, 6)
fireModeBadge.Size = UDim2.fromOffset(58, 16)
fireModeBadge.TextStrokeTransparency = 0.45

local magAmmoLabel = FlockoTheme.MakeLabel(
	ammoPanel,
	"30",
	Fonts.Display,
	48,
	Colors.TextPrimary,
	Enum.TextXAlignment.Right
)
magAmmoLabel.Position = UDim2.fromOffset(58, 20)
magAmmoLabel.Size = UDim2.fromOffset(118, 46)
magAmmoLabel.TextStrokeTransparency = 0.4

local slashDivider = Instance.new("Frame")
slashDivider.Position = UDim2.fromOffset(186, 33)
slashDivider.Size = UDim2.fromOffset(1, 26)
slashDivider.BackgroundColor3 = Colors.AccentSand
slashDivider.BackgroundTransparency = 0.35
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
reserveAmmoLabel.Position = UDim2.fromOffset(196, 34)
reserveAmmoLabel.Size = UDim2.fromOffset(76, 26)
reserveAmmoLabel.TextStrokeTransparency = 0.45

local magBarBg = Instance.new("Frame")
magBarBg.Position = UDim2.fromOffset(54, 70)
magBarBg.Size = UDim2.new(1, -66, 0, 3)
magBarBg.BackgroundColor3 = Colors.BgDark
magBarBg.BackgroundTransparency = 0.45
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
	local showCombatHud = (snap.MatchPhase == "InProgress" or snap.MatchPhase == "Countdown") and not snap.IsArsenalOpen
	local inProgress = (snap.MatchPhase == "InProgress") and not snap.IsArsenalOpen

	compassRoot.Visible = showCombatHud
	tastyStrip.Visible = showCombatHud and tastyActive
	healthCluster.Visible = showCombatHud
	ammoGroup.Visible = showCombatHud

	local stats = WeaponConfig.Weapons[snap.WeaponId]
	local gStats = WeaponConfig.Grenades[snap.GrenadeId]
	local showSniperOptic = inProgress and snap.IsScopeActive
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
	local isMelee = (stats.Category == "Melee")
	fireModeBadge.Text = if isMelee
		then "MÊLÉE"
		elseif stats.Pellets > 1 then "POMPE"
		elseif stats.FireMode == "Auto" then "AUTO"
		else "SEMI"

	if isMelee then
		magAmmoLabel.Text = "∞"
		reserveAmmoLabel.Text = "VITESSE+"
		magBarFill.Size = UDim2.fromScale(1, 1)
		magAmmoLabel.TextColor3 = Colors.Accent
		magBarFill.BackgroundColor3 = Colors.Accent
		ammoAccentBar.BackgroundColor3 = Colors.Accent
	else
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
	end

	-- Rack dynamique : [1] Principale, [2] Secondaire, [3] Couteau, [G] Grenade
	local pStats = if snap.PrimaryId ~= nil then WeaponConfig.Weapons[snap.PrimaryId] else nil
	local sStats = WeaponConfig.Weapons[snap.SecondaryId]
	local mStats = WeaponConfig.Weapons[snap.MeleeId]

	rackRows[1].NameLbl.Text = if pStats ~= nil then string.upper(pStats.Id) else "-- VIDE --"
	rackRows[1].Marker.Visible = (snap.EquippedSlot == 1 and pStats ~= nil)
	rackRows[1].NameLbl.TextColor3 = if snap.EquippedSlot == 1 and pStats ~= nil then Colors.TextPrimary else Colors.TextMuted
	rackRows[1].KeyLbl.TextColor3 = if snap.EquippedSlot == 1 and pStats ~= nil then Colors.Accent else Colors.TextMuted

	rackRows[2].NameLbl.Text = string.upper(sStats.Id)
	rackRows[2].Marker.Visible = (snap.EquippedSlot == 2)
	rackRows[2].NameLbl.TextColor3 = if snap.EquippedSlot == 2 then Colors.TextPrimary else Colors.TextMuted
	rackRows[2].KeyLbl.TextColor3 = if snap.EquippedSlot == 2 then Colors.Accent else Colors.TextMuted

	rackRows[3].NameLbl.Text = string.upper(mStats.Id)
	rackRows[3].Marker.Visible = (snap.EquippedSlot == 3)
	rackRows[3].NameLbl.TextColor3 = if snap.EquippedSlot == 3 then Colors.TextPrimary else Colors.TextMuted
	rackRows[3].KeyLbl.TextColor3 = if snap.EquippedSlot == 3 then Colors.Accent else Colors.TextMuted

	rackRows[4].NameLbl.Text = string.format("%s x%d", string.upper(gStats.Id), snap.GrenadeCount)
	rackRows[4].Marker.Visible = snap.IsCookingGrenade
	rackRows[4].NameLbl.TextColor3 = if snap.GrenadeCount > 0 then Colors.Accent else Colors.TextMuted
	rackRows[4].KeyLbl.TextColor3 = if snap.GrenadeCount > 0 then Colors.Accent else Colors.TextMuted

	-- Réticule hipfire (s'efface en visée pour laisser la place à l'Iron Sight 3D)
	local gapPx = math.clamp(7 + snap.CurrentSpreadDeg * 6.2, 5, 62)
	local barTransparency = math.clamp(snap.AdsAlpha * 1.4, 0, 1)

	barTop.Position = UDim2.new(0.5, 0, 0.5, -gapPx)
	barBottom.Position = UDim2.new(0.5, 0, 0.5, gapPx)
	barLeft.Position = UDim2.new(0.5, -gapPx, 0.5, 0)
	barRight.Position = UDim2.new(0.5, gapPx, 0.5, 0)

	barTop.BackgroundTransparency = barTransparency
	barBottom.BackgroundTransparency = barTransparency
	barLeft.BackgroundTransparency = barTransparency
	barRight.BackgroundTransparency = barTransparency

	-- En visée iron sight, on efface aussi le point artificiel pour viser avec le vrai guidon 3D
	if snap.AdsAlpha > 0.35 then
		centerDot.BackgroundTransparency = math.clamp((snap.AdsAlpha - 0.35) / 0.35, 0.1, 1)
	elseif snap.IsSprinting then
		centerDot.BackgroundColor3 = Colors.TextPrimary
		centerDot.BackgroundTransparency = 0.55
	else
		centerDot.BackgroundColor3 = Colors.TextPrimary
		centerDot.BackgroundTransparency = 0.1
	end

	-- Lunette sniper : étiquette + jauge de souffle
	if showSniperOptic then
		opticTag.Text = string.format("OPTIQUE MIL-DOT // %s", string.upper(stats.DisplayName))
		breathFill.Size = UDim2.fromScale(snap.ScopeHoldBreathAlpha, 1)
		breathLabel.Text = if snap.IsHoldingBreath then "SOUFFLE RETENU" else "[SHIFT] RETENIR SOUFFLE"
		breathLabel.TextColor3 = if snap.IsHoldingBreath then Colors.Accent else Colors.TextPrimary
	end

	-- Cuisson grenade / Rechargement / Chargeur vide
	if snap.IsCookingGrenade then
		reloadCluster.Visible = true
		reloadTextLabel.Text = "CUISSON GRENADE"
		reloadTextLabel.TextColor3 = Colors.Danger
		reloadAccent.BackgroundColor3 = Colors.Danger
		reloadTrack.Visible = true
		reloadFill.BackgroundColor3 = Colors.Danger
		reloadFill.Size = UDim2.fromScale(snap.GrenadeCookAlpha, 1)
	elseif snap.IsReloading then
		reloadCluster.Visible = true
		reloadTextLabel.Text = "RECHARGEMENT"
		reloadTextLabel.TextColor3 = Colors.Accent
		reloadAccent.BackgroundColor3 = Colors.Accent
		reloadTrack.Visible = true
		reloadFill.BackgroundColor3 = Colors.Accent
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
-- 8. SUIVI SANTÉ DU PERSONNAGE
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
-- 9. HITMARKER SERVEUR, FLASHBANG & BOUCLE LÉGÈRE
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

grenadeFXRemote.OnClientEvent:Connect(function(kind: unknown, position: unknown, radius: unknown)
	if kind ~= "Flash" or typeof(position) ~= "Vector3" then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local maxRad = if typeof(radius) == "number" then radius else 32
	local delta = position - cam.CFrame.Position
	local dist = delta.Magnitude
	if dist > maxRad then
		return
	end

	local facingDot = if dist > 0.1 then cam.CFrame.LookVector:Dot(delta.Unit) else 1
	local angleFactor = if facingDot > 0.1 then 1 else 0.45
	local distFactor = math.clamp(1 - (dist / maxRad) * 0.75, 0.2, 1)
	flashAlpha = math.max(flashAlpha, math.clamp(distFactor * angleFactor * 1.15, 0.25, 1))
end)

-- ============================================================
-- 9B. POPUPS XP & BANNIÈRE DE PROMOTION (LEVEL UP)
-- ============================================================
local xpFeedContainer = Instance.new("Frame")
xpFeedContainer.Name = "XpToastStack"
xpFeedContainer.AnchorPoint = Vector2.new(0.5, 0)
xpFeedContainer.Position = UDim2.fromScale(0.5, 0.74)
xpFeedContainer.Size = UDim2.fromOffset(360, 100)
xpFeedContainer.BackgroundTransparency = 1
xpFeedContainer.ZIndex = 7
xpFeedContainer.Parent = screenGui
FlockoTheme.AttachResponsiveScale(xpFeedContainer)

local xpFeedLayout = Instance.new("UIListLayout")
xpFeedLayout.SortOrder = Enum.SortOrder.LayoutOrder
xpFeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
xpFeedLayout.Padding = UDim.new(0, 3)
xpFeedLayout.Parent = xpFeedContainer

local xpOrderCounter = 0

local function showXpToast(amount: number, reason: string): ()
	if amount <= 0 then
		return
	end
	xpOrderCounter += 1
	local lbl = FlockoTheme.MakeLabel(
		xpFeedContainer,
		string.format("+%d XP  //  %s", amount, reason),
		Fonts.Mono,
		12,
		Colors.Accent,
		Enum.TextXAlignment.Center
	)
	lbl.LayoutOrder = -xpOrderCounter
	lbl.Size = UDim2.fromOffset(350, 18)
	lbl.TextStrokeTransparency = 0.4

	task.delay(2.0, function()
		if lbl.Parent == nil then
			return
		end
		local tween = TweenService:Create(lbl, TweenInfo.new(0.35), { TextTransparency = 1, TextStrokeTransparency = 1 })
		tween:Play()
		tween.Completed:Once(function()
			if lbl.Parent ~= nil then
				lbl:Destroy()
			end
		end)
	end)
end

local function showInfoToast(message: string, color: Color3): ()
	xpOrderCounter += 1
	local lbl = FlockoTheme.MakeLabel(
		xpFeedContainer,
		message,
		Fonts.Mono,
		12,
		color,
		Enum.TextXAlignment.Center
	)
	lbl.LayoutOrder = -xpOrderCounter
	lbl.Size = UDim2.fromOffset(350, 18)
	lbl.TextStrokeTransparency = 0.4

	task.delay(2.0, function()
		if lbl.Parent == nil then
			return
		end
		local tween = TweenService:Create(lbl, TweenInfo.new(0.35), { TextTransparency = 1, TextStrokeTransparency = 1 })
		tween:Play()
		tween.Completed:Once(function()
			if lbl.Parent ~= nil then
				lbl:Destroy()
			end
		end)
	end)
end

grenadeFXRemote.OnClientEvent:Connect(function(kind: unknown)
	if kind == "AmmoPickup" then
		showInfoToast("+MUNITIONS RÉCUPÉRÉES", Colors.HealthOk)
	end
end)

local levelUpBanner = Instance.new("Frame")
levelUpBanner.Name = "LevelUpBanner"
levelUpBanner.AnchorPoint = Vector2.new(0.5, 0)
levelUpBanner.Position = UDim2.new(0.5, 0, 0, 72)
levelUpBanner.Size = UDim2.fromOffset(430, 82)
levelUpBanner.BackgroundColor3 = Colors.BgDark
levelUpBanner.BackgroundTransparency = 0.08
levelUpBanner.BorderSizePixel = 0
levelUpBanner.Visible = false
levelUpBanner.ZIndex = 12
levelUpBanner.Parent = screenGui
FlockoTheme.AttachResponsiveScale(levelUpBanner)
FlockoTheme.AddAccentBar(levelUpBanner, "Top", 3, Colors.Accent)
FlockoTheme.AddBrackets(levelUpBanner, Colors.Accent, 12, 2, 0.1)

local lvlTag = FlockoTheme.MakeLabel(
	levelUpBanner,
	"PROMOTION DE RANG",
	Fonts.Mono,
	11,
	Colors.Accent,
	Enum.TextXAlignment.Center
)
lvlTag.Position = UDim2.fromOffset(0, 8)
lvlTag.Size = UDim2.new(1, 0, 0, 15)

local lvlTitle = FlockoTheme.MakeLabel(
	levelUpBanner,
	"NIVEAU 2 — RECRUE",
	Fonts.Display,
	28,
	Colors.TextPrimary,
	Enum.TextXAlignment.Center
)
lvlTitle.Position = UDim2.fromOffset(0, 24)
lvlTitle.Size = UDim2.new(1, 0, 0, 30)

local lvlUnlockLabel = FlockoTheme.MakeLabel(
	levelUpBanner,
	"",
	Fonts.Mono,
	11,
	Colors.HealthOk,
	Enum.TextXAlignment.Center
)
lvlUnlockLabel.Position = UDim2.fromOffset(10, 56)
lvlUnlockLabel.Size = UDim2.new(1, -20, 0, 18)

local levelBannerToken = 0

local function showLevelUpBanner(event: XpGainEvent): ()
	levelBannerToken += 1
	local token = levelBannerToken

	lvlTitle.Text = string.format("NIVEAU %d  —  %s", event.NewLevel, event.NewRankTitle)
	if #event.UnlockedItems > 0 then
		lvlUnlockLabel.Text = "DÉBLOQUÉ : " .. string.upper(table.concat(event.UnlockedItems, ", "))
	else
		lvlUnlockLabel.Text = "NOUVEAU GRADE ATTEINT"
	end

	levelUpBanner.Visible = true
	AudioManager.Play2D("LevelUp")

	task.delay(4.4, function()
		if token == levelBannerToken then
			levelUpBanner.Visible = false
		end
	end)
end

progressionRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: ProgressionSyncPayload
	local event = payload.Event
	if event ~= nil then
		showXpToast(event.Amount, event.Reason)
		if event.LeveledUp then
			showLevelUpBanner(event)
		end
	end
end)

-- ============================================================
-- 10. BOUCLE LÉGÈRE
-- ============================================================
RunService.RenderStepped:Connect(function(dt: number)
	if hitmarkerAlpha > 0 then
		hitmarkerAlpha = math.max(0, hitmarkerAlpha - dt * 5.6)
		local transparency = 1 - hitmarkerAlpha
		for _, tickItem in hitTicks do
			tickItem.Bar.BackgroundTransparency = transparency
		end
	end

	if flashAlpha > 0 then
		flashAlpha = math.max(0, flashAlpha - dt * 0.34)
		flashOverlay.BackgroundTransparency = 1 - math.clamp(flashAlpha, 0, 1)
	else
		flashOverlay.BackgroundTransparency = 1
	end

	local snap = FPSState.Get()
	local showCombatHud = (snap.MatchPhase == "InProgress" or snap.MatchPhase == "Countdown") and not snap.IsArsenalOpen

	if showCombatHud then
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			updateCompass(cam)
		end

		if snap.IsReloading and snap.ReloadDuration > 0 and not snap.IsCookingGrenade then
			local remaining = math.max(0, snap.ReloadEndTime - os.clock())
			local progress = math.clamp(1 - (remaining / snap.ReloadDuration), 0, 1)
			reloadFill.Size = UDim2.fromScale(progress, 1)
		end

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
