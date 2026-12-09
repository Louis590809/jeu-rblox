--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local AudioManager = require(script.Parent.AudioManager)
local FPSState = require(script.Parent.FPSState)

type CombatFeedbackPayload = WeaponConfig.CombatFeedbackPayload
type Snapshot = FPSState.Snapshot

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local combatFeedbackRemote = remotesFolder:WaitForChild("CombatFeedback") :: RemoteEvent
local grenadeFXRemote = remotesFolder:WaitForChild("GrenadeFX") :: RemoteEvent

local existingGui = playerGui:FindFirstChild("CoD_HUD")
if existingGui ~= nil then
	existingGui:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "CoD_HUD"
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local function addCorner(parent: GuiObject, radiusPx: number): ()
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, transparency: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 1
	stroke.Transparency = transparency
	stroke.Parent = parent
	return stroke
end

-- Vignette rouge lors de dégâts critiques
local lowHealthVignette = Instance.new("Frame")
lowHealthVignette.Name = "LowHealthBorder"
lowHealthVignette.Size = UDim2.fromScale(1, 1)
lowHealthVignette.BackgroundTransparency = 1
lowHealthVignette.Parent = screenGui

local vignetteStroke = Instance.new("UIStroke")
vignetteStroke.Color = Color3.fromRGB(205, 35, 35)
vignetteStroke.Thickness = 14
vignetteStroke.Transparency = 1
vignetteStroke.Parent = lowHealthVignette

-- ==========================================
-- 1. RÉTICULE HIPFIRE (MASQUÉ EN IRON SIGHT)
-- ==========================================
local reticleRoot = Instance.new("Frame")
reticleRoot.Name = "ReticleRoot"
reticleRoot.AnchorPoint = Vector2.new(0.5, 0.5)
reticleRoot.Position = UDim2.fromScale(0.5, 0.5)
reticleRoot.Size = UDim2.fromOffset(120, 120)
reticleRoot.BackgroundTransparency = 1
reticleRoot.Parent = screenGui

local centerDot = Instance.new("Frame")
centerDot.Name = "CenterDot"
centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
centerDot.Position = UDim2.fromScale(0.5, 0.5)
centerDot.Size = UDim2.fromOffset(4, 4)
centerDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
centerDot.BorderSizePixel = 0
centerDot.Parent = reticleRoot
addCorner(centerDot, 4)

local function makeCrosshairBar(name: string, sizeX: number, sizeY: number): Frame
	local bar = Instance.new("Frame")
	bar.Name = name
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Size = UDim2.fromOffset(sizeX, sizeY)
	bar.BackgroundColor3 = Color3.fromRGB(245, 248, 252)
	bar.BorderSizePixel = 0
	bar.Parent = reticleRoot
	addStroke(bar, Color3.fromRGB(15, 15, 18), 0.45)
	return bar
end

local barTop = makeCrosshairBar("Top", 2, 10)
local barBottom = makeCrosshairBar("Bottom", 2, 10)
local barLeft = makeCrosshairBar("Left", 10, 2)
local barRight = makeCrosshairBar("Right", 10, 2)

-- ==========================================
-- 1B. LUNETTE SNIPER MIL-DOT HAUTE PRÉCISION
-- ==========================================
local scopeOverlay = Instance.new("Frame")
scopeOverlay.Name = "SniperScopeOverlay"
scopeOverlay.Size = UDim2.fromScale(1, 1)
scopeOverlay.BackgroundTransparency = 1
scopeOverlay.Visible = false
scopeOverlay.ZIndex = 4
scopeOverlay.Parent = screenGui

local scopeCircle = Instance.new("Frame")
scopeCircle.Name = "ScopeLensCircle"
scopeCircle.AnchorPoint = Vector2.new(0.5, 0.5)
scopeCircle.Position = UDim2.fromScale(0.5, 0.5)
scopeCircle.Size = UDim2.fromScale(0.78, 0.78)
scopeCircle.BackgroundColor3 = Color3.fromRGB(165, 205, 225)
scopeCircle.BackgroundTransparency = 0.94
scopeCircle.BorderSizePixel = 0
scopeCircle.Parent = scopeOverlay

local scopeAspect = Instance.new("UIAspectRatioConstraint")
scopeAspect.AspectRatio = 1
scopeAspect.Parent = scopeCircle

local circleCorner = Instance.new("UICorner")
circleCorner.CornerRadius = UDim.new(0.5, 0)
circleCorner.Parent = scopeCircle

-- Masque noir périphérique épais autour du cercle optique
local outerMaskStroke = Instance.new("UIStroke")
outerMaskStroke.Color = Color3.fromRGB(4, 5, 7)
outerMaskStroke.Thickness = 1100
outerMaskStroke.Transparency = 0
outerMaskStroke.Parent = scopeCircle

local innerBevel = Instance.new("Frame")
innerBevel.Size = UDim2.fromScale(1, 1)
innerBevel.BackgroundTransparency = 1
innerBevel.Parent = scopeCircle
local innerCorner = Instance.new("UICorner")
innerCorner.CornerRadius = UDim.new(0.5, 0)
innerCorner.Parent = innerBevel
local innerStroke = Instance.new("UIStroke")
innerStroke.Color = Color3.fromRGB(22, 26, 32)
innerStroke.Thickness = 6
innerStroke.Parent = innerBevel

-- Lignes fines du réticule Mil-Dot
local hLine = Instance.new("Frame")
hLine.AnchorPoint = Vector2.new(0.5, 0.5)
hLine.Position = UDim2.fromScale(0.5, 0.5)
hLine.Size = UDim2.new(1, 0, 0, 1)
hLine.BackgroundColor3 = Color3.fromRGB(14, 16, 18)
hLine.BorderSizePixel = 0
hLine.Parent = scopeCircle

local vLine = Instance.new("Frame")
vLine.AnchorPoint = Vector2.new(0.5, 0.5)
vLine.Position = UDim2.fromScale(0.5, 0.5)
vLine.Size = UDim2.new(0, 1, 1, 0)
vLine.BackgroundColor3 = Color3.fromRGB(14, 16, 18)
vLine.BorderSizePixel = 0
vLine.Parent = scopeCircle

-- Piliers extérieurs épais
local function makeStadiaPost(anchor: Vector2, pos: UDim2, size: UDim2): ()
	local post = Instance.new("Frame")
	post.AnchorPoint = anchor
	post.Position = pos
	post.Size = size
	post.BackgroundColor3 = Color3.fromRGB(10, 12, 14)
	post.BorderSizePixel = 0
	post.Parent = scopeCircle
end
makeStadiaPost(Vector2.new(0, 0.5), UDim2.fromScale(0, 0.5), UDim2.new(0.24, 0, 0, 5))
makeStadiaPost(Vector2.new(1, 0.5), UDim2.fromScale(1, 0.5), UDim2.new(0.24, 0, 0, 5))
makeStadiaPost(Vector2.new(0.5, 1), UDim2.fromScale(0.5, 1), UDim2.new(0, 5, 0.24, 0))

-- Graduations Mil-Dot
for _, step in { -3, -2, -1, 1, 2, 3 } do
	local offset = step * 0.065
	local hDot = Instance.new("Frame")
	hDot.AnchorPoint = Vector2.new(0.5, 0.5)
	hDot.Position = UDim2.fromScale(0.5 + offset, 0.5)
	hDot.Size = UDim2.fromOffset(4, 4)
	hDot.BackgroundColor3 = Color3.fromRGB(12, 14, 16)
	hDot.BorderSizePixel = 0
	hDot.Parent = scopeCircle
	addCorner(hDot, 4)

	local vDot = Instance.new("Frame")
	vDot.AnchorPoint = Vector2.new(0.5, 0.5)
	vDot.Position = UDim2.fromScale(0.5, 0.5 + offset)
	vDot.Size = UDim2.fromOffset(4, 4)
	vDot.BackgroundColor3 = Color3.fromRGB(12, 14, 16)
	vDot.BorderSizePixel = 0
	vDot.Parent = scopeCircle
	addCorner(vDot, 4)
end

local scopeCenterDot = Instance.new("Frame")
scopeCenterDot.AnchorPoint = Vector2.new(0.5, 0.5)
scopeCenterDot.Position = UDim2.fromScale(0.5, 0.5)
scopeCenterDot.Size = UDim2.fromOffset(4, 4)
scopeCenterDot.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
scopeCenterDot.BorderSizePixel = 0
scopeCenterDot.Parent = scopeCircle
addCorner(scopeCenterDot, 4)

-- Jauge de souffle (Shift)
local breathHolder = Instance.new("Frame")
breathHolder.AnchorPoint = Vector2.new(0.5, 0)
breathHolder.Position = UDim2.fromScale(0.5, 0.86)
breathHolder.Size = UDim2.fromOffset(180, 24)
breathHolder.BackgroundTransparency = 1
breathHolder.Parent = scopeOverlay

local breathLabel = Instance.new("TextLabel")
breathLabel.Size = UDim2.new(1, 0, 0, 14)
breathLabel.BackgroundTransparency = 1
breathLabel.Font = Enum.Font.GothamBold
breathLabel.TextSize = 11
breathLabel.TextColor3 = Color3.fromRGB(215, 224, 236)
breathLabel.Text = "[SHIFT] RETENIR SOUFFLE"
breathLabel.Parent = breathHolder

local breathBg = Instance.new("Frame")
breathBg.Position = UDim2.fromOffset(15, 17)
breathBg.Size = UDim2.new(1, -30, 0, 4)
breathBg.BackgroundColor3 = Color3.fromRGB(38, 42, 48)
breathBg.BorderSizePixel = 0
breathBg.Parent = breathHolder
addCorner(breathBg, 2)

local breathFill = Instance.new("Frame")
breathFill.Size = UDim2.fromScale(1, 1)
breathFill.BackgroundColor3 = Color3.fromRGB(95, 195, 255)
breathFill.BorderSizePixel = 0
breathFill.Parent = breathBg
addCorner(breathFill, 2)

-- ==========================================
-- 2. HITMARKER VISUEL (4 BRANCHES EN X)
-- ==========================================
local hitmarkerRoot = Instance.new("Frame")
hitmarkerRoot.Name = "HitmarkerRoot"
hitmarkerRoot.AnchorPoint = Vector2.new(0.5, 0.5)
hitmarkerRoot.Position = UDim2.fromScale(0.5, 0.5)
hitmarkerRoot.Size = UDim2.fromOffset(44, 44)
hitmarkerRoot.BackgroundTransparency = 1
hitmarkerRoot.ZIndex = 8
hitmarkerRoot.Parent = screenGui

type HitTick = {
	Bar: Frame,
	DirX: number,
	DirY: number,
}

local hitTicks: { HitTick } = {}
local tickDirs = {
	{ X = -1, Y = -1, Rot = 45 },
	{ X = 1, Y = -1, Rot = -45 },
	{ X = -1, Y = 1, Rot = -45 },
	{ X = 1, Y = 1, Rot = 45 },
}

for index, info in tickDirs do
	local tickBar = Instance.new("Frame")
	tickBar.Name = "HitTick_" .. tostring(index)
	tickBar.AnchorPoint = Vector2.new(0.5, 0.5)
	tickBar.Size = UDim2.fromOffset(2, 10)
	tickBar.Rotation = info.Rot
	tickBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	tickBar.BackgroundTransparency = 1
	tickBar.BorderSizePixel = 0
	tickBar.Position = UDim2.new(0.5, info.X * 10, 0.5, info.Y * 10)
	tickBar.Parent = hitmarkerRoot
	table.insert(hitTicks, {
		Bar = tickBar,
		DirX = info.X,
		DirY = info.Y,
	})
end

local hitmarkerAlpha = 0

local function triggerHitmarker(isKill: boolean, isHeadshot: boolean): ()
	local markerColor = if isKill
		then Color3.fromRGB(255, 58, 58)
		elseif isHeadshot then Color3.fromRGB(255, 208, 70)
		else Color3.fromRGB(255, 255, 255)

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

-- ==========================================
-- 3. NOTIFICATIONS D'ÉLIMINATION (KILL BANNER)
-- ==========================================
local killFeedContainer = Instance.new("Frame")
killFeedContainer.Name = "KillFeedContainer"
killFeedContainer.AnchorPoint = Vector2.new(0.5, 0)
killFeedContainer.Position = UDim2.fromScale(0.5, 0.62)
killFeedContainer.Size = UDim2.fromOffset(360, 140)
killFeedContainer.BackgroundTransparency = 1
killFeedContainer.ZIndex = 7
killFeedContainer.Parent = screenGui

local killFeedLayout = Instance.new("UIListLayout")
killFeedLayout.SortOrder = Enum.SortOrder.LayoutOrder
killFeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
killFeedLayout.Padding = UDim.new(0, 6)
killFeedLayout.Parent = killFeedContainer

local killOrderCounter = 0

local function showEliminationBanner(victimName: string, isHeadshot: boolean): ()
	killOrderCounter += 1

	local card = Instance.new("Frame")
	card.Name = "EliminationCard"
	card.LayoutOrder = -killOrderCounter
	card.Size = UDim2.fromOffset(320, 36)
	card.BackgroundColor3 = Color3.fromRGB(16, 18, 22)
	card.BackgroundTransparency = 0.22
	card.BorderSizePixel = 0
	card.Parent = killFeedContainer
	addCorner(card, 6)
	addStroke(card, Color3.fromRGB(235, 65, 65), 0.25)

	local scoreText = if isHeadshot then "+150  HEADSHOT" else "+100  ÉLIMINATION"
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -16, 1, 0)
	title.Position = UDim2.fromOffset(8, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 14
	title.TextColor3 = if isHeadshot then Color3.fromRGB(255, 214, 86) else Color3.fromRGB(245, 247, 250)
	title.Text = string.format("%s  •  %s", scoreText, string.upper(victimName))
	title.Parent = card

	task.delay(2.6, function()
		if card.Parent == nil then
			return
		end
		local fadeCard = TweenService:Create(
			card,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		)
		local fadeLabel = TweenService:Create(
			title,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ TextTransparency = 1 }
		)
		fadeCard:Play()
		fadeLabel:Play()
		fadeCard.Completed:Once(function()
			if card.Parent ~= nil then
				card:Destroy()
			end
		end)
	end)
end

-- ==========================================
-- 4. PANNEAU SANTÉ (BAS GAUCHE)
-- ==========================================
local healthPanel = Instance.new("Frame")
healthPanel.Name = "HealthPanel"
healthPanel.AnchorPoint = Vector2.new(0, 1)
healthPanel.Position = UDim2.new(0, 28, 1, -28)
healthPanel.Size = UDim2.fromOffset(250, 64)
healthPanel.BackgroundColor3 = Color3.fromRGB(14, 16, 20)
healthPanel.BackgroundTransparency = 0.28
healthPanel.BorderSizePixel = 0
healthPanel.ZIndex = 6
healthPanel.Parent = screenGui
addCorner(healthPanel, 8)
addStroke(healthPanel, Color3.fromRGB(255, 255, 255), 0.85)

local healthLabel = Instance.new("TextLabel")
healthLabel.Position = UDim2.fromOffset(14, 8)
healthLabel.Size = UDim2.new(1, -28, 0, 24)
healthLabel.BackgroundTransparency = 1
healthLabel.Font = Enum.Font.GothamBold
healthLabel.TextSize = 18
healthLabel.TextXAlignment = Enum.TextXAlignment.Left
healthLabel.TextColor3 = Color3.fromRGB(240, 244, 248)
healthLabel.Text = "100 HP"
healthLabel.Parent = healthPanel

local healthBarBg = Instance.new("Frame")
healthBarBg.Position = UDim2.fromOffset(14, 40)
healthBarBg.Size = UDim2.new(1, -28, 0, 10)
healthBarBg.BackgroundColor3 = Color3.fromRGB(36, 40, 48)
healthBarBg.BorderSizePixel = 0
healthBarBg.Parent = healthPanel
addCorner(healthBarBg, 5)

local healthBarFill = Instance.new("Frame")
healthBarFill.Size = UDim2.fromScale(1, 1)
healthBarFill.BackgroundColor3 = Color3.fromRGB(78, 224, 150)
healthBarFill.BorderSizePixel = 0
healthBarFill.Parent = healthBarBg
addCorner(healthBarFill, 5)

-- ==========================================
-- 5. PANNEAU MUNITIONS, ARME & GRENADE (BAS DROITE)
-- ==========================================
local ammoPanel = Instance.new("Frame")
ammoPanel.Name = "AmmoPanel"
ammoPanel.AnchorPoint = Vector2.new(1, 1)
ammoPanel.Position = UDim2.new(1, -28, 1, -28)
ammoPanel.Size = UDim2.fromOffset(304, 114)
ammoPanel.BackgroundColor3 = Color3.fromRGB(14, 16, 20)
ammoPanel.BackgroundTransparency = 0.28
ammoPanel.BorderSizePixel = 0
ammoPanel.ZIndex = 6
ammoPanel.Parent = screenGui
addCorner(ammoPanel, 8)
addStroke(ammoPanel, Color3.fromRGB(255, 255, 255), 0.85)

local weaponNameLabel = Instance.new("TextLabel")
weaponNameLabel.Position = UDim2.fromOffset(14, 8)
weaponNameLabel.Size = UDim2.fromOffset(200, 20)
weaponNameLabel.BackgroundTransparency = 1
weaponNameLabel.Font = Enum.Font.GothamBold
weaponNameLabel.TextSize = 14
weaponNameLabel.TextXAlignment = Enum.TextXAlignment.Left
weaponNameLabel.TextColor3 = Color3.fromRGB(205, 212, 222)
weaponNameLabel.Text = "M4A1 TACTICAL"
weaponNameLabel.Parent = ammoPanel

local slotIndicatorLabel = Instance.new("TextLabel")
slotIndicatorLabel.AnchorPoint = Vector2.new(1, 0)
slotIndicatorLabel.Position = UDim2.new(1, -14, 0, 8)
slotIndicatorLabel.Size = UDim2.fromOffset(82, 20)
slotIndicatorLabel.BackgroundTransparency = 1
slotIndicatorLabel.Font = Enum.Font.GothamMedium
slotIndicatorLabel.TextSize = 12
slotIndicatorLabel.TextXAlignment = Enum.TextXAlignment.Right
slotIndicatorLabel.TextColor3 = Color3.fromRGB(150, 160, 175)
slotIndicatorLabel.Text = "[1]  2"
slotIndicatorLabel.Parent = ammoPanel

local magAmmoLabel = Instance.new("TextLabel")
magAmmoLabel.Position = UDim2.fromOffset(14, 30)
magAmmoLabel.Size = UDim2.fromOffset(110, 44)
magAmmoLabel.BackgroundTransparency = 1
magAmmoLabel.Font = Enum.Font.GothamBlack
magAmmoLabel.TextSize = 38
magAmmoLabel.TextXAlignment = Enum.TextXAlignment.Left
magAmmoLabel.TextColor3 = Color3.fromRGB(248, 250, 252)
magAmmoLabel.Text = "30"
magAmmoLabel.Parent = ammoPanel

local reserveAmmoLabel = Instance.new("TextLabel")
reserveAmmoLabel.Position = UDim2.fromOffset(105, 42)
reserveAmmoLabel.Size = UDim2.fromOffset(110, 28)
reserveAmmoLabel.BackgroundTransparency = 1
reserveAmmoLabel.Font = Enum.Font.GothamBold
reserveAmmoLabel.TextSize = 20
reserveAmmoLabel.TextXAlignment = Enum.TextXAlignment.Left
reserveAmmoLabel.TextColor3 = Color3.fromRGB(152, 162, 178)
reserveAmmoLabel.Text = "/ 120"
reserveAmmoLabel.Parent = ammoPanel

local grenadeInfoLabel = Instance.new("TextLabel")
grenadeInfoLabel.Position = UDim2.fromOffset(14, 82)
grenadeInfoLabel.Size = UDim2.new(1, -28, 0, 22)
grenadeInfoLabel.BackgroundTransparency = 1
grenadeInfoLabel.Font = Enum.Font.GothamBold
grenadeInfoLabel.TextSize = 12
grenadeInfoLabel.TextXAlignment = Enum.TextXAlignment.Left
grenadeInfoLabel.TextColor3 = Color3.fromRGB(255, 204, 78)
grenadeInfoLabel.Text = "[G] GRENADE FRAG  x2   •   [M] ARSENAL"
grenadeInfoLabel.Parent = ammoPanel

-- Indicateur central de rechargement & cuisson grenade
local reloadBanner = Instance.new("Frame")
reloadBanner.Name = "ReloadIndicator"
reloadBanner.AnchorPoint = Vector2.new(0.5, 0.5)
reloadBanner.Position = UDim2.fromScale(0.5, 0.57)
reloadBanner.Size = UDim2.fromOffset(210, 34)
reloadBanner.BackgroundColor3 = Color3.fromRGB(14, 16, 20)
reloadBanner.BackgroundTransparency = 0.25
reloadBanner.BorderSizePixel = 0
reloadBanner.Visible = false
reloadBanner.ZIndex = 7
reloadBanner.Parent = screenGui
addCorner(reloadBanner, 6)

local reloadTextLabel = Instance.new("TextLabel")
reloadTextLabel.Position = UDim2.fromOffset(0, 3)
reloadTextLabel.Size = UDim2.new(1, 0, 0, 18)
reloadTextLabel.BackgroundTransparency = 1
reloadTextLabel.Font = Enum.Font.GothamBold
reloadTextLabel.TextSize = 12
reloadTextLabel.TextColor3 = Color3.fromRGB(245, 210, 95)
reloadTextLabel.Text = "RECHARGEMENT..."
reloadTextLabel.Parent = reloadBanner

local reloadProgressBg = Instance.new("Frame")
reloadProgressBg.Position = UDim2.fromOffset(12, 24)
reloadProgressBg.Size = UDim2.new(1, -24, 0, 4)
reloadProgressBg.BackgroundColor3 = Color3.fromRGB(45, 50, 58)
reloadProgressBg.BorderSizePixel = 0
reloadProgressBg.Parent = reloadBanner
addCorner(reloadProgressBg, 2)

local reloadProgressFill = Instance.new("Frame")
reloadProgressFill.Size = UDim2.fromScale(0, 1)
reloadProgressFill.BackgroundColor3 = Color3.fromRGB(245, 210, 95)
reloadProgressFill.BorderSizePixel = 0
reloadProgressFill.Parent = reloadProgressBg
addCorner(reloadProgressFill, 2)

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

local function formatSlots(activeSlot: number): string
	if activeSlot == 1 then
		return "[1]  2"
	end
	return "1  [2]"
end

local function applySnapshotToHUD(snap: Snapshot): ()
	local showCombatHud = (snap.MatchPhase == "InProgress" or snap.MatchPhase == "Countdown")
	reticleRoot.Visible = (snap.MatchPhase == "InProgress") and not snap.IsScopeActive and not snap.IsArsenalOpen
	scopeOverlay.Visible = (snap.MatchPhase == "InProgress") and snap.IsScopeActive and not snap.IsArsenalOpen
	healthPanel.Visible = showCombatHud
	ammoPanel.Visible = showCombatHud
	if not showCombatHud then
		reloadBanner.Visible = false
		vignetteStroke.Transparency = 1
	end

	local stats = WeaponConfig.Weapons[snap.WeaponId]
	local gStats = WeaponConfig.Grenades[snap.GrenadeId]

	weaponNameLabel.Text = string.upper(stats.DisplayName)
	slotIndicatorLabel.Text = formatSlots(snap.EquippedSlot)
	magAmmoLabel.Text = tostring(snap.MagAmmo)
	reserveAmmoLabel.Text = string.format("/ %d", snap.ReserveAmmo)
	grenadeInfoLabel.Text = string.format("[G] %s x%d  •  [M] ARSENAL", string.upper(gStats.DisplayName), snap.GrenadeCount)
	grenadeInfoLabel.TextColor3 = if snap.GrenadeCount > 0
		then Color3.fromRGB(255, 204, 78)
		else Color3.fromRGB(130, 138, 150)

	local lowAmmoThreshold = math.max(1, math.floor(stats.MagazineSize * 0.25))
	if snap.MagAmmo <= lowAmmoThreshold then
		magAmmoLabel.TextColor3 = Color3.fromRGB(245, 78, 78)
	else
		magAmmoLabel.TextColor3 = Color3.fromRGB(248, 250, 252)
	end

	-- Réticule hipfire : s'efface en visée pour laisser la place à l'Iron Sight 3D
	local gapPx = math.clamp(6 + snap.CurrentSpreadDeg * 6.5, 5, 62)
	local barTransparency = math.clamp(snap.AdsAlpha * 1.4, 0, 1)

	barTop.Position = UDim2.new(0.5, 0, 0.5, -gapPx)
	barBottom.Position = UDim2.new(0.5, 0, 0.5, gapPx)
	barLeft.Position = UDim2.new(0.5, -gapPx, 0.5, 0)
	barRight.Position = UDim2.new(0.5, gapPx, 0.5, 0)

	barTop.BackgroundTransparency = barTransparency
	barBottom.BackgroundTransparency = barTransparency
	barLeft.BackgroundTransparency = barTransparency
	barRight.BackgroundTransparency = barTransparency

	-- Le point central artificiel disparaît en visée iron sight afin de viser avec le vrai guidon 3D
	if snap.AdsAlpha > 0.35 then
		centerDot.BackgroundTransparency = math.clamp((snap.AdsAlpha - 0.35) / 0.35, 0.1, 1)
	elseif snap.IsSprinting then
		centerDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		centerDot.BackgroundTransparency = 0.45
	else
		centerDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		centerDot.BackgroundTransparency = 0.12
	end

	-- Mise à jour jauge de souffle lunette sniper
	if snap.IsScopeActive then
		breathFill.Size = UDim2.fromScale(snap.ScopeHoldBreathAlpha, 1)
		breathLabel.Text = if snap.IsHoldingBreath then "SOUFFLE RETENU" else "[SHIFT] RETENIR SOUFFLE"
		breathLabel.TextColor3 = if snap.IsHoldingBreath
			then Color3.fromRGB(110, 225, 255)
			else Color3.fromRGB(215, 224, 236)
	end

	-- Bannière centrale : cuisson grenade ou rechargement
	if not showCombatHud or snap.IsArsenalOpen then
		reloadBanner.Visible = false
	elseif snap.IsCookingGrenade then
		reloadBanner.Visible = true
		reloadTextLabel.Text = "PRÉPARATION GRENADE..."
		reloadTextLabel.TextColor3 = Color3.fromRGB(255, 92, 82)
		reloadProgressBg.Visible = true
		reloadProgressFill.BackgroundColor3 = Color3.fromRGB(255, 92, 82)
		reloadProgressFill.Size = UDim2.fromScale(snap.GrenadeCookAlpha, 1)
	elseif snap.IsReloading then
		reloadBanner.Visible = true
		reloadTextLabel.Text = "RECHARGEMENT..."
		reloadTextLabel.TextColor3 = Color3.fromRGB(245, 210, 95)
		reloadProgressBg.Visible = true
		reloadProgressFill.BackgroundColor3 = Color3.fromRGB(245, 210, 95)
	elseif snap.MagAmmo == 0 and snap.ReserveAmmo > 0 then
		reloadBanner.Visible = true
		reloadTextLabel.Text = "APPUYEZ SUR [R] POUR RECHARGER"
		reloadTextLabel.TextColor3 = Color3.fromRGB(248, 92, 92)
		reloadProgressBg.Visible = false
	else
		reloadBanner.Visible = false
	end
end

FPSState.Subscribe(applySnapshotToHUD)

local healthConnections: { RBXScriptConnection } = {}

local function updateHealthDisplay(health: number, maxHealth: number): ()
	local safeMax = math.max(1, maxHealth)
	local ratio = math.clamp(health / safeMax, 0, 1)
	healthLabel.Text = string.format("%d HP", math.max(0, math.ceil(health)))
	healthBarFill.Size = UDim2.fromScale(ratio, 1)

	if ratio <= 0.3 then
		healthBarFill.BackgroundColor3 = Color3.fromRGB(238, 68, 68)
		vignetteStroke.Transparency = 0.35 + (ratio / 0.3) * 0.5
	elseif ratio <= 0.65 then
		healthBarFill.BackgroundColor3 = Color3.fromRGB(245, 185, 66)
		vignetteStroke.Transparency = 1
	else
		healthBarFill.BackgroundColor3 = Color3.fromRGB(78, 224, 150)
		vignetteStroke.Transparency = 1
	end
end

local function bindCharacterHealth(character: Model): ()
	for _, conn in healthConnections do
		conn:Disconnect()
	end
	table.clear(healthConnections)

	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid ~= nil and humanoid:IsA("Humanoid") then
		updateHealthDisplay(humanoid.Health, humanoid.MaxHealth)
		table.insert(
			healthConnections,
			humanoid.HealthChanged:Connect(function(newHealth: number)
				updateHealthDisplay(newHealth, humanoid.MaxHealth)
			end)
		)
	end
end

localPlayer.CharacterAdded:Connect(bindCharacterHealth)
if localPlayer.Character ~= nil then
	task.spawn(bindCharacterHealth, localPlayer.Character)
end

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
		showEliminationBanner(payload.VictimName, payload.IsHeadshot)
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

RunService.RenderStepped:Connect(function(dt: number)
	if hitmarkerAlpha > 0 then
		hitmarkerAlpha = math.max(0, hitmarkerAlpha - dt * 5.2)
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
	if snap.IsReloading and snap.ReloadDuration > 0 and not snap.IsCookingGrenade then
		local remaining = math.max(0, snap.ReloadEndTime - os.clock())
		local progress = math.clamp(1 - (remaining / snap.ReloadDuration), 0, 1)
		reloadProgressFill.Size = UDim2.fromScale(progress, 1)
	end
end)
