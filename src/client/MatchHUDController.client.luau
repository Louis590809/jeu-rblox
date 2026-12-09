--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

-- Remplace la liste des joueurs, la barre de vie et le sac Roblox natifs par le HUD FLOCKO WAR
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local AudioManager = require(script.Parent.AudioManager)
local FlockoTheme = require(script.Parent.FlockoTheme)

type GameMode = GameConfig.GameMode
type BotDifficulty = GameConfig.BotDifficulty
type MatchPhase = GameConfig.MatchPhase
type TeamId = GameConfig.TeamId
type MatchStatePayload = GameConfig.MatchStatePayload
type ScoreboardEntry = GameConfig.ScoreboardEntry
type KillFeedPayload = GameConfig.KillFeedPayload

local Colors = FlockoTheme.Colors
local Fonts = FlockoTheme.Fonts

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local matchStateRemote = remotesFolder:WaitForChild("MatchStateUpdate") :: RemoteEvent
local scoreboardRemote = remotesFolder:WaitForChild("ScoreboardUpdate") :: RemoteEvent
local killFeedRemote = remotesFolder:WaitForChild("KillFeedUpdate") :: RemoteEvent
local startMatchRemote = remotesFolder:WaitForChild("StartMatchRequest") :: RemoteEvent

for _, oldName in { "CoD_MatchHUD", "FlockoWar_MatchHUD" } do
	local existing = playerGui:FindFirstChild(oldName)
	if existing ~= nil then
		existing:Destroy()
	end
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "FlockoWar_MatchHUD"
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 10
screenGui.Parent = playerGui

-- État local UI
local selectedMode: GameMode = "TDM"
local selectedCombatants: number = 10
local selectedDifficulty: BotDifficulty = "Regular"
local isTabHeld = false
local currentPhase: MatchPhase = "ModeSelect"
local lastCountdownSeen = -1
local latestMatchState: MatchStatePayload? = nil
local latestScoreboard: { ScoreboardEntry } = {}
local scoreboardDirty = true
local orbitAngle = 0
local lastPingUpdateClock = 0

local function getLocalTeam(): TeamId
	local attr = localPlayer:GetAttribute("MatchTeam")
	if attr == "TaskForce" or attr == "OpFor" or attr == "FFA" then
		return attr
	end
	return "TaskForce"
end

local function getTeamAccent(teamId: TeamId): Color3
	if teamId == "TaskForce" then
		return Colors.TeamTaskForce
	elseif teamId == "OpFor" then
		return Colors.TeamOpFor
	end
	return Colors.TeamFFA
end

local function formatClock(seconds: number): string
	local clamped = math.max(0, math.floor(seconds))
	local mins = math.floor(clamped / 60)
	local secs = clamped % 60
	return string.format("%02d:%02d", mins, secs)
end

-- ============================================================
-- 1. LOBBY ASYMÉTRIQUE FLOCKO WAR (PRÉ-PARTIE)
-- ============================================================
local lobbyOverlay = Instance.new("Frame")
lobbyOverlay.Name = "LobbyOverlay"
lobbyOverlay.Size = UDim2.fromScale(1, 1)
lobbyOverlay.BackgroundColor3 = Color3.fromRGB(9, 11, 9)
lobbyOverlay.BackgroundTransparency = 0.15
lobbyOverlay.BorderSizePixel = 0
lobbyOverlay.Parent = screenGui

-- Dégradé latéral : sombre à gauche sous le briefing, ouvert à droite sur l'arène 3D
local lobbyBgGrad = Instance.new("UIGradient")
lobbyBgGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.12),
	NumberSequenceKeypoint.new(0.45, 0.35),
	NumberSequenceKeypoint.new(0.75, 0.78),
	NumberSequenceKeypoint.new(1, 0.92),
})
lobbyBgGrad.Parent = lobbyOverlay

local lobbyPanel = Instance.new("Frame")
lobbyPanel.Name = "BriefingPanel"
lobbyPanel.AnchorPoint = Vector2.new(0, 0.5)
lobbyPanel.Position = UDim2.new(0, 46, 0.5, 0)
lobbyPanel.Size = UDim2.fromOffset(476, 548)
lobbyPanel.BackgroundColor3 = Colors.BgDark
lobbyPanel.BackgroundTransparency = 0.08
lobbyPanel.BorderSizePixel = 0
lobbyPanel.Parent = lobbyOverlay
FlockoTheme.AttachResponsiveScale(lobbyPanel)
FlockoTheme.AddAccentBar(lobbyPanel, "Left", 4, Colors.Accent)
FlockoTheme.AddBrackets(lobbyPanel, Colors.BorderStrong, 12, 1, 0.25)

-- En-tête FLOCKO WAR
local brandTag = FlockoTheme.MakeLabel(lobbyPanel, "SALON TACTIQUE // ARÈNE PRIVÉE", Fonts.Mono, 11, Colors.Accent)
brandTag.Position = UDim2.fromOffset(24, 18)
brandTag.Size = UDim2.new(1, -48, 0, 16)

local brandTitle = FlockoTheme.MakeLabel(lobbyPanel, FlockoTheme.GameTitle, Fonts.Display, 46, Colors.TextPrimary)
brandTitle.Position = UDim2.fromOffset(24, 34)
brandTitle.Size = UDim2.new(1, -48, 0, 46)

FlockoTheme.AddHairline(lobbyPanel, UDim2.fromOffset(24, 88), UDim2.new(1, -48, 0, 1), Colors.BorderStrong, 0.2)

-- Section Mode de jeu
local modeSecLbl = FlockoTheme.MakeLabel(lobbyPanel, "01 / MODE D'ENGAGEMENT", Fonts.Mono, 11, Colors.TextSecondary)
modeSecLbl.Position = UDim2.fromOffset(24, 102)
modeSecLbl.Size = UDim2.new(1, -48, 0, 16)

type ModeButtonRef = {
	Btn: TextButton,
	Bar: Frame,
	Tag: TextLabel,
	Title: TextLabel,
}
local modeButtons: { [string]: ModeButtonRef } = {}

local refreshLobbyVisuals: () -> ()

local function createModeOption(modeId: GameMode, posY: number): ()
	local def = GameConfig.Modes[modeId]
	local btn = Instance.new("TextButton")
	btn.Name = "Mode_" .. modeId
	btn.Position = UDim2.fromOffset(24, posY)
	btn.Size = UDim2.new(1, -48, 0, 64)
	btn.BackgroundColor3 = Colors.BgPanel
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.BorderSizePixel = 0
	btn.Parent = lobbyPanel

	local bar = FlockoTheme.AddAccentBar(btn, "Left", 3, Colors.Border)
	FlockoTheme.AddHairline(btn, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.Border, 0.35)

	local tag = FlockoTheme.MakeLabel(btn, def.ShortName, Fonts.Mono, 11, Colors.Accent)
	tag.Position = UDim2.fromOffset(14, 8)
	tag.Size = UDim2.fromOffset(60, 14)

	local limitLbl = FlockoTheme.MakeLabel(
		btn,
		string.format("%d ÉLIM. / %d MIN", def.ScoreLimit, math.floor(def.DurationSeconds / 60)),
		Fonts.Mono,
		10,
		Colors.TextMuted,
		Enum.TextXAlignment.Right
	)
	limitLbl.Position = UDim2.new(1, -154, 0, 8)
	limitLbl.Size = UDim2.fromOffset(140, 14)

	local title = FlockoTheme.MakeLabel(btn, string.upper(def.DisplayName), Fonts.Display, 20, Colors.TextPrimary)
	title.Position = UDim2.fromOffset(14, 22)
	title.Size = UDim2.new(1, -28, 0, 22)

	local desc = FlockoTheme.MakeLabel(btn, def.Description, Fonts.Mono, 10, Colors.TextSecondary)
	desc.Position = UDim2.fromOffset(14, 44)
	desc.Size = UDim2.new(1, -28, 0, 14)

	modeButtons[modeId] = { Btn = btn, Bar = bar, Tag = tag, Title = title }

	btn.MouseButton1Click:Connect(function()
		selectedMode = modeId
		selectedCombatants = def.DefaultCombatants
		AudioManager.Play2D("Equip")
		refreshLobbyVisuals()
	end)
end

createModeOption("TDM", 124)
createModeOption("FFA", 196)

-- Section Effectif
local countSecLbl = FlockoTheme.MakeLabel(lobbyPanel, "02 / EFFECTIF ARÈNE (JOUEURS + BOTS)", Fonts.Mono, 11, Colors.TextSecondary)
countSecLbl.Position = UDim2.fromOffset(24, 276)
countSecLbl.Size = UDim2.new(1, -48, 0, 16)

type ChoiceButtonRef = {
	Btn: TextButton,
	Bar: Frame,
}
local countButtons: { [number]: ChoiceButtonRef } = {}

local totalOptions = #GameConfig.CombatantOptions
local countGap = 8
local countWidth = math.floor((428 - countGap * (totalOptions - 1)) / totalOptions)

for idx, countVal in GameConfig.CombatantOptions do
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.fromOffset(24 + (idx - 1) * (countWidth + countGap), 298)
	btn.Size = UDim2.fromOffset(countWidth, 38)
	btn.BackgroundColor3 = Colors.BgPanel
	btn.Font = Fonts.Display
	btn.TextSize = 20
	btn.TextColor3 = Colors.TextPrimary
	btn.Text = tostring(countVal)
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Parent = lobbyPanel

	local bar = FlockoTheme.AddAccentBar(btn, "Bottom", 2, Colors.Border)
	countButtons[countVal] = { Btn = btn, Bar = bar }

	btn.MouseButton1Click:Connect(function()
		selectedCombatants = countVal
		AudioManager.Play2D("Equip")
		refreshLobbyVisuals()
	end)
end

-- Section Difficulté Bots
local diffSecLbl = FlockoTheme.MakeLabel(lobbyPanel, "03 / NIVEAU DES BOTS", Fonts.Mono, 11, Colors.TextSecondary)
diffSecLbl.Position = UDim2.fromOffset(24, 352)
diffSecLbl.Size = UDim2.new(1, -48, 0, 16)

local diffOrder: { BotDifficulty } = { "Recruit", "Regular", "Veteran" }
local diffButtons: { [string]: ChoiceButtonRef } = {}
local diffGap = 8
local diffWidth = math.floor((428 - diffGap * 2) / 3)

for idx, diffId in diffOrder do
	local def = GameConfig.Difficulties[diffId]
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.fromOffset(24 + (idx - 1) * (diffWidth + diffGap), 374)
	btn.Size = UDim2.fromOffset(diffWidth, 38)
	btn.BackgroundColor3 = Colors.BgPanel
	btn.Font = Fonts.Mono
	btn.TextSize = 12
	btn.TextColor3 = Colors.TextPrimary
	btn.Text = string.upper(def.DisplayName)
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Parent = lobbyPanel

	local bar = FlockoTheme.AddAccentBar(btn, "Bottom", 2, Colors.Border)
	diffButtons[diffId] = { Btn = btn, Bar = bar }

	btn.MouseButton1Click:Connect(function()
		selectedDifficulty = diffId
		AudioManager.Play2D("Equip")
		refreshLobbyVisuals()
	end)
end

-- Contrôles rapides dans le briefing
FlockoTheme.AddHairline(lobbyPanel, UDim2.fromOffset(24, 428), UDim2.new(1, -48, 0, 1), Colors.Border, 0.35)
local controlsNote = FlockoTheme.MakeLabel(
	lobbyPanel,
	"SHIFT SPRINT  |  C/CTRL GLISSADE  |  1-3 ARMES  |  R RECHARGER  |  TAB SCORES",
	Fonts.Mono,
	10,
	Colors.TextMuted,
	Enum.TextXAlignment.Center
)
controlsNote.Position = UDim2.fromOffset(18, 438)
controlsNote.Size = UDim2.new(1, -36, 0, 16)

-- Bouton Déployer (accent ocre ambré + texte charbon fort contraste)
local launchBtn = Instance.new("TextButton")
launchBtn.Name = "LaunchMatchButton"
launchBtn.Position = UDim2.fromOffset(24, 468)
launchBtn.Size = UDim2.new(1, -48, 0, 54)
launchBtn.BackgroundColor3 = Colors.Accent
launchBtn.Font = Fonts.Display
launchBtn.TextSize = 24
launchBtn.TextColor3 = Colors.BgDark
launchBtn.Text = "DÉPLOYER SUR LA ZONE"
launchBtn.AutoButtonColor = false
launchBtn.BorderSizePixel = 0
launchBtn.Parent = lobbyPanel

launchBtn.MouseEnter:Connect(function()
	launchBtn.BackgroundColor3 = Color3.fromRGB(242, 184, 72)
end)
launchBtn.MouseLeave:Connect(function()
	launchBtn.BackgroundColor3 = Colors.Accent
end)

launchBtn.MouseButton1Click:Connect(function()
	AudioManager.Play2D("MatchStart")
	startMatchRemote:FireServer({
		Mode = selectedMode,
		TotalCombatants = selectedCombatants,
		Difficulty = selectedDifficulty,
	})
end)

refreshLobbyVisuals = function(): ()
	for modeId, item in modeButtons do
		local active = (selectedMode == modeId)
		item.Btn.BackgroundColor3 = if active then Colors.BgElevated else Colors.BgPanel
		item.Bar.BackgroundColor3 = if active then Colors.Accent else Colors.Border
		item.Title.TextColor3 = if active then Colors.TextPrimary else Colors.TextSecondary
		item.Tag.TextColor3 = if active then Colors.Accent else Colors.TextMuted
	end

	for countVal, item in countButtons do
		local active = (selectedCombatants == countVal)
		item.Btn.BackgroundColor3 = if active then Colors.BgElevated else Colors.BgPanel
		item.Btn.TextColor3 = if active then Colors.Accent else Colors.TextSecondary
		item.Bar.BackgroundColor3 = if active then Colors.Accent else Colors.Border
	end

	for diffId, item in diffButtons do
		local active = (selectedDifficulty == diffId)
		item.Btn.BackgroundColor3 = if active then Colors.BgElevated else Colors.BgPanel
		item.Btn.TextColor3 = if active then Colors.Accent else Colors.TextSecondary
		item.Bar.BackgroundColor3 = if active then Colors.Accent else Colors.Border
	end
end

refreshLobbyVisuals()

-- ============================================================
-- 2. COMPTE À REBOURS (COUNTDOWN)
-- ============================================================
local countdownBanner = Instance.new("Frame")
countdownBanner.Name = "CountdownBanner"
countdownBanner.AnchorPoint = Vector2.new(0.5, 0.5)
countdownBanner.Position = UDim2.fromScale(0.5, 0.34)
countdownBanner.Size = UDim2.fromOffset(390, 118)
countdownBanner.BackgroundColor3 = Colors.BgDark
countdownBanner.BackgroundTransparency = 0.16
countdownBanner.BorderSizePixel = 0
countdownBanner.Visible = false
countdownBanner.Parent = screenGui
FlockoTheme.AttachResponsiveScale(countdownBanner)
FlockoTheme.AddBrackets(countdownBanner, Colors.Accent, 12, 2, 0.1)

local countdownTag = FlockoTheme.MakeLabel(
	countdownBanner,
	"FLOCKO WAR // DÉPLOIEMENT",
	Fonts.Mono,
	11,
	Colors.Accent,
	Enum.TextXAlignment.Center
)
countdownTag.Position = UDim2.fromOffset(0, 10)
countdownTag.Size = UDim2.new(1, 0, 0, 16)

local countdownModeLabel = FlockoTheme.MakeLabel(
	countdownBanner,
	"MATCH À MORT PAR ÉQUIPE",
	Fonts.Display,
	20,
	Colors.TextPrimary,
	Enum.TextXAlignment.Center
)
countdownModeLabel.Position = UDim2.fromOffset(0, 26)
countdownModeLabel.Size = UDim2.new(1, 0, 0, 22)

local countdownNumberLabel = FlockoTheme.MakeLabel(
	countdownBanner,
	"3",
	Fonts.Display,
	58,
	Colors.TextPrimary,
	Enum.TextXAlignment.Center
)
countdownNumberLabel.Position = UDim2.fromOffset(0, 48)
countdownNumberLabel.Size = UDim2.new(1, 0, 0, 62)

-- ============================================================
-- 3. SCOREBAR TACTIQUE FLOCKO WAR (HAUT GAUCHE)
-- ============================================================
local scoreBar = Instance.new("Frame")
scoreBar.Name = "FlockoScoreBar"
scoreBar.Position = UDim2.fromOffset(26, 20)
scoreBar.Size = UDim2.fromOffset(296, 86)
scoreBar.BackgroundColor3 = Colors.BgDark
scoreBar.BackgroundTransparency = 0.22
scoreBar.BorderSizePixel = 0
scoreBar.Visible = false
scoreBar.Parent = screenGui
FlockoTheme.AttachResponsiveScale(scoreBar)
FlockoTheme.AddFadeGradient(scoreBar, "LeftToRight")

local scoreBarAccent = FlockoTheme.AddAccentBar(scoreBar, "Left", 3, Colors.TeamTaskForce)
FlockoTheme.AddHairline(scoreBar, UDim2.fromOffset(0, 0), UDim2.fromOffset(180, 1), Colors.BorderStrong, 0.35)

local topRowMode = FlockoTheme.MakeLabel(scoreBar, "FLOCKO WAR // MME", Fonts.Mono, 10, Colors.Accent)
topRowMode.Position = UDim2.fromOffset(12, 5)
topRowMode.Size = UDim2.fromOffset(188, 15)

local timerLabel = FlockoTheme.MakeLabel(scoreBar, "05:00", Fonts.Mono, 14, Colors.TextPrimary, Enum.TextXAlignment.Right)
timerLabel.Position = UDim2.new(1, -84, 0, 3)
timerLabel.Size = UDim2.fromOffset(72, 18)

FlockoTheme.AddHairline(scoreBar, UDim2.fromOffset(12, 22), UDim2.new(1, -24, 0, 1), Colors.Border, 0.35)

-- Ligne Allié / Joueur
local allyRowLabel = FlockoTheme.MakeLabel(scoreBar, "TF141", Fonts.Mono, 11, Colors.TeamTaskForce)
allyRowLabel.Position = UDim2.fromOffset(12, 27)
allyRowLabel.Size = UDim2.fromOffset(56, 18)

local allyBarBg = Instance.new("Frame")
allyBarBg.Position = UDim2.fromOffset(72, 33)
allyBarBg.Size = UDim2.fromOffset(162, 6)
allyBarBg.BackgroundColor3 = Colors.BgElevated
allyBarBg.BorderSizePixel = 0
allyBarBg.Parent = scoreBar

local allyBarFill = Instance.new("Frame")
allyBarFill.Size = UDim2.fromScale(0, 1)
allyBarFill.BackgroundColor3 = Colors.TeamTaskForce
allyBarFill.BorderSizePixel = 0
allyBarFill.Parent = allyBarBg

local allyScoreLabel = FlockoTheme.MakeLabel(scoreBar, "0", Fonts.Display, 20, Colors.TextPrimary, Enum.TextXAlignment.Right)
allyScoreLabel.Position = UDim2.new(1, -54, 0, 24)
allyScoreLabel.Size = UDim2.fromOffset(42, 22)

-- Ligne Ennemi / Leader
local enemyRowLabel = FlockoTheme.MakeLabel(scoreBar, "OPFOR", Fonts.Mono, 11, Colors.TeamOpFor)
enemyRowLabel.Position = UDim2.fromOffset(12, 49)
enemyRowLabel.Size = UDim2.fromOffset(56, 18)

local enemyBarBg = Instance.new("Frame")
enemyBarBg.Position = UDim2.fromOffset(72, 55)
enemyBarBg.Size = UDim2.fromOffset(162, 6)
enemyBarBg.BackgroundColor3 = Colors.BgElevated
enemyBarBg.BorderSizePixel = 0
enemyBarBg.Parent = scoreBar

local enemyBarFill = Instance.new("Frame")
enemyBarFill.Size = UDim2.fromScale(0, 1)
enemyBarFill.BackgroundColor3 = Colors.TeamOpFor
enemyBarFill.BorderSizePixel = 0
enemyBarFill.Parent = enemyBarBg

local enemyScoreLabel = FlockoTheme.MakeLabel(scoreBar, "0", Fonts.Display, 20, Colors.TextSecondary, Enum.TextXAlignment.Right)
enemyScoreLabel.Position = UDim2.new(1, -54, 0, 46)
enemyScoreLabel.Size = UDim2.fromOffset(42, 22)

local scoreFooterLabel = FlockoTheme.MakeLabel(scoreBar, "[TAB] TABLEAU  |  LIMITE 40", Fonts.Mono, 10, Colors.TextMuted)
scoreFooterLabel.Position = UDim2.fromOffset(12, 70)
scoreFooterLabel.Size = UDim2.new(1, -24, 0, 14)

-- ============================================================
-- 4. KILLFEED GLOBAL TACTIQUE (HAUT DROITE)
-- ============================================================
local killFeedList = Instance.new("Frame")
killFeedList.Name = "GlobalKillFeed"
killFeedList.AnchorPoint = Vector2.new(1, 0)
killFeedList.Position = UDim2.new(1, -26, 0, 20)
killFeedList.Size = UDim2.fromOffset(410, 165)
killFeedList.BackgroundTransparency = 1
killFeedList.Parent = screenGui
FlockoTheme.AttachResponsiveScale(killFeedList)

local killFeedLayout = Instance.new("UIListLayout")
killFeedLayout.SortOrder = Enum.SortOrder.LayoutOrder
killFeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
killFeedLayout.Padding = UDim.new(0, 3)
killFeedLayout.Parent = killFeedList

local feedOrder = 0

local function getFeedNameColor(teamId: TeamId, name: string): Color3
	if name == localPlayer.DisplayName then
		return Colors.Accent
	end
	if latestMatchState ~= nil and latestMatchState.Mode == "FFA" then
		return Colors.TextPrimary
	end
	return getTeamAccent(teamId)
end

local function pushKillFeedItem(payload: KillFeedPayload): ()
	feedOrder += 1

	local row = Instance.new("Frame")
	row.LayoutOrder = -feedOrder
	row.AutomaticSize = Enum.AutomaticSize.X
	row.Size = UDim2.fromOffset(0, 24)
	row.BackgroundColor3 = Colors.BgDark
	row.BackgroundTransparency = 0.24
	row.BorderSizePixel = 0
	row.Parent = killFeedList

	FlockoTheme.AddAccentBar(row, "Right", 2, getFeedNameColor(payload.KillerTeam, payload.KillerName))

	local inner = Instance.new("Frame")
	inner.AutomaticSize = Enum.AutomaticSize.X
	inner.Size = UDim2.fromOffset(0, 24)
	inner.BackgroundTransparency = 1
	inner.Parent = row

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 7)
	layout.Parent = inner

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = inner

	local weaponStats = WeaponConfig.GetById(payload.WeaponId)
	local weaponTag = if weaponStats ~= nil then weaponStats.Id else payload.WeaponId

	local killerLbl = FlockoTheme.MakeLabel(
		inner,
		payload.KillerName,
		Fonts.Mono,
		11,
		getFeedNameColor(payload.KillerTeam, payload.KillerName)
	)
	killerLbl.AutomaticSize = Enum.AutomaticSize.X
	killerLbl.Size = UDim2.fromOffset(0, 22)

	local weaponLbl = FlockoTheme.MakeLabel(
		inner,
		string.format("[%s]", weaponTag),
		Fonts.Mono,
		10,
		Colors.TextSecondary
	)
	weaponLbl.AutomaticSize = Enum.AutomaticSize.X
	weaponLbl.Size = UDim2.fromOffset(0, 22)

	local hsLbl: TextLabel? = nil
	if payload.IsHeadshot then
		local lbl = FlockoTheme.MakeLabel(inner, "TÊTE", Fonts.Mono, 10, Colors.Accent)
		lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.Size = UDim2.fromOffset(0, 22)
		hsLbl = lbl
	end

	local victimLbl = FlockoTheme.MakeLabel(
		inner,
		payload.VictimName,
		Fonts.Mono,
		11,
		getFeedNameColor(payload.VictimTeam, payload.VictimName)
	)
	victimLbl.AutomaticSize = Enum.AutomaticSize.X
	victimLbl.Size = UDim2.fromOffset(0, 22)

	-- Limite stricte à 5 entrées visibles
	local rows: { Frame } = {}
	for _, child in killFeedList:GetChildren() do
		if child:IsA("Frame") then
			table.insert(rows, child)
		end
	end
	if #rows > 5 then
		table.sort(rows, function(a: Frame, b: Frame)
			return a.LayoutOrder < b.LayoutOrder
		end)
		for i = 6, #rows do
			rows[i]:Destroy()
		end
	end

	task.delay(4.8, function()
		if row.Parent == nil then
			return
		end
		local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local tween = TweenService:Create(row, info, { BackgroundTransparency = 1 })
		tween:Play()
		TweenService:Create(killerLbl, info, { TextTransparency = 1 }):Play()
		TweenService:Create(weaponLbl, info, { TextTransparency = 1 }):Play()
		TweenService:Create(victimLbl, info, { TextTransparency = 1 }):Play()
		if hsLbl ~= nil then
			TweenService:Create(hsLbl, info, { TextTransparency = 1 }):Play()
		end
		tween.Completed:Once(function()
			if row.Parent ~= nil then
				row:Destroy()
			end
		end)
	end)
end

-- ============================================================
-- 5. OVERLAY RÉAPPARITION (MORT DU JOUEUR)
-- ============================================================
local respawnBanner = Instance.new("Frame")
respawnBanner.Name = "RespawnOverlay"
respawnBanner.AnchorPoint = Vector2.new(0.5, 0.5)
respawnBanner.Position = UDim2.fromScale(0.5, 0.48)
respawnBanner.Size = UDim2.fromOffset(310, 48)
respawnBanner.BackgroundColor3 = Colors.BgDark
respawnBanner.BackgroundTransparency = 0.15
respawnBanner.BorderSizePixel = 0
respawnBanner.Visible = false
respawnBanner.Parent = screenGui
FlockoTheme.AttachResponsiveScale(respawnBanner)
FlockoTheme.AddAccentBar(respawnBanner, "Left", 3, Colors.Danger)
FlockoTheme.AddAccentBar(respawnBanner, "Right", 3, Colors.Danger)

local respawnLabel = FlockoTheme.MakeLabel(
	respawnBanner,
	"ÉLIMINÉ  //  RÉAPPARITION EN COURS",
	Fonts.Mono,
	12,
	Colors.TextPrimary,
	Enum.TextXAlignment.Center
)
respawnLabel.Size = UDim2.fromScale(1, 1)

-- ============================================================
-- 6. NOUVEAU TABLEAU DES SCORES FLOCKO WAR (TOUCHE TAB)
-- ============================================================
local scoreboardRoot = Instance.new("Frame")
scoreboardRoot.Name = "FlockoScoreboard"
scoreboardRoot.AnchorPoint = Vector2.new(0.5, 0.5)
scoreboardRoot.Position = UDim2.fromScale(0.5, 0.5)
scoreboardRoot.Size = UDim2.fromOffset(880, 492)
scoreboardRoot.BackgroundColor3 = Colors.BgDark
scoreboardRoot.BackgroundTransparency = 0.08
scoreboardRoot.BorderSizePixel = 0
scoreboardRoot.Visible = false
scoreboardRoot.Parent = screenGui
FlockoTheme.AttachResponsiveScale(scoreboardRoot)
FlockoTheme.AddBrackets(scoreboardRoot, Colors.Accent, 14, 2, 0.15)
FlockoTheme.AddAccentBar(scoreboardRoot, "Top", 2, Colors.Accent)

-- Bandeau d'en-tête principal du TAB
local sbHeader = Instance.new("Frame")
sbHeader.Name = "Header"
sbHeader.Size = UDim2.new(1, 0, 0, 78)
sbHeader.BackgroundColor3 = Colors.BgPanel
sbHeader.BackgroundTransparency = 0.05
sbHeader.BorderSizePixel = 0
sbHeader.Parent = scoreboardRoot

FlockoTheme.AddHairline(sbHeader, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.BorderStrong, 0.2)

-- Titre central + chrono + mode
local sbBrandLabel = FlockoTheme.MakeLabel(
	sbHeader,
	"FLOCKO WAR // MATCH À MORT PAR ÉQUIPE",
	Fonts.Mono,
	11,
	Colors.Accent,
	Enum.TextXAlignment.Center
)
sbBrandLabel.Position = UDim2.fromOffset(0, 10)
sbBrandLabel.Size = UDim2.new(1, 0, 0, 15)

local sbCenterMeta = FlockoTheme.MakeLabel(
	sbHeader,
	"05:00  |  LIMITE 40 ÉLIM.",
	Fonts.Mono,
	13,
	Colors.TextPrimary,
	Enum.TextXAlignment.Center
)
sbCenterMeta.Position = UDim2.fromOffset(0, 29)
sbCenterMeta.Size = UDim2.new(1, 0, 0, 18)

-- Scores d'équipes face à face (visible en TDM)
local sbLeftTeamLabel = FlockoTheme.MakeLabel(sbHeader, "TASK FORCE 141", Fonts.Mono, 11, Colors.TeamTaskForce)
sbLeftTeamLabel.Position = UDim2.fromOffset(22, 12)
sbLeftTeamLabel.Size = UDim2.fromOffset(180, 14)

local sbLeftScoreLabel = FlockoTheme.MakeLabel(sbHeader, "0", Fonts.Display, 40, Colors.TeamTaskForce)
sbLeftScoreLabel.Position = UDim2.fromOffset(22, 24)
sbLeftScoreLabel.Size = UDim2.fromOffset(120, 40)

local sbRightTeamLabel = FlockoTheme.MakeLabel(
	sbHeader,
	"OPFOR",
	Fonts.Mono,
	11,
	Colors.TeamOpFor,
	Enum.TextXAlignment.Right
)
sbRightTeamLabel.Position = UDim2.new(1, -202, 0, 12)
sbRightTeamLabel.Size = UDim2.fromOffset(180, 14)

local sbRightScoreLabel = FlockoTheme.MakeLabel(
	sbHeader,
	"0",
	Fonts.Display,
	40,
	Colors.TeamOpFor,
	Enum.TextXAlignment.Right
)
sbRightScoreLabel.Position = UDim2.new(1, -142, 0, 24)
sbRightScoreLabel.Size = UDim2.fromOffset(120, 40)

-- Barre de domination bicolore sous l'en-tête (TDM)
local domBarBg = Instance.new("Frame")
domBarBg.Name = "DominationBar"
domBarBg.AnchorPoint = Vector2.new(0.5, 0)
domBarBg.Position = UDim2.new(0.5, 0, 0, 56)
domBarBg.Size = UDim2.fromOffset(320, 6)
domBarBg.BackgroundColor3 = Colors.TeamOpFor
domBarBg.BorderSizePixel = 0
domBarBg.Parent = sbHeader

local domBarLeft = Instance.new("Frame")
domBarLeft.Size = UDim2.fromScale(0.5, 1)
domBarLeft.BackgroundColor3 = Colors.TeamTaskForce
domBarLeft.BorderSizePixel = 0
domBarLeft.Parent = domBarBg

local domCenterTick = Instance.new("Frame")
domCenterTick.AnchorPoint = Vector2.new(0.5, 0.5)
domCenterTick.Position = UDim2.fromScale(0.5, 0.5)
domCenterTick.Size = UDim2.fromOffset(2, 10)
domCenterTick.BackgroundColor3 = Colors.TextPrimary
domCenterTick.BorderSizePixel = 0
domCenterTick.Parent = domBarBg

-- Conteneur 2 colonnes pour TDM (côte à côte)
local tdmBody = Instance.new("Frame")
tdmBody.Name = "TDMColumns"
tdmBody.Position = UDim2.fromOffset(16, 88)
tdmBody.Size = UDim2.new(1, -32, 1, -134)
tdmBody.BackgroundTransparency = 1
tdmBody.Parent = scoreboardRoot

local function createTeamColumn(name: string, posXScale: number, posXOffset: number, accent: Color3, title: string): ScrollingFrame
	local col = Instance.new("Frame")
	col.Name = name
	col.Position = UDim2.new(posXScale, posXOffset, 0, 0)
	col.Size = UDim2.new(0.5, -8, 1, 0)
	col.BackgroundColor3 = Colors.BgPanel
	col.BackgroundTransparency = 0.25
	col.BorderSizePixel = 0
	col.Parent = tdmBody

	FlockoTheme.AddAccentBar(col, "Top", 2, accent)

	local colHead = Instance.new("Frame")
	colHead.Size = UDim2.new(1, 0, 0, 28)
	colHead.BackgroundColor3 = Colors.BgElevated
	colHead.BackgroundTransparency = 0.2
	colHead.BorderSizePixel = 0
	colHead.Parent = col

	local tLbl = FlockoTheme.MakeLabel(colHead, title, Fonts.Mono, 11, accent)
	tLbl.Position = UDim2.fromOffset(10, 0)
	tLbl.Size = UDim2.fromOffset(170, 28)

	local headCols = {
		{ Text = "K", X = 192, W = 34 },
		{ Text = "D", X = 230, W = 34 },
		{ Text = "K/D", X = 268, W = 48 },
		{ Text = "SÉR", X = 320, W = 36 },
		{ Text = "PTS", X = 360, W = 50 },
	}
	for _, hc in headCols do
		local cLbl = FlockoTheme.MakeLabel(colHead, hc.Text, Fonts.Mono, 10, Colors.TextMuted, Enum.TextXAlignment.Center)
		cLbl.Position = UDim2.fromOffset(hc.X, 0)
		cLbl.Size = UDim2.fromOffset(hc.W, 28)
	end

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Rows"
	scroll.Position = UDim2.fromOffset(0, 30)
	scroll.Size = UDim2.new(1, 0, 1, -30)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = Colors.BorderStrong
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.Parent = col

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = scroll

	return scroll
end

local tfScroll = createTeamColumn("TaskForceCol", 0, 0, Colors.TeamTaskForce, "TASK FORCE 141")
local opforScroll = createTeamColumn("OpForCol", 0.5, 8, Colors.TeamOpFor, "OPFOR")

-- Conteneur pleine largeur pour FFA
local ffaBody = Instance.new("Frame")
ffaBody.Name = "FFATable"
ffaBody.Position = UDim2.fromOffset(16, 88)
ffaBody.Size = UDim2.new(1, -32, 1, -134)
ffaBody.BackgroundColor3 = Colors.BgPanel
ffaBody.BackgroundTransparency = 0.25
ffaBody.BorderSizePixel = 0
ffaBody.Visible = false
ffaBody.Parent = scoreboardRoot

FlockoTheme.AddAccentBar(ffaBody, "Top", 2, Colors.TeamFFA)

local ffaHeader = Instance.new("Frame")
ffaHeader.Size = UDim2.new(1, 0, 0, 28)
ffaHeader.BackgroundColor3 = Colors.BgElevated
ffaHeader.BackgroundTransparency = 0.2
ffaHeader.BorderSizePixel = 0
ffaHeader.Parent = ffaBody

local ffaCols = {
	{ Text = "RANG", X = 12, W = 52, Align = Enum.TextXAlignment.Left },
	{ Text = "OPÉRATEUR", X = 72, W = 340, Align = Enum.TextXAlignment.Left },
	{ Text = "ÉLIM.", X = 460, W = 64, Align = Enum.TextXAlignment.Center },
	{ Text = "MORTS", X = 532, W = 64, Align = Enum.TextXAlignment.Center },
	{ Text = "K/D", X = 604, W = 72, Align = Enum.TextXAlignment.Center },
	{ Text = "SÉRIE", X = 684, W = 64, Align = Enum.TextXAlignment.Center },
	{ Text = "SCORE", X = 756, W = 80, Align = Enum.TextXAlignment.Center },
}
for _, fc in ffaCols do
	local lbl = FlockoTheme.MakeLabel(ffaHeader, fc.Text, Fonts.Mono, 10, Colors.TextMuted, fc.Align)
	lbl.Position = UDim2.fromOffset(fc.X, 0)
	lbl.Size = UDim2.fromOffset(fc.W, 28)
end

local ffaScroll = Instance.new("ScrollingFrame")
ffaScroll.Name = "FFARows"
ffaScroll.Position = UDim2.fromOffset(0, 30)
ffaScroll.Size = UDim2.new(1, 0, 1, -30)
ffaScroll.BackgroundTransparency = 1
ffaScroll.BorderSizePixel = 0
ffaScroll.ScrollBarThickness = 3
ffaScroll.ScrollBarImageColor3 = Colors.BorderStrong
ffaScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
ffaScroll.CanvasSize = UDim2.fromOffset(0, 0)
ffaScroll.Parent = ffaBody

local ffaLayout = Instance.new("UIListLayout")
ffaLayout.SortOrder = Enum.SortOrder.LayoutOrder
ffaLayout.Padding = UDim.new(0, 2)
ffaLayout.Parent = ffaScroll

-- Pied de tableau tactique (stats perso + ping réel)
local sbFooter = Instance.new("Frame")
sbFooter.Name = "Footer"
sbFooter.AnchorPoint = Vector2.new(0, 1)
sbFooter.Position = UDim2.fromScale(0, 1)
sbFooter.Size = UDim2.new(1, 0, 0, 36)
sbFooter.BackgroundColor3 = Colors.BgPanel
sbFooter.BackgroundTransparency = 0.05
sbFooter.BorderSizePixel = 0
sbFooter.Parent = scoreboardRoot

FlockoTheme.AddHairline(sbFooter, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 1), Colors.Border, 0.25)

local sbPersonalStats = FlockoTheme.MakeLabel(
	sbFooter,
	"VOS STATS : 0 ÉLIM.  |  0 MORTS  |  K/D 0.00  |  SÉRIE 0",
	Fonts.Mono,
	11,
	Colors.TextSecondary
)
sbPersonalStats.Position = UDim2.fromOffset(18, 0)
sbPersonalStats.Size = UDim2.new(1, -180, 1, 0)

local sbPingLabel = FlockoTheme.MakeLabel(
	sbFooter,
	"PING : -- MS",
	Fonts.Mono,
	11,
	Colors.Accent,
	Enum.TextXAlignment.Right
)
sbPingLabel.Position = UDim2.new(1, -150, 0, 0)
sbPingLabel.Size = UDim2.fromOffset(132, 36)

local function clearScrollRows(scroll: ScrollingFrame): ()
	for _, child in scroll:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function createTdmRow(parent: ScrollingFrame, entry: ScoreboardEntry, order: number): ()
	local isLocal = (entry.Id == "player_" .. tostring(localPlayer.UserId))
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 28)
	row.BackgroundColor3 = if isLocal
		then Colors.BgElevated
		elseif order % 2 == 0 then Colors.BgRowAlt
		else Colors.BgDark
	row.BackgroundTransparency = if entry.IsAlive then 0.1 else 0.42
	row.BorderSizePixel = 0
	row.Parent = parent

	if isLocal then
		FlockoTheme.AddAccentBar(row, "Left", 3, Colors.Accent)
	end

	-- Indicateur carré vivant / éliminé
	local statusSq = Instance.new("Frame")
	statusSq.AnchorPoint = Vector2.new(0, 0.5)
	statusSq.Position = UDim2.new(0, 10, 0.5, 0)
	statusSq.Size = UDim2.fromOffset(5, 5)
	statusSq.BackgroundColor3 = if entry.IsAlive then Colors.HealthOk else Colors.TextMuted
	statusSq.BorderSizePixel = 0
	statusSq.Parent = row

	local textColor = if isLocal
		then Colors.Accent
		elseif entry.IsAlive then Colors.TextPrimary
		else Colors.TextMuted

	local suffix = if entry.IsBot then " [BOT]" else ""
	local nameLbl = FlockoTheme.MakeLabel(row, entry.Name .. suffix, Fonts.Mono, 11, textColor)
	nameLbl.Position = UDim2.fromOffset(22, 0)
	nameLbl.Size = UDim2.fromOffset(166, 28)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local kd = if entry.Deaths > 0 then (entry.Kills / entry.Deaths) else entry.Kills
	local streakColor = if entry.Streak >= 3 then Colors.Accent else textColor

	local vals = {
		{ Text = tostring(entry.Kills), X = 192, W = 34, Color = textColor },
		{ Text = tostring(entry.Deaths), X = 230, W = 34, Color = textColor },
		{ Text = string.format("%.2f", kd), X = 268, W = 48, Color = textColor },
		{ Text = tostring(entry.Streak), X = 320, W = 36, Color = streakColor },
		{ Text = tostring(entry.Score), X = 360, W = 50, Color = textColor },
	}
	for _, v in vals do
		local lbl = FlockoTheme.MakeLabel(row, v.Text, Fonts.Mono, 11, v.Color, Enum.TextXAlignment.Center)
		lbl.Position = UDim2.fromOffset(v.X, 0)
		lbl.Size = UDim2.fromOffset(v.W, 28)
	end
end

local function createFfaRow(parent: ScrollingFrame, entry: ScoreboardEntry, rank: number): ()
	local isLocal = (entry.Id == "player_" .. tostring(localPlayer.UserId))
	local row = Instance.new("Frame")
	row.LayoutOrder = rank
	row.Size = UDim2.new(1, 0, 0, 28)
	row.BackgroundColor3 = if isLocal
		then Colors.BgElevated
		elseif rank % 2 == 0 then Colors.BgRowAlt
		else Colors.BgDark
	row.BackgroundTransparency = if entry.IsAlive then 0.1 else 0.42
	row.BorderSizePixel = 0
	row.Parent = parent

	if isLocal then
		FlockoTheme.AddAccentBar(row, "Left", 3, Colors.Accent)
	end

	local textColor = if isLocal
		then Colors.Accent
		elseif entry.IsAlive then Colors.TextPrimary
		else Colors.TextMuted

	local rankLbl = FlockoTheme.MakeLabel(
		row,
		string.format("#%02d", rank),
		Fonts.Mono,
		11,
		if rank == 1 then Colors.Accent else Colors.TextSecondary
	)
	rankLbl.Position = UDim2.fromOffset(12, 0)
	rankLbl.Size = UDim2.fromOffset(44, 28)

	local statusSq = Instance.new("Frame")
	statusSq.AnchorPoint = Vector2.new(0, 0.5)
	statusSq.Position = UDim2.new(0, 60, 0.5, 0)
	statusSq.Size = UDim2.fromOffset(5, 5)
	statusSq.BackgroundColor3 = if entry.IsAlive then Colors.HealthOk else Colors.TextMuted
	statusSq.BorderSizePixel = 0
	statusSq.Parent = row

	local suffix = if entry.IsBot then " [BOT]" else ""
	local nameLbl = FlockoTheme.MakeLabel(row, entry.Name .. suffix, Fonts.Mono, 12, textColor)
	nameLbl.Position = UDim2.fromOffset(72, 0)
	nameLbl.Size = UDim2.fromOffset(360, 28)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local kd = if entry.Deaths > 0 then (entry.Kills / entry.Deaths) else entry.Kills
	local streakColor = if entry.Streak >= 3 then Colors.Accent else textColor

	local vals = {
		{ Text = tostring(entry.Kills), X = 460, W = 64, Color = textColor },
		{ Text = tostring(entry.Deaths), X = 532, W = 64, Color = textColor },
		{ Text = string.format("%.2f", kd), X = 604, W = 72, Color = textColor },
		{ Text = tostring(entry.Streak), X = 684, W = 64, Color = streakColor },
		{ Text = tostring(entry.Score), X = 756, W = 80, Color = textColor },
	}
	for _, v in vals do
		local lbl = FlockoTheme.MakeLabel(row, v.Text, Fonts.Mono, 11, v.Color, Enum.TextXAlignment.Center)
		lbl.Position = UDim2.fromOffset(v.X, 0)
		lbl.Size = UDim2.fromOffset(v.W, 28)
	end
end

local function updatePingReadout(): ()
	local pingMs = math.max(0, math.round(localPlayer:GetNetworkPing() * 1000))
	sbPingLabel.Text = string.format("PING : %d MS", pingMs)
	if pingMs >= 140 then
		sbPingLabel.TextColor3 = Colors.Danger
	elseif pingMs >= 80 then
		sbPingLabel.TextColor3 = Colors.Accent
	else
		sbPingLabel.TextColor3 = Colors.HealthOk
	end
end

local function renderScoreboard(): ()
	scoreboardDirty = false
	local state = latestMatchState
	if state == nil then
		return
	end

	local modeDef = GameConfig.Modes[state.Mode]
	sbBrandLabel.Text = string.format("%s // %s", FlockoTheme.GameTitle, string.upper(modeDef.DisplayName))
	sbCenterMeta.Text = string.format("%s  |  LIMITE %d ÉLIM.", formatClock(state.TimeRemaining), state.ScoreLimit)

	local isTdm = (state.Mode == "TDM")
	tdmBody.Visible = isTdm
	ffaBody.Visible = not isTdm
	sbLeftTeamLabel.Visible = isTdm
	sbLeftScoreLabel.Visible = isTdm
	sbRightTeamLabel.Visible = isTdm
	sbRightScoreLabel.Visible = isTdm
	domBarBg.Visible = isTdm

	clearScrollRows(tfScroll)
	clearScrollRows(opforScroll)
	clearScrollRows(ffaScroll)

	local myId = "player_" .. tostring(localPlayer.UserId)
	local myEntry: ScoreboardEntry? = nil

	if isTdm then
		local tfScore = state.TeamScores.TaskForce
		local opScore = state.TeamScores.OpFor
		sbLeftScoreLabel.Text = tostring(tfScore)
		sbRightScoreLabel.Text = tostring(opScore)

		local total = tfScore + opScore
		local ratio = if total > 0 then math.clamp(tfScore / total, 0.08, 0.92) else 0.5
		domBarLeft.Size = UDim2.fromScale(ratio, 1)

		local tfOrder = 0
		local opOrder = 0
		for _, entry in latestScoreboard do
			if entry.Id == myId then
				myEntry = entry
			end
			if entry.Team == "TaskForce" then
				tfOrder += 1
				createTdmRow(tfScroll, entry, tfOrder)
			elseif entry.Team == "OpFor" then
				opOrder += 1
				createTdmRow(opforScroll, entry, opOrder)
			end
		end
	else
		for idx, entry in latestScoreboard do
			if entry.Id == myId then
				myEntry = entry
			end
			createFfaRow(ffaScroll, entry, idx)
		end
	end

	if myEntry ~= nil then
		local kd = if myEntry.Deaths > 0 then (myEntry.Kills / myEntry.Deaths) else myEntry.Kills
		sbPersonalStats.Text = string.format(
			"VOS STATS : %d ÉLIM.  |  %d MORTS  |  K/D %.2f  |  SÉRIE %d  |  %d PTS",
			myEntry.Kills,
			myEntry.Deaths,
			kd,
			myEntry.Streak,
			myEntry.Score
		)
	else
		sbPersonalStats.Text = "VOS STATS : EN ATTENTE DE DÉPLOIEMENT"
	end

	updatePingReadout()
end

-- ============================================================
-- 7. BANNIÈRE FIN DE PARTIE
-- ============================================================
local matchEndBanner = Instance.new("Frame")
matchEndBanner.Name = "MatchEndBanner"
matchEndBanner.AnchorPoint = Vector2.new(0.5, 0)
matchEndBanner.Position = UDim2.fromScale(0.5, 0.035)
matchEndBanner.Size = UDim2.fromOffset(660, 86)
matchEndBanner.BackgroundColor3 = Colors.BgDark
matchEndBanner.BackgroundTransparency = 0.08
matchEndBanner.BorderSizePixel = 0
matchEndBanner.Visible = false
matchEndBanner.Parent = screenGui
FlockoTheme.AttachResponsiveScale(matchEndBanner)

local matchEndAccentTop = FlockoTheme.AddAccentBar(matchEndBanner, "Top", 3, Colors.Accent)
FlockoTheme.AddBrackets(matchEndBanner, Colors.BorderStrong, 10, 1, 0.25)

local matchEndTitle = FlockoTheme.MakeLabel(
	matchEndBanner,
	"VICTOIRE",
	Fonts.Display,
	38,
	Colors.Accent,
	Enum.TextXAlignment.Center
)
matchEndTitle.Position = UDim2.fromOffset(0, 8)
matchEndTitle.Size = UDim2.new(1, 0, 0, 42)

local matchEndMvp = FlockoTheme.MakeLabel(
	matchEndBanner,
	"MEILLEUR OPÉRATEUR : - (0 ÉLIM.)",
	Fonts.Mono,
	12,
	Colors.TextSecondary,
	Enum.TextXAlignment.Center
)
matchEndMvp.Position = UDim2.fromOffset(0, 54)
matchEndMvp.Size = UDim2.new(1, 0, 0, 22)

-- ============================================================
-- 8. SYNCHRONISATION SERVEUR & ENTRÉES TAB
-- ============================================================
local function updateVisibilityAndHUD(state: MatchStatePayload): ()
	local phase = state.Phase
	currentPhase = phase

	lobbyOverlay.Visible = (phase == "ModeSelect")
	countdownBanner.Visible = (phase == "Countdown")
	scoreBar.Visible = (phase == "InProgress" or phase == "Countdown")
	matchEndBanner.Visible = (phase == "MatchEnd")

	local shouldShowScoreboard = false
	if phase == "MatchEnd" then
		scoreboardRoot.Position = UDim2.fromScale(0.5, 0.565)
		shouldShowScoreboard = true
	else
		scoreboardRoot.Position = UDim2.fromScale(0.5, 0.5)
		shouldShowScoreboard = isTabHeld and (phase == "InProgress" or phase == "Countdown")
	end
	scoreboardRoot.Visible = shouldShowScoreboard

	if phase == "Countdown" then
		local modeDef = GameConfig.Modes[state.Mode]
		countdownModeLabel.Text = string.upper(modeDef.DisplayName)
		countdownNumberLabel.Text = tostring(math.max(1, state.CountdownRemaining))
		if state.CountdownRemaining ~= lastCountdownSeen and state.CountdownRemaining > 0 then
			lastCountdownSeen = state.CountdownRemaining
			AudioManager.Play2D("CountdownTick")
		end
	elseif phase == "InProgress" and lastCountdownSeen ~= -1 then
		lastCountdownSeen = -1
		AudioManager.Play2D("MatchStart")
	end

	-- Scorebar tactique
	local modeDef = GameConfig.Modes[state.Mode]
	topRowMode.Text = string.format("%s // %s", FlockoTheme.GameTitle, modeDef.ShortName)
	scoreFooterLabel.Text = string.format("[TAB] TABLEAU  |  LIMITE %d", state.ScoreLimit)
	timerLabel.Text = formatClock(state.TimeRemaining)
	timerLabel.TextColor3 = if state.TimeRemaining <= 30 then Colors.Danger else Colors.TextPrimary

	if state.Mode == "TDM" then
		local myTeam = getLocalTeam()
		local allyScore = if myTeam == "OpFor" then state.TeamScores.OpFor else state.TeamScores.TaskForce
		local enemyScore = if myTeam == "OpFor" then state.TeamScores.TaskForce else state.TeamScores.OpFor
		local allyColor = getTeamAccent(myTeam)
		local enemyColor = if myTeam == "OpFor" then Colors.TeamTaskForce else Colors.TeamOpFor

		scoreBarAccent.BackgroundColor3 = allyColor
		allyRowLabel.Text = if myTeam == "OpFor" then "OPFOR" else "TF141"
		enemyRowLabel.Text = if myTeam == "OpFor" then "TF141" else "OPFOR"
		allyRowLabel.TextColor3 = allyColor
		allyBarFill.BackgroundColor3 = allyColor
		enemyRowLabel.TextColor3 = enemyColor
		enemyBarFill.BackgroundColor3 = enemyColor

		allyScoreLabel.Text = tostring(allyScore)
		enemyScoreLabel.Text = tostring(enemyScore)
		allyBarFill.Size = UDim2.fromScale(math.clamp(allyScore / math.max(1, state.ScoreLimit), 0, 1), 1)
		enemyBarFill.Size = UDim2.fromScale(math.clamp(enemyScore / math.max(1, state.ScoreLimit), 0, 1), 1)
	else
		local myKills = 0
		local myId = "player_" .. tostring(localPlayer.UserId)
		for _, entry in latestScoreboard do
			if entry.Id == myId then
				myKills = entry.Kills
				break
			end
		end

		scoreBarAccent.BackgroundColor3 = Colors.Accent
		allyRowLabel.Text = "VOUS"
		allyRowLabel.TextColor3 = Colors.Accent
		allyBarFill.BackgroundColor3 = Colors.Accent
		allyScoreLabel.Text = tostring(myKills)
		allyBarFill.Size = UDim2.fromScale(math.clamp(myKills / math.max(1, state.ScoreLimit), 0, 1), 1)

		enemyRowLabel.Text = "1ER"
		enemyRowLabel.TextColor3 = Colors.TextSecondary
		enemyBarFill.BackgroundColor3 = Colors.TeamOpFor
		enemyScoreLabel.Text = tostring(state.LeaderScore)
		enemyBarFill.Size = UDim2.fromScale(math.clamp(state.LeaderScore / math.max(1, state.ScoreLimit), 0, 1), 1)
	end

	if phase == "MatchEnd" then
		matchEndTitle.Text = string.upper(state.WinnerText)
		matchEndMvp.Text = string.format(
			"MEILLEUR OPÉRATEUR : %s  (%d ÉLIMINATIONS)",
			string.upper(state.MvpName),
			state.MvpKills
		)
		if state.Mode == "TDM" then
			local myTeam = getLocalTeam()
			local won = (state.WinnerTeam == myTeam)
			local endCol = if won then Colors.HealthOk else Colors.Danger
			matchEndTitle.TextColor3 = endCol
			matchEndAccentTop.BackgroundColor3 = endCol
		else
			matchEndTitle.TextColor3 = Colors.Accent
			matchEndAccentTop.BackgroundColor3 = Colors.Accent
		end
	end

	scoreboardDirty = true
	if scoreboardRoot.Visible then
		renderScoreboard()
	end
end

matchStateRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: MatchStatePayload
	local prevPhase = if latestMatchState ~= nil then latestMatchState.Phase else nil
	latestMatchState = payload
	if prevPhase ~= "MatchEnd" and payload.Phase == "MatchEnd" then
		AudioManager.Play2D("MatchEnd")
	end
	updateVisibilityAndHUD(payload)
end)

scoreboardRemote.OnClientEvent:Connect(function(rawEntries: unknown)
	if typeof(rawEntries) ~= "table" then
		return
	end
	latestScoreboard = rawEntries :: { ScoreboardEntry }
	scoreboardDirty = true
	if latestMatchState ~= nil then
		updateVisibilityAndHUD(latestMatchState)
	elseif scoreboardRoot.Visible then
		renderScoreboard()
	end
end)

killFeedRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	pushKillFeedItem(rawPayload :: KillFeedPayload)
end)

UserInputService.InputBegan:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Tab then
		isTabHeld = true
		if currentPhase == "InProgress" or currentPhase == "Countdown" then
			scoreboardRoot.Visible = true
			if scoreboardDirty then
				renderScoreboard()
			else
				updatePingReadout()
			end
		end
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Tab then
		isTabHeld = false
		if currentPhase ~= "MatchEnd" then
			scoreboardRoot.Visible = false
		end
	end
end)

-- Boucle légère : caméra panoramique menu, statut respawn, rafraîchissement ping quand TAB est ouvert
RunService.RenderStepped:Connect(function(dt: number)
	local char = localPlayer.Character
	local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
	local isDeadInMatch = (currentPhase == "InProgress") and (char == nil or hum == nil or hum.Health <= 0)
	respawnBanner.Visible = isDeadInMatch

	if scoreboardRoot.Visible then
		local now = os.clock()
		if now - lastPingUpdateClock >= 0.6 then
			lastPingUpdateClock = now
			updatePingReadout()
		end
	end

	if currentPhase == "ModeSelect" or currentPhase == "MatchEnd" then
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			orbitAngle += dt * 0.14
			local radius = 84
			local camPos = Vector3.new(math.cos(orbitAngle) * radius, 44, math.sin(orbitAngle) * radius)
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(camPos, Vector3.new(0, 4, 0))
		end
	end
end)
