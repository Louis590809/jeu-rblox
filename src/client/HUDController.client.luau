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
local WeaponViewport = require(script.Parent.WeaponViewport)

type CombatFeedbackPayload = WeaponConfig.CombatFeedbackPayload
type ProgressionSyncPayload = ProgressionConfig.ProgressionSyncPayload
type TastyCroustyStatePayload = GameConfig.TastyCroustyStatePayload
type XpGainEvent = ProgressionConfig.XpGainEvent
type Snapshot = FPSState.Snapshot

local Colors = FlockoTheme.Colors
local Fonts = FlockoTheme.Fonts
local upperFR = FlockoTheme.UpperFR

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local combatFeedbackRemote = remotesFolder:WaitForChild("CombatFeedback") :: RemoteEvent
local grenadeFXRemote = remotesFolder:WaitForChild("GrenadeFX") :: RemoteEvent
local progressionRemote = remotesFolder:WaitForChild("ProgressionUpdate") :: RemoteEvent
local tastyUpdateRemote = remotesFolder:WaitForChild("TastyCroustyUpdate") :: RemoteEvent

-- Nettoyage d'un éventuel ancien HUD
for _, oldName in { "CoD_HUD", "FlockoWar_HUD", "FlokoWar_HUD" } do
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

local safeTopY = FlockoTheme.GetTopbarSafeY(8)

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

local outerScopeMask = Instance.new("UIStroke")
outerScopeMask.Color = Color3.fromRGB(8, 10, 14)
outerScopeMask.Thickness = 1100
outerScopeMask.Transparency = 0.04
outerScopeMask.Parent = scopeAperture

local innerBevel = Instance.new("Frame")
innerBevel.Size = UDim2.fromScale(1, 1)
innerBevel.BackgroundTransparency = 1
innerBevel.Parent = scopeAperture
FlockoTheme.AddPillCorner(innerBevel)
FlockoTheme.AddStroke(innerBevel, 5, Color3.fromRGB(20, 24, 30), 0)

FlockoTheme.AddHairline(scopeAperture, UDim2.fromScale(0, 0.5), UDim2.new(1, 0, 0, 1), Color3.fromRGB(10, 12, 16), 0.1)
FlockoTheme.AddHairline(scopeAperture, UDim2.fromScale(0.5, 0), UDim2.new(0, 1, 1, 0), Color3.fromRGB(10, 12, 16), 0.1)

local function makeStadiaPost(anchor: Vector2, pos: UDim2, size: UDim2): ()
	local post = Instance.new("Frame")
	post.AnchorPoint = anchor
	post.Position = pos
	post.Size = size
	post.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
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
		Color3.fromRGB(16, 18, 22),
		0.12
	)
	FlockoTheme.AddHairline(
		scopeAperture,
		UDim2.new(0.5, -5, 0.5 + step, 0),
		UDim2.fromOffset(10, 1),
		Color3.fromRGB(16, 18, 22),
		0.12
	)
end

local scopeCenterDot = Instance.new("Frame")
scopeCenterDot.AnchorPoint = Vector2.new(0.5, 0.5)
scopeCenterDot.Position = UDim2.fromScale(0.5, 0.5)
scopeCenterDot.Size = UDim2.fromOffset(5, 5)
scopeCenterDot.BackgroundColor3 = Colors.Danger
scopeCenterDot.BorderSizePixel = 0
scopeCenterDot.Parent = scopeAperture
FlockoTheme.AddPillCorner(scopeCenterDot)

local opticTag = FlockoTheme.MakeOutlinedLabel(
	scopeAperture,
	"OPTIQUE MIL-DOT // BARRETT .50",
	Fonts.Bold,
	12,
	Colors.Accent,
	Enum.TextXAlignment.Center,
	2
)
opticTag.AnchorPoint = Vector2.new(0.5, 0)
opticTag.Position = UDim2.fromScale(0.5, 0.14)
opticTag.Size = UDim2.fromOffset(260, 18)

local breathHolder = Instance.new("Frame")
breathHolder.AnchorPoint = Vector2.new(0.5, 0)
breathHolder.Position = UDim2.fromScale(0.5, 0.82)
breathHolder.Size = UDim2.fromOffset(210, 28)
breathHolder.BackgroundTransparency = 1
breathHolder.Parent = scopeAperture

local breathLabel = FlockoTheme.MakeOutlinedLabel(
	breathHolder,
	"[SHIFT] RETENIR SOUFFLE",
	Fonts.Bold,
	11,
	Colors.TextOnDark,
	Enum.TextXAlignment.Center,
	2
)
breathLabel.Size = UDim2.new(1, 0, 0, 16)

local breathBg = Instance.new("Frame")
breathBg.Position = UDim2.fromOffset(18, 19)
breathBg.Size = UDim2.new(1, -36, 0, 6)
breathBg.BackgroundColor3 = Colors.SurfaceSoft
breathBg.BorderSizePixel = 0
breathBg.Parent = breathHolder
FlockoTheme.AddPillCorner(breathBg)
FlockoTheme.AddStroke(breathBg, 1.5, Colors.Ink, 0)

local breathFill = Instance.new("Frame")
breathFill.Size = UDim2.fromScale(1, 1)
breathFill.BackgroundColor3 = Colors.Accent
breathFill.BorderSizePixel = 0
breathFill.Parent = breathBg
FlockoTheme.AddPillCorner(breathFill)

-- ============================================================
-- 2. BANDEAU DÉFENSE TASTY CROUSTY (CENTRE-HAUT SOUS TOPBAR ROBLOX)
--    (Zéro boussole : tout le haut-gauche reste 100% libre)
-- ============================================================
local tastyStrip = Instance.new("Frame")
tastyStrip.Name = "TastyCroustyStrip"
tastyStrip.AnchorPoint = Vector2.new(0.5, 0)
tastyStrip.Position = UDim2.new(0.5, 0, 0, safeTopY)
tastyStrip.Size = UDim2.fromOffset(380, 62)
tastyStrip.Visible = false
tastyStrip.ZIndex = 6
tastyStrip.Parent = screenGui
local tastyCard = FlockoTheme.StyleCard(tastyStrip, Colors.SurfaceLight, Colors.SurfaceDepth, 13, 2.5, 4)
FlockoTheme.AttachResponsiveScale(tastyStrip)

local tastyHeaderLbl = FlockoTheme.MakeLabel(
	tastyCard.Face,
	"TASTY CROUSTY  •  1500 PV",
	Fonts.Display,
	17,
	Colors.Ink,
	Enum.TextXAlignment.Center
)
tastyHeaderLbl.Position = UDim2.fromOffset(10, 4)
tastyHeaderLbl.Size = UDim2.new(1, -20, 0, 20)

local tastyHpTrack = Instance.new("Frame")
tastyHpTrack.Position = UDim2.fromOffset(14, 26)
tastyHpTrack.Size = UDim2.new(1, -28, 0, 11)
tastyHpTrack.BackgroundColor3 = Colors.SurfaceSoft
tastyHpTrack.BorderSizePixel = 0
tastyHpTrack.ClipsDescendants = true
tastyHpTrack.Parent = tastyCard.Face
FlockoTheme.AddPillCorner(tastyHpTrack)
FlockoTheme.AddStroke(tastyHpTrack, 2, Colors.Ink, 0)

local tastyHpFill = Instance.new("Frame")
tastyHpFill.Size = UDim2.fromScale(1, 1)
tastyHpFill.BackgroundColor3 = Colors.HealthOk
tastyHpFill.BorderSizePixel = 0
tastyHpFill.Parent = tastyHpTrack
FlockoTheme.AddPillCorner(tastyHpFill)

local tastyMetaLbl = FlockoTheme.MakeLabel(
	tastyCard.Face,
	"BARR 0/3  •  TOUR 0/4  •  +0$/s",
	Fonts.Bold,
	11,
	Colors.InkMuted,
	Enum.TextXAlignment.Center
)
tastyMetaLbl.Position = UDim2.fromOffset(10, 40)
tastyMetaLbl.Size = UDim2.new(1, -20, 0, 15)

local tastyNoticeLbl = FlockoTheme.MakeOutlinedLabel(
	tastyStrip,
	"",
	Fonts.Display,
	15,
	Colors.CoinGold,
	Enum.TextXAlignment.Center,
	2.4
)
tastyNoticeLbl.Position = UDim2.fromOffset(0, 66)
tastyNoticeLbl.Size = UDim2.new(1, 0, 0, 22)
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
	tastyHeaderLbl.Text = string.format("TASTY CROUSTY  •  %d PV", payload.Health)
	TweenService:Create(
		tastyHpFill,
		TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromScale(ratio, 1) }
	):Play()

	if ratio <= 0.30 then
		tastyHpFill.BackgroundColor3 = Colors.Danger
	elseif ratio <= 0.60 then
		tastyHpFill.BackgroundColor3 = Colors.AccentOrange
	else
		tastyHpFill.BackgroundColor3 = Colors.HealthOk
	end

	local tierText = if payload.PlayerWeaponTier > 0
		then string.format("  •  BOOST N%d", payload.PlayerWeaponTier)
		else ""
	tastyMetaLbl.Text = string.format(
		"BARR %d/3  •  TOUR %d/4  •  +%d$/s%s",
		payload.BarricadeLevel,
		payload.TurretCount,
		payload.IncomePerSec,
		tierText
	)

	if payload.Notice ~= nil and payload.Notice ~= "" then
		tastyNoticeToken += 1
		local token = tastyNoticeToken
		tastyNoticeLbl.Text = upperFR(payload.Notice)
		tastyNoticeLbl.TextTransparency = 0
		tastyNoticeLbl.Visible = true
		FlockoTheme.PopScale(tastyNoticeLbl, 1.15, 0.18)
		AudioManager.Play2D("WallBuy")
		task.delay(2.8, function()
			if token == tastyNoticeToken then
				tastyNoticeLbl.Visible = false
			end
		end)
	end
end)

-- ============================================================
-- 3. RÉTICULE HIPFIRE NET & HITMARKER X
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
centerDot.Size = UDim2.fromOffset(4, 4)
centerDot.BackgroundColor3 = Colors.TextOnDark
centerDot.BorderSizePixel = 0
centerDot.Parent = reticleRoot
FlockoTheme.AddPillCorner(centerDot)
FlockoTheme.AddStroke(centerDot, 1.2, Colors.Ink, 0.15)

local function makeCrosshairBar(name: string, sizeX: number, sizeY: number): Frame
	local bar = Instance.new("Frame")
	bar.Name = name
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Size = UDim2.fromOffset(sizeX, sizeY)
	bar.BackgroundColor3 = Colors.TextOnDark
	bar.BorderSizePixel = 0
	bar.Parent = reticleRoot
	FlockoTheme.AddCorner(bar, 2)
	FlockoTheme.AddStroke(bar, 1.4, Colors.Ink, 0.15)
	return bar
end

local barTop = makeCrosshairBar("Top", 3, 11)
local barBottom = makeCrosshairBar("Bottom", 3, 11)
local barLeft = makeCrosshairBar("Left", 11, 3)
local barRight = makeCrosshairBar("Right", 11, 3)

local hitmarkerRoot = Instance.new("Frame")
hitmarkerRoot.Name = "HitmarkerRoot"
hitmarkerRoot.AnchorPoint = Vector2.new(0.5, 0.5)
hitmarkerRoot.Position = UDim2.fromScale(0.5, 0.5)
hitmarkerRoot.Size = UDim2.fromOffset(52, 52)
hitmarkerRoot.BackgroundTransparency = 1
hitmarkerRoot.ZIndex = 6
hitmarkerRoot.Parent = screenGui

type HitTick = {
	Bar: Frame,
	Stroke: UIStroke,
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
	bar.Size = UDim2.fromOffset(3, 12)
	bar.Rotation = spec.Rot
	bar.BackgroundColor3 = Colors.TextOnDark
	bar.BackgroundTransparency = 1
	bar.BorderSizePixel = 0
	bar.Position = UDim2.new(0.5, spec.X * 10, 0.5, spec.Y * 10)
	bar.Parent = hitmarkerRoot
	FlockoTheme.AddCorner(bar, 1)
	local st = FlockoTheme.AddStroke(bar, 1.2, Colors.Ink, 1)
	table.insert(hitTicks, { Bar = bar, Stroke = st, DirX = spec.X, DirY = spec.Y })
end

local hitmarkerAlpha = 0

local function triggerHitmarker(isKill: boolean, isHeadshot: boolean): ()
	local markerColor = if isKill
		then Colors.Danger
		elseif isHeadshot then Colors.Accent
		else Colors.TextOnDark

	local spreadPx = if isKill then 13 else 10
	local lengthPx = if isKill then 14 else 11

	hitmarkerAlpha = 1
	for _, tickItem in hitTicks do
		tickItem.Bar.BackgroundColor3 = markerColor
		tickItem.Bar.Size = UDim2.fromOffset(if isKill then 4 else 3, lengthPx)
		tickItem.Bar.Position = UDim2.new(0.5, tickItem.DirX * spreadPx, 0.5, tickItem.DirY * spreadPx)
		tickItem.Bar.BackgroundTransparency = 0
		tickItem.Stroke.Transparency = 0.2
	end
end

-- ============================================================
-- 4. RECHARGEMENT, CONFIRMATION KILL STYLÉE & SÉRIE (HYPERSHOT)
-- ============================================================
local reloadCluster = Instance.new("Frame")
reloadCluster.Name = "ReloadIndicator"
reloadCluster.AnchorPoint = Vector2.new(0.5, 0.5)
reloadCluster.Position = UDim2.fromScale(0.5, 0.585)
reloadCluster.Size = UDim2.fromOffset(214, 38)
reloadCluster.Visible = false
reloadCluster.ZIndex = 6
reloadCluster.Parent = screenGui
local reloadCard = FlockoTheme.StyleCard(reloadCluster, Colors.SurfaceLight, Colors.SurfaceDepth, 12, 2.5, 3)
FlockoTheme.AttachResponsiveScale(reloadCluster)

local reloadTextLabel = FlockoTheme.MakeLabel(
	reloadCard.Face,
	"RECHARGEMENT",
	Fonts.Bold,
	12,
	Colors.Ink,
	Enum.TextXAlignment.Center
)
reloadTextLabel.Position = UDim2.fromOffset(8, 3)
reloadTextLabel.Size = UDim2.new(1, -16, 0, 16)

local reloadTrack = Instance.new("Frame")
reloadTrack.Position = UDim2.fromOffset(12, 21)
reloadTrack.Size = UDim2.new(1, -24, 0, 8)
reloadTrack.BackgroundColor3 = Colors.SurfaceSoft
reloadTrack.BorderSizePixel = 0
reloadTrack.ClipsDescendants = true
reloadTrack.Parent = reloadCard.Face
FlockoTheme.AddPillCorner(reloadTrack)
FlockoTheme.AddStroke(reloadTrack, 1.5, Colors.Ink, 0)

local reloadFill = Instance.new("Frame")
reloadFill.Size = UDim2.fromScale(0, 1)
reloadFill.BackgroundColor3 = Colors.Accent
reloadFill.BorderSizePixel = 0
reloadFill.Parent = reloadTrack
FlockoTheme.AddPillCorner(reloadFill)

-- Confirmation de kill centrale avec emblème géométrique + série de kills (style Hypershot)
local killBadgeRoot = Instance.new("Frame")
killBadgeRoot.Name = "KillConfirmBadge"
killBadgeRoot.AnchorPoint = Vector2.new(0.5, 0.5)
killBadgeRoot.Position = UDim2.fromScale(0.5, 0.72)
killBadgeRoot.Size = UDim2.fromOffset(300, 118)
killBadgeRoot.BackgroundTransparency = 1
killBadgeRoot.Visible = false
killBadgeRoot.ZIndex = 8
killBadgeRoot.Parent = screenGui
FlockoTheme.AttachResponsiveScale(killBadgeRoot)

local killEmblem = Instance.new("Frame")
killEmblem.Name = "Emblem"
killEmblem.AnchorPoint = Vector2.new(0.5, 0)
killEmblem.Position = UDim2.new(0.5, 0, 0, 4)
killEmblem.Size = UDim2.fromOffset(44, 44)
killEmblem.Rotation = 45
killEmblem.BackgroundColor3 = Colors.Danger
killEmblem.BorderSizePixel = 0
killEmblem.Parent = killBadgeRoot
FlockoTheme.AddCorner(killEmblem, 9)
local killEmblemStroke = FlockoTheme.AddStroke(killEmblem, 3, Colors.Ink, 0)

-- Croix de visée vectorielle centrée dans l'emblème (zéro emoji)
local emblemCrossA = Instance.new("Frame")
emblemCrossA.AnchorPoint = Vector2.new(0.5, 0.5)
emblemCrossA.Position = UDim2.fromScale(0.5, 0.5)
emblemCrossA.Size = UDim2.fromOffset(22, 4)
emblemCrossA.BackgroundColor3 = Colors.TextOnDark
emblemCrossA.BorderSizePixel = 0
emblemCrossA.Parent = killEmblem
FlockoTheme.AddPillCorner(emblemCrossA)

local emblemCrossB = Instance.new("Frame")
emblemCrossB.AnchorPoint = Vector2.new(0.5, 0.5)
emblemCrossB.Position = UDim2.fromScale(0.5, 0.5)
emblemCrossB.Size = UDim2.fromOffset(4, 22)
emblemCrossB.BackgroundColor3 = Colors.TextOnDark
emblemCrossB.BorderSizePixel = 0
emblemCrossB.Parent = killEmblem
FlockoTheme.AddPillCorner(emblemCrossB)

local killMainLbl = FlockoTheme.MakeOutlinedLabel(
	killBadgeRoot,
	"ÉLIMINÉ  +100",
	Fonts.Display,
	24,
	Colors.TextOnDark,
	Enum.TextXAlignment.Center,
	2.8
)
killMainLbl.Position = UDim2.fromOffset(0, 56)
killMainLbl.Size = UDim2.new(1, 0, 0, 26)

local killSubLbl = FlockoTheme.MakeOutlinedLabel(
	killBadgeRoot,
	"JOUEUR",
	Fonts.Bold,
	14,
	Colors.TextOnDarkMuted,
	Enum.TextXAlignment.Center,
	2.2
)
killSubLbl.Position = UDim2.fromOffset(0, 82)
killSubLbl.Size = UDim2.new(1, 0, 0, 18)

local streakPill = Instance.new("Frame")
streakPill.Name = "KillstreakPill"
streakPill.AnchorPoint = Vector2.new(0.5, 0)
streakPill.Position = UDim2.new(0.5, 0, 0, 102)
streakPill.Size = UDim2.fromOffset(132, 24)
streakPill.Visible = false
streakPill.Parent = killBadgeRoot
FlockoTheme.StylePill(streakPill, Colors.Accent, nil, 2.2, Colors.Ink)

local streakPillLbl = FlockoTheme.MakeLabel(
	streakPill,
	"SÉRIE x2",
	Fonts.Display,
	14,
	Colors.Ink,
	Enum.TextXAlignment.Center
)
streakPillLbl.Size = UDim2.fromScale(1, 1)

local localKillStreak = 0
local killConfirmToken = 0

local function showEliminationConfirm(victimName: string, isHeadshot: boolean, damage: number): ()
	localKillStreak += 1
	killConfirmToken += 1
	local token = killConfirmToken

	local badgeColor = if isHeadshot then Colors.Accent else Colors.Danger
	killEmblem.BackgroundColor3 = badgeColor
	killEmblemStroke.Color = Colors.Ink

	killMainLbl.Text = if isHeadshot then "TIR TÊTE  +150" else "ÉLIMINÉ  +100"
	killMainLbl.TextColor3 = if isHeadshot then Colors.AccentBright else Colors.TextOnDark
	killSubLbl.Text = string.format("%s  [-%d]", upperFR(victimName), damage)

	if localKillStreak >= 2 then
		streakPill.Visible = true
		streakPillLbl.Text = string.format("SÉRIE x%d", localKillStreak)
		streakPill.BackgroundColor3 = if localKillStreak >= 5 then Colors.AccentOrange else Colors.Accent
	else
		streakPill.Visible = false
	end

	killBadgeRoot.Visible = true
	FlockoTheme.PopScale(killBadgeRoot, 1.22, 0.22)
	FlockoTheme.PopScale(killEmblem, 1.28, 0.24)

	task.delay(2.2, function()
		if token == killConfirmToken then
			killBadgeRoot.Visible = false
		end
	end)
end

-- ============================================================
-- 5. BAS-GAUCHE : PORTRAIT AVATAR ROBLOX + BARRE DE VIE VERTE
--    (Zéro boîte noire : lecture directe & traînée de dégâts)
-- ============================================================
local healthCluster = Instance.new("Frame")
healthCluster.Name = "HealthCluster"
healthCluster.AnchorPoint = Vector2.new(0, 1)
healthCluster.Position = UDim2.new(0, 24, 1, -22)
healthCluster.Size = UDim2.fromOffset(310, 74)
healthCluster.BackgroundTransparency = 1
healthCluster.BorderSizePixel = 0
healthCluster.Visible = false
healthCluster.ZIndex = 6
healthCluster.Parent = screenGui
FlockoTheme.AttachResponsiveScale(healthCluster)

-- Portrait rond de l'avatar Roblox
local avatarRing = Instance.new("Frame")
avatarRing.Name = "AvatarRing"
avatarRing.AnchorPoint = Vector2.new(0, 1)
avatarRing.Position = UDim2.new(0, 0, 1, 0)
avatarRing.Size = UDim2.fromOffset(64, 64)
avatarRing.BackgroundColor3 = Colors.HealthOk
avatarRing.BorderSizePixel = 0
avatarRing.Parent = healthCluster
FlockoTheme.AddPillCorner(avatarRing)
FlockoTheme.AddStroke(avatarRing, 3, Colors.Ink, 0)

local avatarInner = Instance.new("Frame")
avatarInner.AnchorPoint = Vector2.new(0.5, 0.5)
avatarInner.Position = UDim2.fromScale(0.5, 0.5)
avatarInner.Size = UDim2.new(1, -8, 1, -8)
avatarInner.BackgroundColor3 = Color3.fromRGB(214, 232, 255)
avatarInner.BorderSizePixel = 0
avatarInner.ClipsDescendants = true
avatarInner.Parent = avatarRing
FlockoTheme.AddPillCorner(avatarInner)

local avatarImage = Instance.new("ImageLabel")
avatarImage.Name = "AvatarHeadshot"
avatarImage.Size = UDim2.fromScale(1, 1)
avatarImage.BackgroundTransparency = 1
avatarImage.BorderSizePixel = 0
avatarImage.ScaleType = Enum.ScaleType.Crop
avatarImage.Parent = avatarInner

task.spawn(function()
	local ok, content = pcall(function()
		return Players:GetUserThumbnailAsync(
			localPlayer.UserId,
			Enum.ThumbnailType.HeadShot,
			Enum.ThumbnailSize.Size100x100
		)
	end)
	if ok and typeof(content) == "string" and content ~= "" then
		avatarImage.Image = content
	end
end)

-- Chiffre PV blanc contouré noir + tag PV + badge posture (directement sur la 3D)
local healthNumberLabel = FlockoTheme.MakeOutlinedLabel(
	healthCluster,
	"100",
	Fonts.Display,
	40,
	Colors.TextOnDark,
	Enum.TextXAlignment.Left,
	3.0
)
healthNumberLabel.Position = UDim2.fromOffset(74, 4)
healthNumberLabel.Size = UDim2.fromOffset(82, 40)

local healthUnitLabel = FlockoTheme.MakeOutlinedLabel(
	healthCluster,
	"PV",
	Fonts.Display,
	16,
	Colors.TextOnDarkMuted,
	Enum.TextXAlignment.Left,
	2.2
)
healthUnitLabel.Position = UDim2.fromOffset(152, 22)
healthUnitLabel.Size = UDim2.fromOffset(34, 20)

local posturePill = Instance.new("Frame")
posturePill.Name = "PosturePill"
posturePill.Position = UDim2.fromOffset(190, 18)
posturePill.Size = UDim2.fromOffset(92, 22)
posturePill.Visible = false
posturePill.Parent = healthCluster
FlockoTheme.StylePill(posturePill, Colors.Accent, nil, 2, Colors.Ink)

local postureLabel = FlockoTheme.MakeLabel(
	posturePill,
	"SPRINT",
	Fonts.Bold,
	11,
	Colors.Ink,
	Enum.TextXAlignment.Center
)
postureLabel.Size = UDim2.fromScale(1, 1)

-- Barre de vie arrondie style Hypershot à double couche (traînée blanche sur dégâts)
local healthTrack = Instance.new("Frame")
healthTrack.Name = "HealthTrack"
healthTrack.AnchorPoint = Vector2.new(0, 1)
healthTrack.Position = UDim2.new(0, 74, 1, -4)
healthTrack.Size = UDim2.fromOffset(228, 19)
healthTrack.BackgroundColor3 = Color3.fromRGB(232, 238, 248)
healthTrack.BackgroundTransparency = 0.14
healthTrack.BorderSizePixel = 0
healthTrack.ClipsDescendants = true
healthTrack.Parent = healthCluster
FlockoTheme.AddPillCorner(healthTrack)
FlockoTheme.AddStroke(healthTrack, 2.8, Colors.Ink, 0)

local healthTrailFill = Instance.new("Frame")
healthTrailFill.Name = "DamageTrail"
healthTrailFill.Size = UDim2.fromScale(1, 1)
healthTrailFill.BackgroundColor3 = Color3.fromRGB(255, 242, 168)
healthTrailFill.BorderSizePixel = 0
healthTrailFill.ZIndex = 1
healthTrailFill.Parent = healthTrack
FlockoTheme.AddPillCorner(healthTrailFill)

local healthFill = Instance.new("Frame")
healthFill.Name = "HealthFill"
healthFill.Size = UDim2.fromScale(1, 1)
healthFill.BackgroundColor3 = Colors.HealthOk
healthFill.BorderSizePixel = 0
healthFill.ZIndex = 2
healthFill.Parent = healthTrack
FlockoTheme.AddPillCorner(healthFill)

local healthGloss = Instance.new("Frame")
healthGloss.Position = UDim2.fromOffset(6, 3)
healthGloss.Size = UDim2.new(1, -12, 0, 4)
healthGloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
healthGloss.BackgroundTransparency = 0.55
healthGloss.BorderSizePixel = 0
healthGloss.ZIndex = 3
healthGloss.Parent = healthFill
FlockoTheme.AddPillCorner(healthGloss)

-- ============================================================
-- 6. BAS-DROITE : PILE D'ARMES LUMINEUSE + APERÇUS 3D (IMAGE 06/07)
--    Le slot équipé s'agrandit en carte active avec munitions + 3D ;
--    les autres slots restent empilés en barrettes claires + mini 3D.
-- ============================================================
local weaponStack = Instance.new("Frame")
weaponStack.Name = "WeaponStack"
weaponStack.AnchorPoint = Vector2.new(1, 1)
weaponStack.Position = UDim2.new(1, -24, 1, -20)
weaponStack.Size = UDim2.fromOffset(308, 224)
weaponStack.BackgroundTransparency = 1
weaponStack.Visible = false
weaponStack.ZIndex = 6
weaponStack.Parent = screenGui
FlockoTheme.AttachResponsiveScale(weaponStack)

local weaponStackLayout = Instance.new("UIListLayout")
weaponStackLayout.FillDirection = Enum.FillDirection.Vertical
weaponStackLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
weaponStackLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
weaponStackLayout.SortOrder = Enum.SortOrder.LayoutOrder
weaponStackLayout.Padding = UDim.new(0, 6)
weaponStackLayout.Parent = weaponStack

type WeaponSlotUI = {
	SlotIndex: number,
	Root: Frame,
	Card: FlockoTheme.RobloxCardRefs,
	KeyBadge: Frame,
	KeyLbl: TextLabel,
	NameLbl: TextLabel,
	ModeBadge: Frame,
	ModeLbl: TextLabel,
	AmmoRow: Frame,
	MagLbl: TextLabel,
	ReserveLbl: TextLabel,
	MagTrack: Frame,
	MagFill: Frame,
	ViewportHolder: Frame,
	Viewport: WeaponViewport.ViewportHandle,
	ExtraRightLbl: TextLabel,
	LastModelKey: string,
	IsExpanded: boolean,
}

local ACTIVE_SLOT_H = 98
local COMPACT_SLOT_H = 34
local SLOT_W = 308

local weaponSlots: { WeaponSlotUI } = {}

local function createWeaponSlot(slotIdx: number, keyText: string): WeaponSlotUI
	local root = Instance.new("Frame")
	root.Name = "Slot_" .. keyText
	root.LayoutOrder = slotIdx
	root.Size = UDim2.fromOffset(SLOT_W, COMPACT_SLOT_H)
	root.Parent = weaponStack
	local card = FlockoTheme.StyleCard(root, Colors.SurfaceLight, Colors.SurfaceDepth, 11, 2.5, 4)

	-- Badge de touche jaune vif façon image 06/07
	local keyBadge = Instance.new("Frame")
	keyBadge.Name = "KeyBadge"
	keyBadge.Position = UDim2.fromOffset(8, 5)
	keyBadge.Size = UDim2.fromOffset(22, 22)
	keyBadge.BackgroundColor3 = Colors.Accent
	keyBadge.BorderSizePixel = 0
	keyBadge.Parent = card.Face
	FlockoTheme.AddCorner(keyBadge, 6)
	FlockoTheme.AddStroke(keyBadge, 2, Colors.Ink, 0)

	local keyLbl = FlockoTheme.MakeLabel(keyBadge, keyText, Fonts.Display, 14, Colors.Ink, Enum.TextXAlignment.Center)
	keyLbl.Size = UDim2.fromScale(1, 1)

	local nameLbl = FlockoTheme.MakeLabel(card.Face, "", Fonts.Bold, 13, Colors.Ink)
	nameLbl.Position = UDim2.fromOffset(38, 6)
	nameLbl.Size = UDim2.fromOffset(148, 20)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local modeBadge = Instance.new("Frame")
	modeBadge.Position = UDim2.fromOffset(38, 26)
	modeBadge.Size = UDim2.fromOffset(52, 16)
	modeBadge.Visible = false
	modeBadge.Parent = card.Face
	FlockoTheme.StylePill(modeBadge, Colors.AccentOrange, 6, 1.5, Colors.Ink)

	local modeLbl = FlockoTheme.MakeLabel(modeBadge, "AUTO", Fonts.Bold, 10, Colors.TextOnDark, Enum.TextXAlignment.Center)
	modeLbl.Size = UDim2.fromScale(1, 1)

	-- Zone munitions (visible uniquement quand le slot est actif)
	local ammoRow = Instance.new("Frame")
	ammoRow.Name = "AmmoRow"
	ammoRow.Position = UDim2.fromOffset(12, 42)
	ammoRow.Size = UDim2.fromOffset(152, 38)
	ammoRow.BackgroundTransparency = 1
	ammoRow.Visible = false
	ammoRow.Parent = card.Face

	local magLbl = FlockoTheme.MakeLabel(ammoRow, "30", Fonts.Display, 38, Colors.Ink, Enum.TextXAlignment.Left)
	magLbl.Position = UDim2.fromOffset(0, -1)
	magLbl.Size = UDim2.fromOffset(66, 38)

	local reserveLbl = FlockoTheme.MakeLabel(ammoRow, "/ 120", Fonts.Display, 20, Colors.InkMuted, Enum.TextXAlignment.Left)
	reserveLbl.Position = UDim2.fromOffset(68, 13)
	reserveLbl.Size = UDim2.fromOffset(80, 22)

	-- Petite barre de chargeur en bas de la carte active
	local magTrack = Instance.new("Frame")
	magTrack.Position = UDim2.fromOffset(10, 82)
	magTrack.Size = UDim2.new(1, -20, 0, 7)
	magTrack.BackgroundColor3 = Colors.SurfaceSoft
	magTrack.BorderSizePixel = 0
	magTrack.ClipsDescendants = true
	magTrack.Visible = false
	magTrack.Parent = card.Face
	FlockoTheme.AddPillCorner(magTrack)
	FlockoTheme.AddStroke(magTrack, 1.5, Colors.Ink, 0)

	local magFill = Instance.new("Frame")
	magFill.Size = UDim2.fromScale(1, 1)
	magFill.BackgroundColor3 = Colors.Accent
	magFill.BorderSizePixel = 0
	magFill.Parent = magTrack
	FlockoTheme.AddPillCorner(magFill)

	-- Aperçu 3D réel de l'arme (plus jamais de carré vide !)
	local vpHolder = Instance.new("Frame")
	vpHolder.Name = "WeaponPreviewBox"
	vpHolder.AnchorPoint = Vector2.new(1, 0.5)
	vpHolder.Position = UDim2.new(1, -8, 0.5, 0)
	vpHolder.Size = UDim2.fromOffset(86, 26)
	vpHolder.BackgroundColor3 = Colors.ViewportBg
	vpHolder.BackgroundTransparency = 0.25
	vpHolder.BorderSizePixel = 0
	vpHolder.Parent = card.Face
	FlockoTheme.AddCorner(vpHolder, 7)

	local vpHandle = WeaponViewport.Create(vpHolder, "HudSlotVP_" .. keyText, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

	-- Compteur à droite (ex: x2 pour grenade)
	local extraRightLbl = FlockoTheme.MakeLabel(card.Face, "", Fonts.Display, 14, Colors.AccentOrangeDark, Enum.TextXAlignment.Right)
	extraRightLbl.AnchorPoint = Vector2.new(1, 0.5)
	extraRightLbl.Position = UDim2.new(1, -98, 0.5, 0)
	extraRightLbl.Size = UDim2.fromOffset(40, 20)

	return {
		SlotIndex = slotIdx,
		Root = root,
		Card = card,
		KeyBadge = keyBadge,
		KeyLbl = keyLbl,
		NameLbl = nameLbl,
		ModeBadge = modeBadge,
		ModeLbl = modeLbl,
		AmmoRow = ammoRow,
		MagLbl = magLbl,
		ReserveLbl = reserveLbl,
		MagTrack = magTrack,
		MagFill = magFill,
		ViewportHolder = vpHolder,
		Viewport = vpHandle,
		ExtraRightLbl = extraRightLbl,
		LastModelKey = "",
		IsExpanded = false,
	}
end

weaponSlots[1] = createWeaponSlot(1, "1")
weaponSlots[2] = createWeaponSlot(2, "2")
weaponSlots[3] = createWeaponSlot(3, "3")
weaponSlots[4] = createWeaponSlot(4, "G")

local function setSlotVisualState(slot: WeaponSlotUI, expanded: boolean, highlightColor: Color3?): ()
	if slot.IsExpanded ~= expanded then
		slot.IsExpanded = expanded
		local targetH = if expanded then ACTIVE_SLOT_H else COMPACT_SLOT_H
		TweenService:Create(
			slot.Root,
			TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(SLOT_W, targetH) }
		):Play()
	end

	if expanded then
		slot.Card.Face.BackgroundColor3 = Colors.SurfaceLight
		slot.Root.BackgroundColor3 = highlightColor or Colors.AccentDark
		slot.Card.Stroke.Color = highlightColor or Colors.Accent
		slot.Card.Stroke.Thickness = 3.2
		slot.KeyBadge.Position = UDim2.fromOffset(10, 8)
		slot.KeyBadge.Size = UDim2.fromOffset(26, 26)
		slot.KeyBadge.BackgroundColor3 = highlightColor or Colors.Accent
		slot.NameLbl.Position = UDim2.fromOffset(42, 6)
		slot.NameLbl.Size = UDim2.fromOffset(124, 20)
		slot.NameLbl.TextSize = 15
		slot.NameLbl.TextColor3 = Colors.Ink
		slot.ModeBadge.Visible = true
		slot.AmmoRow.Visible = true
		slot.MagTrack.Visible = true
		slot.ViewportHolder.Position = UDim2.new(1, -10, 0, 42)
		slot.ViewportHolder.Size = UDim2.fromOffset(126, 68)
		slot.ViewportHolder.BackgroundColor3 = Colors.ViewportActiveBg
		slot.ViewportHolder.BackgroundTransparency = 0
	else
		slot.Card.Face.BackgroundColor3 = Colors.SurfaceCream
		slot.Root.BackgroundColor3 = Colors.SurfaceDepth
		slot.Card.Stroke.Color = Colors.Ink
		slot.Card.Stroke.Thickness = 2.2
		slot.KeyBadge.Position = UDim2.fromOffset(8, 4)
		slot.KeyBadge.Size = UDim2.fromOffset(22, 22)
		slot.KeyBadge.BackgroundColor3 = Colors.Accent
		slot.NameLbl.Position = UDim2.fromOffset(38, 5)
		slot.NameLbl.Size = UDim2.fromOffset(132, 20)
		slot.NameLbl.TextSize = 12
		slot.NameLbl.TextColor3 = Colors.InkMuted
		slot.ModeBadge.Visible = false
		slot.AmmoRow.Visible = false
		slot.MagTrack.Visible = false
		slot.ViewportHolder.Position = UDim2.new(1, -8, 0.5, 0)
		slot.ViewportHolder.Size = UDim2.fromOffset(84, 24)
		slot.ViewportHolder.BackgroundColor3 = Colors.ViewportBg
		slot.ViewportHolder.BackgroundTransparency = 0.2
	end
end

local function syncSlotWeaponPreview(slot: WeaponSlotUI, weaponId: WeaponConfig.WeaponId?, skinId: string?): ()
	if weaponId == nil then
		if slot.LastModelKey ~= "EMPTY" then
			slot.LastModelKey = "EMPTY"
			if slot.Viewport.CurrentModel ~= nil then
				slot.Viewport.CurrentModel:Destroy()
				slot.Viewport.CurrentModel = nil
			end
		end
		return
	end
	local resolvedSkin = skinId or "DEFAULT"
	local key = weaponId .. "|" .. resolvedSkin
	if slot.LastModelKey ~= key then
		slot.LastModelKey = key
		WeaponViewport.ShowWeapon(slot.Viewport, weaponId, resolvedSkin)
	end
end

local function syncSlotGrenadePreview(slot: WeaponSlotUI, grenadeId: WeaponConfig.GrenadeId): ()
	local key = "GRENADE|" .. grenadeId
	if slot.LastModelKey ~= key then
		slot.LastModelKey = key
		WeaponViewport.ShowGrenade(slot.Viewport, grenadeId)
	end
end

-- ============================================================
-- 7. MISE À JOUR DE L'ÉTAT FPS -> HUD
-- ============================================================
local lastHealthValue = 100
local damageFlashAlpha = 0
local isLowHealth = false
local isRegenerating = false
local regenHintEndClock = 0
local lastMagAmmoSeen = -1
local lastWeaponSeen = ""
local lastPhaseSeen = ""

local function applySnapshotToHUD(snap: Snapshot): ()
	if snap.MatchPhase ~= lastPhaseSeen then
		if snap.MatchPhase == "Countdown" or snap.MatchPhase == "ModeSelect" then
			localKillStreak = 0
			killBadgeRoot.Visible = false
		end
		lastPhaseSeen = snap.MatchPhase
	end

	local showCombatHud = (snap.MatchPhase == "InProgress" or snap.MatchPhase == "Countdown") and not snap.IsArsenalOpen
	local inProgress = (snap.MatchPhase == "InProgress") and not snap.IsArsenalOpen

	tastyStrip.Visible = showCombatHud and tastyActive
	healthCluster.Visible = showCombatHud
	weaponStack.Visible = showCombatHud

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

	-- Badge posture (affiché seulement quand actif pour un HUD propre)
	if snap.IsSliding then
		posturePill.Visible = true
		posturePill.BackgroundColor3 = Colors.AccentOrange
		postureLabel.Text = "GLISSADE"
		postureLabel.TextColor3 = Colors.TextOnDark
	elseif snap.IsSprinting then
		posturePill.Visible = true
		posturePill.BackgroundColor3 = Colors.Accent
		postureLabel.Text = "SPRINT"
		postureLabel.TextColor3 = Colors.Ink
	elseif isRegenerating then
		posturePill.Visible = true
		posturePill.BackgroundColor3 = Colors.HealthOk
		postureLabel.Text = "RÉGÉN."
		postureLabel.TextColor3 = Colors.TextOnDark
	else
		posturePill.Visible = false
	end

	-- Pile d'armes [1], [2], [3], [G] avec aperçus 3D
	local pStats = if snap.PrimaryId ~= nil then WeaponConfig.Weapons[snap.PrimaryId] else nil
	local sStats = WeaponConfig.Weapons[snap.SecondaryId]
	local mStats = WeaponConfig.Weapons[snap.MeleeId]

	local slotWeaponIds: { WeaponConfig.WeaponId? } = { snap.PrimaryId, snap.SecondaryId, snap.MeleeId }
	local slotStatsList: { WeaponConfig.WeaponStats? } = { pStats, sStats, mStats }

	local isMelee = (stats.Category == "Melee")
	local lowAmmoThreshold = math.max(1, math.floor(stats.MagazineSize * 0.25))
	local isLowAmmo = (not isMelee) and (snap.MagAmmo <= lowAmmoThreshold)
	local activeAccent = if isLowAmmo then Colors.Danger else Colors.Accent

	for idx = 1, 3 do
		local slot = weaponSlots[idx]
		local wId = slotWeaponIds[idx]
		local wSt = slotStatsList[idx]
		local isActiveSlot = (snap.EquippedSlot == idx and wSt ~= nil)

		slot.Root.Visible = (wSt ~= nil)
		if wSt ~= nil then
			local skinId = if wId ~= nil then snap.EquippedSkins[wId] else nil
			syncSlotWeaponPreview(slot, wId, skinId)
			slot.NameLbl.Text = upperFR(wSt.DisplayName)
			setSlotVisualState(slot, isActiveSlot, if isActiveSlot then activeAccent else nil)

			if isActiveSlot then
				local modeText = if isMelee
					then "MÊLÉE"
					elseif wSt.Pellets > 1 then "POMPE"
					elseif wSt.FireMode == "Auto" then "AUTO"
					else "SEMI"
				slot.ModeLbl.Text = modeText
				slot.ModeBadge.BackgroundColor3 = if isMelee then Colors.TeamTaskForce else Colors.AccentOrange

				if isMelee then
					slot.MagLbl.Text = "∞"
					slot.MagLbl.TextColor3 = Colors.TeamTaskForceDark
					slot.ReserveLbl.Text = "RAPIDE"
					slot.MagFill.Size = UDim2.fromScale(1, 1)
					slot.MagFill.BackgroundColor3 = Colors.TeamTaskForce
				else
					slot.MagLbl.Text = tostring(snap.MagAmmo)
					slot.MagLbl.TextColor3 = if isLowAmmo then Colors.Danger else Colors.Ink
					slot.ReserveLbl.Text = "/ " .. tostring(snap.ReserveAmmo)
					local magRatio = math.clamp(snap.MagAmmo / math.max(1, wSt.MagazineSize), 0, 1)
					slot.MagFill.Size = UDim2.fromScale(magRatio, 1)
					slot.MagFill.BackgroundColor3 = if isLowAmmo then Colors.Danger else Colors.Accent

					-- Micro-pop sur les munitions quand on tire
					if snap.WeaponId == lastWeaponSeen and snap.MagAmmo < lastMagAmmoSeen then
						FlockoTheme.PopScale(slot.MagLbl, 1.18, 0.13)
					end
				end
			end
		end
	end

	lastWeaponSeen = snap.WeaponId
	lastMagAmmoSeen = snap.MagAmmo

	-- Slot [G] Grenade
	local grenSlot = weaponSlots[4]
	syncSlotGrenadePreview(grenSlot, snap.GrenadeId)
	grenSlot.NameLbl.Text = upperFR(gStats.DisplayName)
	grenSlot.ExtraRightLbl.Text = "x" .. tostring(snap.GrenadeCount)
	grenSlot.ExtraRightLbl.TextColor3 = if snap.GrenadeCount > 0 then Colors.AccentOrangeDark else Colors.InkSoft
	setSlotVisualState(grenSlot, false, nil)
	if snap.IsCookingGrenade then
		grenSlot.Card.Stroke.Color = Colors.Danger
		grenSlot.Card.Stroke.Thickness = 3
		grenSlot.KeyBadge.BackgroundColor3 = Colors.Danger
	elseif snap.GrenadeCount <= 0 then
		grenSlot.KeyBadge.BackgroundColor3 = Colors.SurfaceSoft
		grenSlot.NameLbl.TextColor3 = Colors.InkSoft
	end

	-- Réticule hipfire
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

	if snap.AdsAlpha > 0.35 then
		centerDot.BackgroundTransparency = math.clamp((snap.AdsAlpha - 0.35) / 0.35, 0.1, 1)
	elseif snap.IsSprinting then
		centerDot.BackgroundColor3 = Colors.TextOnDark
		centerDot.BackgroundTransparency = 0.55
	else
		centerDot.BackgroundColor3 = Colors.TextOnDark
		centerDot.BackgroundTransparency = 0.05
	end

	-- Lunette sniper
	if showSniperOptic then
		opticTag.Text = string.format("OPTIQUE MIL-DOT  •  %s", upperFR(stats.DisplayName))
		breathFill.Size = UDim2.fromScale(snap.ScopeHoldBreathAlpha, 1)
		breathLabel.Text = if snap.IsHoldingBreath then "SOUFFLE RETENU" else "[SHIFT] RETENIR SOUFFLE"
		breathLabel.TextColor3 = if snap.IsHoldingBreath then Colors.Accent else Colors.TextOnDark
	end

	-- Cuisson grenade / Rechargement / Chargeur vide
	if snap.IsCookingGrenade then
		reloadCluster.Visible = true
		reloadTextLabel.Text = "CUISSON GRENADE"
		reloadTextLabel.TextColor3 = Colors.DangerDark
		reloadCard.Stroke.Color = Colors.Danger
		reloadTrack.Visible = true
		reloadFill.BackgroundColor3 = Colors.Danger
		reloadFill.Size = UDim2.fromScale(snap.GrenadeCookAlpha, 1)
	elseif snap.IsReloading then
		reloadCluster.Visible = true
		reloadTextLabel.Text = "RECHARGEMENT..."
		reloadTextLabel.TextColor3 = Colors.Ink
		reloadCard.Stroke.Color = Colors.Ink
		reloadTrack.Visible = true
		reloadFill.BackgroundColor3 = Colors.Accent
	elseif snap.MagAmmo == 0 and snap.ReserveAmmo > 0 and not isMelee then
		reloadCluster.Visible = true
		reloadTextLabel.Text = "CHARGEUR VIDE  [R]"
		reloadTextLabel.TextColor3 = Colors.DangerDark
		reloadCard.Stroke.Color = Colors.Danger
		reloadTrack.Visible = false
	elseif snap.MagAmmo == 0 and snap.ReserveAmmo == 0 and not isMelee then
		reloadCluster.Visible = true
		reloadTextLabel.Text = "SANS MUNITIONS"
		reloadTextLabel.TextColor3 = Colors.DangerDark
		reloadCard.Stroke.Color = Colors.Danger
		reloadTrack.Visible = false
	else
		reloadCluster.Visible = false
	end
end

FPSState.Subscribe(applySnapshotToHUD)

-- ============================================================
-- 8. SUIVI SANTÉ DU PERSONNAGE + TRAÎNÉE BLANCHE DE DÉGÂTS
-- ============================================================
local healthConnections: { RBXScriptConnection } = {}
local trailTween: Tween? = nil

local function updateHealthDisplay(health: number, maxHealth: number, detectDelta: boolean): ()
	local safeMax = math.max(1, maxHealth)
	local clamped = math.clamp(health, 0, safeMax)
	local ratio = clamped / safeMax

	if detectDelta then
		if clamped < lastHealthValue - 0.5 then
			damageFlashAlpha = math.min(1, damageFlashAlpha + 0.75)
			isRegenerating = false
			FlockoTheme.PopScale(healthNumberLabel, 1.18, 0.16)
			if trailTween ~= nil then
				trailTween:Cancel()
			end
			trailTween = TweenService:Create(
				healthTrailFill,
				TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.12),
				{ Size = UDim2.fromScale(ratio, 1) }
			)
			if trailTween ~= nil then
				trailTween:Play()
			end
		elseif clamped > lastHealthValue + 0.2 and clamped < safeMax then
			isRegenerating = true
			regenHintEndClock = os.clock() + 0.65
			healthTrailFill.Size = UDim2.fromScale(ratio, 1)
		end
	else
		healthTrailFill.Size = UDim2.fromScale(ratio, 1)
	end
	lastHealthValue = clamped

	healthNumberLabel.Text = tostring(math.ceil(clamped))
	TweenService:Create(
		healthFill,
		TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromScale(ratio, 1) }
	):Play()

	local stateColor: Color3
	if ratio <= 0.30 then
		stateColor = Colors.Danger
		isLowHealth = true
	elseif ratio <= 0.60 then
		stateColor = Colors.HealthWarn
		isLowHealth = false
	else
		stateColor = Colors.HealthOk
		isLowHealth = false
	end

	healthFill.BackgroundColor3 = stateColor
	avatarRing.BackgroundColor3 = stateColor
	healthNumberLabel.TextColor3 = if isLowHealth then Colors.Danger else Colors.TextOnDark
end

local function bindCharacterHealth(character: Model): ()
	for _, conn in healthConnections do
		conn:Disconnect()
	end
	table.clear(healthConnections)

	damageFlashAlpha = 0
	isRegenerating = false
	localKillStreak = 0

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
-- 9. HITMARKER SERVEUR, FLASHBANG & POPUPS XP / LEVEL UP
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

local xpFeedContainer = Instance.new("Frame")
xpFeedContainer.Name = "XpToastStack"
xpFeedContainer.AnchorPoint = Vector2.new(0.5, 0)
xpFeedContainer.Position = UDim2.fromScale(0.5, 0.84)
xpFeedContainer.Size = UDim2.fromOffset(360, 80)
xpFeedContainer.BackgroundTransparency = 1
xpFeedContainer.ZIndex = 7
xpFeedContainer.Parent = screenGui
FlockoTheme.AttachResponsiveScale(xpFeedContainer)

local xpFeedLayout = Instance.new("UIListLayout")
xpFeedLayout.SortOrder = Enum.SortOrder.LayoutOrder
xpFeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
xpFeedLayout.Padding = UDim.new(0, 2)
xpFeedLayout.Parent = xpFeedContainer

local xpOrderCounter = 0

local function spawnFloatingToast(text: string, color: Color3): ()
	xpOrderCounter += 1
	local lbl = FlockoTheme.MakeOutlinedLabel(xpFeedContainer, text, Fonts.Display, 16, color, Enum.TextXAlignment.Center, 2.2)
	lbl.LayoutOrder = -xpOrderCounter
	lbl.Size = UDim2.fromOffset(340, 22)
	FlockoTheme.PopScale(lbl, 1.16, 0.16)

	task.delay(1.8, function()
		if lbl.Parent == nil then
			return
		end
		local stroke = lbl:FindFirstChildOfClass("UIStroke")
		local tween = TweenService:Create(lbl, TweenInfo.new(0.32), { TextTransparency = 1 })
		if stroke ~= nil then
			TweenService:Create(stroke, TweenInfo.new(0.32), { Transparency = 1 }):Play()
		end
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
		spawnFloatingToast("+MUNITIONS RÉCUPÉRÉES", Colors.HealthOk)
	end
end)

-- Bannière Promotion (lumineuse dorée, placée sous la topbar Roblox)
local levelUpBanner = Instance.new("Frame")
levelUpBanner.Name = "LevelUpBanner"
levelUpBanner.AnchorPoint = Vector2.new(0.5, 0)
levelUpBanner.Position = UDim2.new(0.5, 0, 0, safeTopY + 6)
levelUpBanner.Size = UDim2.fromOffset(420, 86)
levelUpBanner.Visible = false
levelUpBanner.ZIndex = 12
levelUpBanner.Parent = screenGui
local lvlCard = FlockoTheme.StyleCard(levelUpBanner, Colors.SurfaceLight, Colors.AccentDark, 14, 3, 5)
lvlCard.Stroke.Color = Colors.Accent
FlockoTheme.AttachResponsiveScale(levelUpBanner)

local lvlTagPill = Instance.new("Frame")
lvlTagPill.AnchorPoint = Vector2.new(0.5, 0)
lvlTagPill.Position = UDim2.new(0.5, 0, 0, 8)
lvlTagPill.Size = UDim2.fromOffset(160, 20)
lvlTagPill.Parent = lvlCard.Face
FlockoTheme.StylePill(lvlTagPill, Colors.Accent, nil, 1.8, Colors.Ink)

local lvlTag = FlockoTheme.MakeLabel(lvlTagPill, "NOUVEAU NIVEAU !", Fonts.Bold, 11, Colors.Ink, Enum.TextXAlignment.Center)
lvlTag.Size = UDim2.fromScale(1, 1)

local lvlTitle = FlockoTheme.MakeLabel(
	lvlCard.Face,
	"NIVEAU 2  •  RECRUE",
	Fonts.Display,
	26,
	Colors.Ink,
	Enum.TextXAlignment.Center
)
lvlTitle.Position = UDim2.fromOffset(10, 30)
lvlTitle.Size = UDim2.new(1, -20, 0, 28)

local lvlUnlockLabel = FlockoTheme.MakeLabel(
	lvlCard.Face,
	"",
	Fonts.Bold,
	12,
	Colors.PlayGreenDark,
	Enum.TextXAlignment.Center
)
lvlUnlockLabel.Position = UDim2.fromOffset(10, 58)
lvlUnlockLabel.Size = UDim2.new(1, -20, 0, 18)

local levelBannerToken = 0

local function showLevelUpBanner(event: XpGainEvent): ()
	levelBannerToken += 1
	local token = levelBannerToken

	lvlTitle.Text = string.format("NIVEAU %d  •  %s", event.NewLevel, upperFR(event.NewRankTitle))
	if #event.UnlockedItems > 0 then
		lvlUnlockLabel.Text = "DÉBLOQUÉ : " .. upperFR(table.concat(event.UnlockedItems, ", "))
	else
		lvlUnlockLabel.Text = "NOUVEAU GRADE ATTEINT"
	end

	levelUpBanner.Visible = true
	FlockoTheme.PopScale(levelUpBanner, 1.12, 0.24)
	AudioManager.Play2D("LevelUp")

	task.delay(4.2, function()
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
		if event.Amount > 0 then
			spawnFloatingToast(string.format("+%d XP  •  %s", event.Amount, upperFR(event.Reason)), Colors.AccentBright)
		end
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
			tickItem.Stroke.Transparency = math.min(1, transparency + 0.2)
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
			if not snap.IsSliding and not snap.IsSprinting then
				posturePill.Visible = false
			end
		end

		local critPulse = if isLowHealth then (0.35 + 0.18 * math.sin(os.clock() * 6.5)) else 0
		local combinedAlpha = math.max(damageFlashAlpha * 0.65, critPulse)
		damageStroke.Transparency = if combinedAlpha > 0.01 then (1 - combinedAlpha) else 1
	else
		damageStroke.Transparency = 1
	end
end)
