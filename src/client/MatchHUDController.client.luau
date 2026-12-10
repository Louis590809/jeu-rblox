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
local ProgressionConfig = require(ReplicatedStorage.Shared.ProgressionConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local AudioManager = require(script.Parent.AudioManager)
local FlockoTheme = require(script.Parent.FlockoTheme)
local FPSState = require(script.Parent.FPSState)
local WeaponViewport = require(script.Parent.WeaponViewport)

type GameMode = GameConfig.GameMode
type BotDifficulty = GameConfig.BotDifficulty
type MatchPhase = GameConfig.MatchPhase
type TeamId = GameConfig.TeamId
type MatchStatePayload = GameConfig.MatchStatePayload
type ScoreboardEntry = GameConfig.ScoreboardEntry
type KillFeedPayload = GameConfig.KillFeedPayload
type LoadoutPayload = WeaponConfig.LoadoutPayload
type ProgressionProfile = ProgressionConfig.ProgressionProfile
type ProgressionSyncPayload = ProgressionConfig.ProgressionSyncPayload

local Colors = FlockoTheme.Colors
local Fonts = FlockoTheme.Fonts

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local matchStateRemote = remotesFolder:WaitForChild("MatchStateUpdate") :: RemoteEvent
local scoreboardRemote = remotesFolder:WaitForChild("ScoreboardUpdate") :: RemoteEvent
local killFeedRemote = remotesFolder:WaitForChild("KillFeedUpdate") :: RemoteEvent
local startMatchRemote = remotesFolder:WaitForChild("StartMatchRequest") :: RemoteEvent
local selectLoadoutRemote = remotesFolder:WaitForChild("SelectLoadout") :: RemoteEvent
local progressionRemote = remotesFolder:WaitForChild("ProgressionUpdate") :: RemoteEvent
local zombiePointsRemote = remotesFolder:WaitForChild("ZombiePointsUpdate") :: RemoteEvent
local buySkinRemote = remotesFolder:WaitForChild("BuySkinRequest") :: RemoteEvent

for _, oldName in { "CoD_MatchHUD", "FlokoWar_MatchHUD", "FlockoWar_MatchHUD" } do
	local existing = playerGui:FindFirstChild(oldName)
	if existing ~= nil then
		existing:Destroy()
	end
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "FlokoWar_MatchHUD"
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 10
screenGui.Parent = playerGui

-- État local UI
local selectedMode: GameMode = "TDM"
local selectedCombatants: number = 10
local selectedDifficulty: BotDifficulty = "Regular"
local selectedLoadout: LoadoutPayload = {
	PrimaryId = WeaponConfig.DefaultLoadout.PrimaryId,
	SecondaryId = WeaponConfig.DefaultLoadout.SecondaryId,
	MeleeId = WeaponConfig.DefaultLoadout.MeleeId,
	GrenadeId = WeaponConfig.DefaultLoadout.GrenadeId,
}
local selectedArsenalCategory = "AssaultRifle"
local previewedWeaponId: WeaponConfig.WeaponId? = WeaponConfig.DefaultLoadout.PrimaryId
local previewedGrenadeId: WeaponConfig.GrenadeId? = nil
local isArsenalOpen = false
local isTabHeld = false
local currentPhase: MatchPhase = "ModeSelect"
local lastCountdownSeen = -1
local latestMatchState: MatchStatePayload? = nil
local latestScoreboard: { ScoreboardEntry } = {}
local scoreboardDirty = true
local orbitAngle = 0
local lastPingUpdateClock = 0
local latestMatchXpEarned = 0
local zombiePoints = GameConfig.Zombies.StartingPoints
local currentProfile: ProgressionProfile = {
	TotalXp = 0,
	Level = 1,
	CurrentLevelXp = 0,
	NextLevelXp = ProgressionConfig.GetXpForNextLevel(1),
	ProgressRatio = 0,
	RankTitle = ProgressionConfig.GetRankTitle(1),
	FlokoCoins = ProgressionConfig.CoinRewards.StartingCoins,
	OwnedSkins = { DEFAULT = true },
	EquippedSkins = {},
	TotalKills = 0,
	TotalDeaths = 0,
	TotalHeadshots = 0,
	TotalWins = 0,
	MatchesPlayed = 0,
	WeaponKills = {},
}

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
-- 1. LOBBY ASYMÉTRIQUE FLOKO WAR (COUVERTURE + BRIEFING)
-- ============================================================
local lobbyOverlay = Instance.new("Frame")
lobbyOverlay.Name = "LobbyOverlay"
lobbyOverlay.Size = UDim2.fromScale(1, 1)
lobbyOverlay.BackgroundColor3 = Color3.fromRGB(9, 10, 11)
lobbyOverlay.BackgroundTransparency = 0.15
lobbyOverlay.BorderSizePixel = 0
lobbyOverlay.Parent = screenGui

-- Image de couverture officielle FLOKO WAR (s'affiche automatiquement dès que GameConfig.Branding.CoverImageId est renseigné)
if GameConfig.Branding.CoverImageId ~= "" then
	local coverImg = Instance.new("ImageLabel")
	coverImg.Name = "CoverArtwork"
	coverImg.Size = UDim2.fromScale(1, 1)
	coverImg.BackgroundTransparency = 1
	coverImg.Image = GameConfig.Branding.CoverImageId
	coverImg.ScaleType = Enum.ScaleType.Crop
	coverImg.ImageTransparency = 0.18
	coverImg.ZIndex = 0
	coverImg.Parent = lobbyOverlay
end

local lobbyBgGrad = Instance.new("UIGradient")
lobbyBgGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.08),
	NumberSequenceKeypoint.new(0.45, 0.32),
	NumberSequenceKeypoint.new(0.75, 0.72),
	NumberSequenceKeypoint.new(1, 0.88),
})
lobbyBgGrad.Parent = lobbyOverlay

local lobbyPanel = Instance.new("Frame")
lobbyPanel.Name = "BriefingPanel"
lobbyPanel.AnchorPoint = Vector2.new(0, 0.5)
lobbyPanel.Position = UDim2.new(0, 46, 0.5, 0)
lobbyPanel.Size = UDim2.fromOffset(476, 626)
lobbyPanel.BackgroundColor3 = Colors.BgDark
lobbyPanel.BackgroundTransparency = 0.08
lobbyPanel.BorderSizePixel = 0
lobbyPanel.ZIndex = 2
lobbyPanel.Parent = lobbyOverlay
FlockoTheme.AttachResponsiveScale(lobbyPanel)
FlockoTheme.AddAccentBar(lobbyPanel, "Left", 4, Colors.Accent)
FlockoTheme.AddBrackets(lobbyPanel, Colors.BorderStrong, 12, 1, 0.25)

-- Carte de progression / rang & Floko Coins en haut à droite du salon
local rankCard = Instance.new("Frame")
rankCard.Name = "RankCard"
rankCard.AnchorPoint = Vector2.new(1, 0)
rankCard.Position = UDim2.new(1, -46, 0, 38)
rankCard.Size = UDim2.fromOffset(356, 148)
rankCard.BackgroundColor3 = Colors.BgDark
rankCard.BackgroundTransparency = 0.1
rankCard.BorderSizePixel = 0
rankCard.ZIndex = 2
rankCard.Parent = lobbyOverlay
FlockoTheme.AttachResponsiveScale(rankCard)
FlockoTheme.AddAccentBar(rankCard, "Right", 3, Colors.Accent)
FlockoTheme.AddBrackets(rankCard, Colors.BorderStrong, 10, 1, 0.25)

local rankCardTag = FlockoTheme.MakeLabel(rankCard, "DOSSIER OPÉRATEUR", Fonts.Mono, 10, Colors.Accent)
rankCardTag.Position = UDim2.fromOffset(16, 10)
rankCardTag.Size = UDim2.fromOffset(180, 14)

local rankCardLevel = FlockoTheme.MakeLabel(rankCard, "NIV. 1  //  RECRUE", Fonts.Display, 24, Colors.TextPrimary)
rankCardLevel.Position = UDim2.fromOffset(16, 25)
rankCardLevel.Size = UDim2.new(1, -32, 0, 28)

local rankXpText = FlockoTheme.MakeLabel(rankCard, "0 / 400 XP", Fonts.Mono, 10, Colors.TextSecondary, Enum.TextXAlignment.Right)
rankXpText.Position = UDim2.new(1, -166, 0, 10)
rankXpText.Size = UDim2.fromOffset(150, 14)

local rankBarBg = Instance.new("Frame")
rankBarBg.Position = UDim2.fromOffset(16, 60)
rankBarBg.Size = UDim2.new(1, -32, 0, 5)
rankBarBg.BackgroundColor3 = Colors.BgElevated
rankBarBg.BorderSizePixel = 0
rankBarBg.Parent = rankCard

local rankBarFill = Instance.new("Frame")
rankBarFill.Size = UDim2.fromScale(0, 1)
rankBarFill.BackgroundColor3 = Colors.Accent
rankBarFill.BorderSizePixel = 0
rankBarFill.Parent = rankBarBg

FlockoTheme.AddHairline(rankCard, UDim2.fromOffset(16, 76), UDim2.new(1, -32, 0, 1), Colors.Border, 0.35)

local rankCoinsLabel = FlockoTheme.MakeLabel(
	rankCard,
	"FLOKO COINS : 250 FC",
	Fonts.Display,
	18,
	Colors.CoinGold
)
rankCoinsLabel.Position = UDim2.fromOffset(16, 82)
rankCoinsLabel.Size = UDim2.new(1, -32, 0, 20)

local rankCareerLabel = FlockoTheme.MakeLabel(
	rankCard,
	"ÉLIM. 0   |   VICTOIRES 0   |   K/D 0.00",
	Fonts.Mono,
	10,
	Colors.TextSecondary
)
rankCareerLabel.Position = UDim2.fromOffset(16, 106)
rankCareerLabel.Size = UDim2.new(1, -32, 0, 16)

local rankNextUnlockLabel = FlockoTheme.MakeLabel(
	rankCard,
	"PROCHAIN DÉBLOCAGE : SPAS-12 (NIV. 2)",
	Fonts.Mono,
	10,
	Colors.HealthOk
)
rankNextUnlockLabel.Position = UDim2.fromOffset(16, 124)
rankNextUnlockLabel.Size = UDim2.new(1, -32, 0, 15)

-- En-tête FLOKO WAR + bouton Arsenal
local brandTag = FlockoTheme.MakeLabel(lobbyPanel, GameConfig.Branding.Subtitle, Fonts.Mono, 10, Colors.Accent)
brandTag.Position = UDim2.fromOffset(24, 18)
brandTag.Size = UDim2.new(1, -170, 0, 16)

local brandTitle = FlockoTheme.MakeLabel(lobbyPanel, FlockoTheme.GameTitle, Fonts.Display, 46, Colors.TextPrimary)
brandTitle.Position = UDim2.fromOffset(24, 34)
brandTitle.Size = UDim2.new(1, -170, 0, 46)

local openArsenalBtn = Instance.new("TextButton")
openArsenalBtn.Name = "OpenArsenalButton"
openArsenalBtn.AnchorPoint = Vector2.new(1, 0)
openArsenalBtn.Position = UDim2.new(1, -24, 0, 28)
openArsenalBtn.Size = UDim2.fromOffset(128, 40)
openArsenalBtn.BackgroundColor3 = Colors.BgElevated
openArsenalBtn.Font = Fonts.Display
openArsenalBtn.TextSize = 18
openArsenalBtn.TextColor3 = Colors.Accent
openArsenalBtn.Text = "ARSENAL"
openArsenalBtn.AutoButtonColor = false
openArsenalBtn.BorderSizePixel = 0
openArsenalBtn.Parent = lobbyPanel
FlockoTheme.AddAccentBar(openArsenalBtn, "Bottom", 2, Colors.Accent)

openArsenalBtn.MouseEnter:Connect(function()
	openArsenalBtn.BackgroundColor3 = Color3.fromRGB(40, 45, 40)
end)
openArsenalBtn.MouseLeave:Connect(function()
	openArsenalBtn.BackgroundColor3 = Colors.BgElevated
end)

FlockoTheme.AddHairline(lobbyPanel, UDim2.fromOffset(24, 88), UDim2.new(1, -48, 0, 1), Colors.BorderStrong, 0.2)

-- Section Mode de jeu
local modeSecLbl = FlockoTheme.MakeLabel(lobbyPanel, "01 / MODE D'ENGAGEMENT", Fonts.Mono, 11, Colors.TextSecondary)
modeSecLbl.Position = UDim2.fromOffset(24, 100)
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
	btn.Size = UDim2.new(1, -48, 0, 52)
	btn.BackgroundColor3 = Colors.BgPanel
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.BorderSizePixel = 0
	btn.Parent = lobbyPanel

	local bar = FlockoTheme.AddAccentBar(btn, "Left", 3, Colors.Border)
	FlockoTheme.AddHairline(btn, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.Border, 0.35)

	local tag = FlockoTheme.MakeLabel(btn, def.ShortName, Fonts.Mono, 10, Colors.Accent)
	tag.Position = UDim2.fromOffset(14, 5)
	tag.Size = UDim2.fromOffset(70, 13)

	local limitText = if modeId == "ZOMBIES"
		then "SURVIE // MANCHES"
		else string.format("%d ÉLIM. / %d MIN", def.ScoreLimit, math.floor(def.DurationSeconds / 60))
	local limitLbl = FlockoTheme.MakeLabel(
		btn,
		limitText,
		Fonts.Mono,
		10,
		Colors.TextMuted,
		Enum.TextXAlignment.Right
	)
	limitLbl.Position = UDim2.new(1, -154, 0, 5)
	limitLbl.Size = UDim2.fromOffset(140, 13)

	local title = FlockoTheme.MakeLabel(btn, string.upper(def.DisplayName), Fonts.Display, 18, Colors.TextPrimary)
	title.Position = UDim2.fromOffset(14, 17)
	title.Size = UDim2.new(1, -28, 0, 20)

	local desc = FlockoTheme.MakeLabel(btn, def.Description, Fonts.Mono, 10, Colors.TextSecondary)
	desc.Position = UDim2.fromOffset(14, 36)
	desc.Size = UDim2.new(1, -28, 0, 13)
	desc.TextTruncate = Enum.TextTruncate.AtEnd

	modeButtons[modeId] = { Btn = btn, Bar = bar, Tag = tag, Title = title }

	btn.MouseButton1Click:Connect(function()
		selectedMode = modeId
		selectedCombatants = def.DefaultCombatants
		AudioManager.Play2D("Equip")
		refreshLobbyVisuals()
	end)
end

createModeOption("TDM", 118)
createModeOption("FFA", 174)
createModeOption("ZOMBIES", 230)

-- Section Effectif
local countSecLbl = FlockoTheme.MakeLabel(lobbyPanel, "02 / EFFECTIF ARÈNE (JOUEURS + BOTS)", Fonts.Mono, 11, Colors.TextSecondary)
countSecLbl.Position = UDim2.fromOffset(24, 294)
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
	btn.Position = UDim2.fromOffset(24 + (idx - 1) * (countWidth + countGap), 314)
	btn.Size = UDim2.fromOffset(countWidth, 36)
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
		if selectedMode == "ZOMBIES" then
			return
		end
		selectedCombatants = countVal
		AudioManager.Play2D("Equip")
		refreshLobbyVisuals()
	end)
end

-- Section Difficulté Bots
local diffSecLbl = FlockoTheme.MakeLabel(lobbyPanel, "03 / NIVEAU DES BOTS", Fonts.Mono, 11, Colors.TextSecondary)
diffSecLbl.Position = UDim2.fromOffset(24, 362)
diffSecLbl.Size = UDim2.new(1, -48, 0, 16)

local diffOrder: { BotDifficulty } = { "Recruit", "Regular", "Veteran" }
local diffButtons: { [string]: ChoiceButtonRef } = {}
local diffGap = 8
local diffWidth = math.floor((428 - diffGap * 2) / 3)

for idx, diffId in diffOrder do
	local def = GameConfig.Difficulties[diffId]
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.fromOffset(24 + (idx - 1) * (diffWidth + diffGap), 382)
	btn.Size = UDim2.fromOffset(diffWidth, 36)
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
		if selectedMode == "ZOMBIES" then
			return
		end
		selectedDifficulty = diffId
		AudioManager.Play2D("Equip")
		refreshLobbyVisuals()
	end)
end

-- Encart Classe Active dans le briefing
local classSummaryBox = Instance.new("Frame")
classSummaryBox.Position = UDim2.fromOffset(24, 432)
classSummaryBox.Size = UDim2.new(1, -48, 0, 50)
classSummaryBox.BackgroundColor3 = Colors.BgPanel
classSummaryBox.BorderSizePixel = 0
classSummaryBox.Parent = lobbyPanel
FlockoTheme.AddAccentBar(classSummaryBox, "Left", 2, Colors.Accent)

local classSummaryTag = FlockoTheme.MakeLabel(classSummaryBox, "04 / CLASSE ÉQUIPÉE ([M] ARSENAL)", Fonts.Mono, 10, Colors.Accent)
classSummaryTag.Position = UDim2.fromOffset(12, 6)
classSummaryTag.Size = UDim2.new(1, -24, 0, 14)

local classSummaryText = FlockoTheme.MakeLabel(classSummaryBox, "", Fonts.Mono, 11, Colors.TextPrimary)
classSummaryText.Position = UDim2.fromOffset(12, 23)
classSummaryText.Size = UDim2.new(1, -24, 0, 20)
classSummaryText.TextTruncate = Enum.TextTruncate.AtEnd

-- Contrôles rapides dans le briefing
FlockoTheme.AddHairline(lobbyPanel, UDim2.fromOffset(24, 496), UDim2.new(1, -48, 0, 1), Colors.Border, 0.35)
local controlsNote = FlockoTheme.MakeLabel(
	lobbyPanel,
	"SHIFT SPRINT | C SLIDE | G GRENADE | E MUR ZOMBIE | M ARSENAL | TAB SCORES",
	Fonts.Mono,
	10,
	Colors.TextMuted,
	Enum.TextXAlignment.Center
)
controlsNote.Position = UDim2.fromOffset(16, 506)
controlsNote.Size = UDim2.new(1, -32, 0, 16)

-- Bouton Déployer
local launchBtn = Instance.new("TextButton")
launchBtn.Name = "LaunchMatchButton"
launchBtn.Position = UDim2.fromOffset(24, 540)
launchBtn.Size = UDim2.new(1, -48, 0, 56)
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
	selectLoadoutRemote:FireServer(selectedLoadout)
	startMatchRemote:FireServer({
		Mode = selectedMode,
		TotalCombatants = selectedCombatants,
		Difficulty = selectedDifficulty,
	})
end)

refreshLobbyVisuals = function(): ()
	local isZombies = (selectedMode == "ZOMBIES")
	countSecLbl.Text = if isZombies
		then "02 / COOPÉRATIF SURVIE (DÉSACTIVÉ EN ZOMBIES)"
		else "02 / EFFECTIF ARÈNE (JOUEURS + BOTS)"
	diffSecLbl.Text = if isZombies
		then "03 / MANCHES INFINIES + ARMES MURALES [E]"
		else "03 / NIVEAU DES BOTS"

	for modeId, item in modeButtons do
		local active = (selectedMode == modeId)
		item.Btn.BackgroundColor3 = if active then Colors.BgElevated else Colors.BgPanel
		item.Bar.BackgroundColor3 = if active then Colors.Accent else Colors.Border
		item.Title.TextColor3 = if active then Colors.TextPrimary else Colors.TextSecondary
		item.Tag.TextColor3 = if active then Colors.Accent else Colors.TextMuted
	end

	for countVal, item in countButtons do
		local active = (not isZombies) and (selectedCombatants == countVal)
		item.Btn.BackgroundColor3 = if active then Colors.BgElevated else Colors.BgPanel
		item.Btn.BackgroundTransparency = if isZombies then 0.55 else 0
		item.Btn.TextColor3 = if isZombies then Colors.TextMuted elseif active then Colors.Accent else Colors.TextSecondary
		item.Bar.BackgroundColor3 = if active then Colors.Accent else Colors.Border
	end

	for diffId, item in diffButtons do
		local active = (not isZombies) and (selectedDifficulty == diffId)
		item.Btn.BackgroundColor3 = if active then Colors.BgElevated else Colors.BgPanel
		item.Btn.BackgroundTransparency = if isZombies then 0.55 else 0
		item.Btn.TextColor3 = if isZombies then Colors.TextMuted elseif active then Colors.Accent else Colors.TextSecondary
		item.Bar.BackgroundColor3 = if active then Colors.Accent else Colors.Border
	end
end

refreshLobbyVisuals()

-- ============================================================
-- 1B. PANNEAU ARSENAL 3D INTERACTIF (FLOKO WAR + SKINS COINS)
-- ============================================================
local arsenalPanel = Instance.new("Frame")
arsenalPanel.Name = "ArsenalPanel"
arsenalPanel.AnchorPoint = Vector2.new(0.5, 0.5)
arsenalPanel.Position = UDim2.fromScale(0.5, 0.5)
arsenalPanel.Size = UDim2.fromOffset(1080, 584)
arsenalPanel.BackgroundColor3 = Colors.BgDark
arsenalPanel.BackgroundTransparency = 0.04
arsenalPanel.BorderSizePixel = 0
arsenalPanel.Visible = false
arsenalPanel.ZIndex = 20
arsenalPanel.Parent = screenGui
FlockoTheme.AttachResponsiveScale(arsenalPanel)
FlockoTheme.AddAccentBar(arsenalPanel, "Top", 2, Colors.Accent)
FlockoTheme.AddBrackets(arsenalPanel, Colors.Accent, 14, 2, 0.15)

local arsenalHeader = Instance.new("Frame")
arsenalHeader.Size = UDim2.new(1, 0, 0, 64)
arsenalHeader.BackgroundColor3 = Colors.BgPanel
arsenalHeader.BorderSizePixel = 0
arsenalHeader.Parent = arsenalPanel
FlockoTheme.AddHairline(arsenalHeader, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.BorderStrong, 0.25)

local arsenalTag = FlockoTheme.MakeLabel(arsenalHeader, "FLOKO WAR // ARMURERIE 3D", Fonts.Mono, 10, Colors.Accent)
arsenalTag.Position = UDim2.fromOffset(20, 8)
arsenalTag.Size = UDim2.fromOffset(300, 14)

local arsenalTitle = FlockoTheme.MakeLabel(arsenalHeader, "ARSENAL & SKINS", Fonts.Display, 28, Colors.TextPrimary)
arsenalTitle.Position = UDim2.fromOffset(20, 22)
arsenalTitle.Size = UDim2.fromOffset(340, 32)

local arsenalCoinsLabel = FlockoTheme.MakeLabel(
	arsenalHeader,
	"SOLDE : 250 FLOKO COINS",
	Fonts.Display,
	20,
	Colors.CoinGold,
	Enum.TextXAlignment.Right
)
arsenalCoinsLabel.AnchorPoint = Vector2.new(1, 0.5)
arsenalCoinsLabel.Position = UDim2.new(1, -184, 0.5, 0)
arsenalCoinsLabel.Size = UDim2.fromOffset(250, 28)

local closeArsenalBtn = Instance.new("TextButton")
closeArsenalBtn.AnchorPoint = Vector2.new(1, 0.5)
closeArsenalBtn.Position = UDim2.new(1, -18, 0.5, 0)
closeArsenalBtn.Size = UDim2.fromOffset(150, 38)
closeArsenalBtn.BackgroundColor3 = Colors.Accent
closeArsenalBtn.Font = Fonts.Display
closeArsenalBtn.TextSize = 19
closeArsenalBtn.TextColor3 = Colors.BgDark
closeArsenalBtn.Text = "VALIDER LA CLASSE"
closeArsenalBtn.AutoButtonColor = false
closeArsenalBtn.BorderSizePixel = 0
closeArsenalBtn.Parent = arsenalHeader

-- Barre supérieure : 3 vignettes 3D de la classe actuellement équipée ([1], [2], [G])
local equippedStrip = Instance.new("Frame")
equippedStrip.Name = "EquippedClassStrip"
equippedStrip.Position = UDim2.fromOffset(18, 74)
equippedStrip.Size = UDim2.new(1, -36, 0, 82)
equippedStrip.BackgroundTransparency = 1
equippedStrip.Parent = arsenalPanel

type SlotThumbCard = {
	Btn: TextButton,
	Viewport: WeaponViewport.ViewportHandle,
	NameLbl: TextLabel,
	SkinLbl: TextLabel,
}

local function makeEquippedThumb(slotIdx: number, slotTag: string, xScale: number, xOffset: number): SlotThumbCard
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.new(xScale, xOffset, 0, 0)
	btn.Size = UDim2.new(0.333, -8, 1, 0)
	btn.BackgroundColor3 = Colors.BgPanel
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.BorderSizePixel = 0
	btn.Parent = equippedStrip
	FlockoTheme.AddAccentBar(btn, "Left", 3, if slotIdx == 1 then Colors.Accent elseif slotIdx == 2 then Colors.AccentSand else Colors.HealthOk)
	FlockoTheme.AddHairline(btn, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.Border, 0.35)

	local vpHandle = WeaponViewport.Create(btn, "SlotThumb_" .. tostring(slotIdx), UDim2.fromOffset(8, 4), UDim2.fromOffset(124, 74))

	local tagLbl = FlockoTheme.MakeLabel(btn, slotTag, Fonts.Mono, 10, Colors.Accent)
	tagLbl.Position = UDim2.fromOffset(138, 10)
	tagLbl.Size = UDim2.new(1, -148, 0, 14)

	local nameLbl = FlockoTheme.MakeLabel(btn, "-", Fonts.Display, 20, Colors.TextPrimary)
	nameLbl.Position = UDim2.fromOffset(138, 26)
	nameLbl.Size = UDim2.new(1, -148, 0, 24)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local skinLbl = FlockoTheme.MakeLabel(btn, "SKIN : STANDARD", Fonts.Mono, 10, Colors.TextSecondary)
	skinLbl.Position = UDim2.fromOffset(138, 54)
	skinLbl.Size = UDim2.new(1, -148, 0, 14)

	return {
		Btn = btn,
		Viewport = vpHandle,
		NameLbl = nameLbl,
		SkinLbl = skinLbl,
	}
end

local primaryThumb = makeEquippedThumb(1, "[1] PRINCIPALE ÉQUIPÉE", 0, 0)
local secondaryThumb = makeEquippedThumb(2, "[2] SECONDAIRE ÉQUIPÉE", 0.333, 4)
local grenadeThumb = makeEquippedThumb(3, "[G] GRENADE ÉQUIPÉE", 0.666, 8)

-- Colonne gauche : Catégories
local categoryColumn = Instance.new("Frame")
categoryColumn.Position = UDim2.fromOffset(18, 168)
categoryColumn.Size = UDim2.fromOffset(168, 398)
categoryColumn.BackgroundTransparency = 1
categoryColumn.Parent = arsenalPanel

local catLayout = Instance.new("UIListLayout")
catLayout.Padding = UDim.new(0, 6)
catLayout.Parent = categoryColumn

local arsenalCategories = {
	{ Id = "AssaultRifle", Label = "Fusils d'assaut" },
	{ Id = "SMG", Label = "Mitraillettes" },
	{ Id = "Sniper", Label = "Snipers" },
	{ Id = "Shotgun", Label = "Pompes" },
	{ Id = "Pistol", Label = "Secondaires" },
	{ Id = "Melee", Label = "Couteaux" },
	{ Id = "Grenades", Label = "Grenades" },
}

local categoryButtons: { [string]: { Btn: TextButton, Bar: Frame } } = {}

-- Colonne centrale : Liste des armes / grenades
local itemsScroll = Instance.new("ScrollingFrame")
itemsScroll.Position = UDim2.fromOffset(196, 168)
itemsScroll.Size = UDim2.fromOffset(530, 398)
itemsScroll.BackgroundTransparency = 1
itemsScroll.BorderSizePixel = 0
itemsScroll.ScrollBarThickness = 4
itemsScroll.ScrollBarImageColor3 = Colors.BorderStrong
itemsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
itemsScroll.CanvasSize = UDim2.fromOffset(0, 0)
itemsScroll.Parent = arsenalPanel

local itemsLayout = Instance.new("UIListLayout")
itemsLayout.Padding = UDim.new(0, 8)
itemsLayout.Parent = itemsScroll

-- Colonne droite : Grand aperçu 3D rotatif + sélecteur de Skins (Floko Coins)
local previewPanel = Instance.new("Frame")
previewPanel.Name = "Preview3DPanel"
previewPanel.Position = UDim2.fromOffset(738, 168)
previewPanel.Size = UDim2.fromOffset(324, 398)
previewPanel.BackgroundColor3 = Colors.BgPanel
previewPanel.BorderSizePixel = 0
previewPanel.Parent = arsenalPanel
FlockoTheme.AddAccentBar(previewPanel, "Top", 2, Colors.AccentSand)
FlockoTheme.AddBrackets(previewPanel, Colors.BorderStrong, 10, 1, 0.35)

local previewTagLbl = FlockoTheme.MakeLabel(previewPanel, "APERÇU 3D EN DIRECT", Fonts.Mono, 10, Colors.Accent)
previewTagLbl.Position = UDim2.fromOffset(14, 10)
previewTagLbl.Size = UDim2.new(1, -28, 0, 14)

local previewTitleLbl = FlockoTheme.MakeLabel(previewPanel, "M4A1 TACTICAL", Fonts.Display, 24, Colors.TextPrimary)
previewTitleLbl.Position = UDim2.fromOffset(14, 24)
previewTitleLbl.Size = UDim2.new(1, -28, 0, 26)

local mainViewportFrame = Instance.new("Frame")
mainViewportFrame.Position = UDim2.fromOffset(12, 54)
mainViewportFrame.Size = UDim2.new(1, -24, 0, 174)
mainViewportFrame.BackgroundColor3 = Colors.BgDark
mainViewportFrame.BackgroundTransparency = 0.2
mainViewportFrame.BorderSizePixel = 0
mainViewportFrame.Parent = previewPanel
FlockoTheme.AddHairline(mainViewportFrame, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.Border, 0.35)

local mainPreviewHandle = WeaponViewport.Create(mainViewportFrame, "MainWeapon3D", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

local skinSecLbl = FlockoTheme.MakeLabel(previewPanel, "SKINS D'ARME (FLOKO COINS)", Fonts.Mono, 10, Colors.AccentSand)
skinSecLbl.Position = UDim2.fromOffset(14, 236)
skinSecLbl.Size = UDim2.new(1, -28, 0, 14)

local skinGrid = Instance.new("Frame")
skinGrid.Position = UDim2.fromOffset(14, 254)
skinGrid.Size = UDim2.new(1, -28, 0, 132)
skinGrid.BackgroundTransparency = 1
skinGrid.Parent = previewPanel

local skinGridLayout = Instance.new("UIGridLayout")
skinGridLayout.CellSize = UDim2.fromOffset(144, 40)
skinGridLayout.CellPadding = UDim2.fromOffset(8, 6)
skinGridLayout.Parent = skinGrid

local function getEquippedSkinForWeapon(weaponId: WeaponConfig.WeaponId): WeaponConfig.WeaponSkinId
	local raw = currentProfile.EquippedSkins[weaponId]
	return WeaponConfig.GetSkinById(raw).Id
end

local renderPreviewAndSkins: () -> ()

local function updateLoadoutSummaries(): ()
	local pStats = WeaponConfig.Weapons[selectedLoadout.PrimaryId]
	local sStats = WeaponConfig.Weapons[selectedLoadout.SecondaryId]
	local mStats = WeaponConfig.Weapons[selectedLoadout.MeleeId]
	local gStats = WeaponConfig.Grenades[selectedLoadout.GrenadeId]
	local text = string.format("[1] %s   |   [2] %s   |   [3] %s   |   [G] %s", pStats.DisplayName, sStats.DisplayName, mStats.DisplayName, gStats.DisplayName)
	classSummaryText.Text = text

	local pSkin = getEquippedSkinForWeapon(selectedLoadout.PrimaryId)
	local sSkin = getEquippedSkinForWeapon(selectedLoadout.SecondaryId)

	primaryThumb.NameLbl.Text = string.upper(pStats.DisplayName)
	primaryThumb.SkinLbl.Text = "SKIN : " .. string.upper(WeaponConfig.GetSkinById(pSkin).DisplayName)
	WeaponViewport.ShowWeapon(primaryThumb.Viewport, selectedLoadout.PrimaryId, pSkin)

	secondaryThumb.NameLbl.Text = string.upper(sStats.DisplayName)
	secondaryThumb.SkinLbl.Text = "SKIN : " .. string.upper(WeaponConfig.GetSkinById(sSkin).DisplayName)
	WeaponViewport.ShowWeapon(secondaryThumb.Viewport, selectedLoadout.SecondaryId, sSkin)

	grenadeThumb.NameLbl.Text = string.upper(gStats.DisplayName)
	grenadeThumb.SkinLbl.Text = string.format("X%d EN PARTIE", gStats.MaxCount)
	WeaponViewport.ShowGrenade(grenadeThumb.Viewport, selectedLoadout.GrenadeId)

	arsenalCoinsLabel.Text = string.format("SOLDE : %d FLOKO COINS", currentProfile.FlokoCoins)
end

renderPreviewAndSkins = function(): ()
	for _, child in skinGrid:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	arsenalCoinsLabel.Text = string.format("SOLDE : %d FLOKO COINS", currentProfile.FlokoCoins)

	if previewedGrenadeId ~= nil then
		local gStats = WeaponConfig.Grenades[previewedGrenadeId]
		previewTagLbl.Text = "ÉQUIPEMENT TACTIQUE"
		previewTitleLbl.Text = string.upper(gStats.DisplayName)
		WeaponViewport.ShowGrenade(mainPreviewHandle, previewedGrenadeId)
		skinSecLbl.Text = "PAS DE SKIN SUR LES GRENADES"
		return
	end

	local wId = previewedWeaponId or selectedLoadout.PrimaryId
	local wStats = WeaponConfig.Weapons[wId]
	local activeSkinId = getEquippedSkinForWeapon(wId)
	previewTagLbl.Text = string.upper(wStats.CategoryLabel) .. " // APERÇU 3D"
	previewTitleLbl.Text = string.upper(wStats.DisplayName)
	skinSecLbl.Text = "SKINS POUR " .. string.upper(wStats.Id) .. " (FLOKO COINS)"
	WeaponViewport.ShowWeapon(mainPreviewHandle, wId, activeSkinId)

	for _, skinId in WeaponConfig.SkinCatalog do
		local skin = WeaponConfig.Skins[skinId]
		local isOwned = (skin.PriceCoins <= 0) or (currentProfile.OwnedSkins[skinId] == true)
		local isEquipped = (activeSkinId == skinId)
		local canAfford = currentProfile.FlokoCoins >= skin.PriceCoins

		local btn = Instance.new("TextButton")
		btn.BackgroundColor3 = if isEquipped then Colors.BgElevated else Colors.BgDark
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.BorderSizePixel = 0
		btn.Parent = skinGrid

		local swatchColor = skin.AccentColor or skin.PrimaryColor or Colors.BorderStrong
		FlockoTheme.AddAccentBar(btn, "Left", 4, if isEquipped then Colors.Accent else swatchColor)

		local sName = FlockoTheme.MakeLabel(
			btn,
			string.upper(skin.DisplayName),
			Fonts.Mono,
			10,
			if isEquipped then Colors.Accent elseif isOwned then Colors.TextPrimary else Colors.TextSecondary
		)
		sName.Position = UDim2.fromOffset(10, 4)
		sName.Size = UDim2.new(1, -14, 0, 14)

		local statusStr = if isEquipped
			then "ÉQUIPÉ"
			elseif isOwned then "POSSÉDÉ"
			else string.format("%d FC", skin.PriceCoins)
		local statusCol = if isEquipped
			then Colors.HealthOk
			elseif isOwned then Colors.TextSecondary
			elseif canAfford then Colors.CoinGold
			else Colors.Danger

		local sPrice = FlockoTheme.MakeLabel(btn, statusStr, Fonts.Mono, 10, statusCol)
		sPrice.Position = UDim2.fromOffset(10, 21)
		sPrice.Size = UDim2.new(1, -14, 0, 14)

		btn.MouseButton1Click:Connect(function()
			if not isOwned and not canAfford then
				AudioManager.Play2D("Equip")
				return
			end
			AudioManager.Play2D("WallBuy")
			buySkinRemote:FireServer(wId, skinId)
		end)
	end
end

primaryThumb.Btn.MouseButton1Click:Connect(function()
	previewedGrenadeId = nil
	previewedWeaponId = selectedLoadout.PrimaryId
	AudioManager.Play2D("Equip")
	renderPreviewAndSkins()
end)

secondaryThumb.Btn.MouseButton1Click:Connect(function()
	previewedGrenadeId = nil
	previewedWeaponId = selectedLoadout.SecondaryId
	AudioManager.Play2D("Equip")
	renderPreviewAndSkins()
end)

grenadeThumb.Btn.MouseButton1Click:Connect(function()
	previewedWeaponId = nil
	previewedGrenadeId = selectedLoadout.GrenadeId
	AudioManager.Play2D("Equip")
	renderPreviewAndSkins()
end)

local function makeStatBar(parent: Instance, label: string, ratio: number, posX: number, posY: number): ()
	local lbl = FlockoTheme.MakeLabel(parent, label, Fonts.Mono, 10, Colors.TextMuted)
	lbl.Position = UDim2.fromOffset(posX, posY)
	lbl.Size = UDim2.fromOffset(58, 14)

	local bg = Instance.new("Frame")
	bg.Position = UDim2.fromOffset(posX + 60, posY + 4)
	bg.Size = UDim2.fromOffset(96, 5)
	bg.BackgroundColor3 = Colors.BgDark
	bg.BorderSizePixel = 0
	bg.Parent = parent

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(ratio, 0.05, 1), 1)
	fill.BackgroundColor3 = Colors.Accent
	fill.BorderSizePixel = 0
	fill.Parent = bg
end

local function renderArsenalItems(): ()
	for _, child in itemsScroll:GetChildren() do
		if child:IsA("TextButton") or child:IsA("Frame") then
			child:Destroy()
		end
	end

	for catId, item in categoryButtons do
		local active = (catId == selectedArsenalCategory)
		item.Btn.BackgroundColor3 = if active then Colors.BgElevated else Colors.BgPanel
		item.Btn.TextColor3 = if active then Colors.Accent else Colors.TextSecondary
		item.Bar.BackgroundColor3 = if active then Colors.Accent else Colors.Border
	end

	if selectedArsenalCategory == "Grenades" then
		for _, gId in WeaponConfig.GrenadeCatalog do
			local gStats = WeaponConfig.Grenades[gId]
			local isEquipped = (selectedLoadout.GrenadeId == gId)
			local isPreviewed = (previewedGrenadeId == gId)
			local reqLevel = ProgressionConfig.GetUnlockLevel(gId)
			local isUnlocked = ProgressionConfig.IsItemUnlocked(currentProfile.Level, gId)

			local card = Instance.new("TextButton")
			card.Size = UDim2.new(1, -8, 0, 84)
			card.BackgroundColor3 = if isPreviewed or isEquipped then Colors.BgElevated else Colors.BgPanel
			card.BackgroundTransparency = if isUnlocked then 0 else 0.35
			card.AutoButtonColor = false
			card.Text = ""
			card.BorderSizePixel = 0
			card.Parent = itemsScroll
			FlockoTheme.AddAccentBar(
				card,
				"Left",
				3,
				if isEquipped then Colors.HealthOk elseif isPreviewed then Colors.Accent elseif isUnlocked then Colors.Border else Colors.Danger
			)

			local nameLbl = FlockoTheme.MakeLabel(
				card,
				string.upper(gStats.DisplayName),
				Fonts.Display,
				20,
				if isUnlocked then Colors.TextPrimary else Colors.TextMuted
			)
			nameLbl.Position = UDim2.fromOffset(14, 8)
			nameLbl.Size = UDim2.fromOffset(330, 24)

			local descText = if isUnlocked
				then gStats.Description
				else string.format("VERROUILLÉ // NIVEAU %d REQUIS", reqLevel)
			local descLbl = FlockoTheme.MakeLabel(
				card,
				descText,
				Fonts.Mono,
				10,
				if isUnlocked then Colors.TextSecondary else Colors.Accent
			)
			descLbl.Position = UDim2.fromOffset(14, 36)
			descLbl.Size = UDim2.fromOffset(360, 38)
			descLbl.TextWrapped = true

			local equipBtn = Instance.new("TextButton")
			equipBtn.AnchorPoint = Vector2.new(1, 0.5)
			equipBtn.Position = UDim2.new(1, -14, 0.5, 0)
			equipBtn.Size = UDim2.fromOffset(118, 34)
			equipBtn.BackgroundColor3 = if not isUnlocked
				then Colors.BgDark
				elseif isEquipped then Colors.HealthOk
				else Colors.BgDark
			equipBtn.Font = Fonts.Mono
			equipBtn.TextSize = 11
			equipBtn.TextColor3 = if not isUnlocked
				then Colors.Danger
				elseif isEquipped then Colors.BgDark
				else Colors.TextPrimary
			equipBtn.Text = if not isUnlocked
				then string.format("NIV. %d", reqLevel)
				elseif isEquipped then "ÉQUIPÉE"
				else "ÉQUIPER"
			equipBtn.Active = isUnlocked
			equipBtn.BorderSizePixel = 0
			equipBtn.Parent = card

			card.MouseButton1Click:Connect(function()
				previewedWeaponId = nil
				previewedGrenadeId = gId
				AudioManager.Play2D("Equip")
				renderPreviewAndSkins()
				renderArsenalItems()
			end)

			if isUnlocked then
				equipBtn.MouseButton1Click:Connect(function()
					selectedLoadout.GrenadeId = gId
					previewedWeaponId = nil
					previewedGrenadeId = gId
					AudioManager.Play2D("Equip")
					selectLoadoutRemote:FireServer(selectedLoadout)
					updateLoadoutSummaries()
					renderPreviewAndSkins()
					renderArsenalItems()
				end)
			end
		end
		return
	end

	local pool = if selectedArsenalCategory == "Pistol"
		then WeaponConfig.SecondaryCatalog
		elseif selectedArsenalCategory == "Melee" then WeaponConfig.MeleeCatalog
		else WeaponConfig.PrimaryCatalog
	for _, wId in pool do
		local stats = WeaponConfig.Weapons[wId]
		if stats.Category == selectedArsenalCategory then
			local isEquipped = (
				selectedLoadout.PrimaryId == wId
				or selectedLoadout.SecondaryId == wId
				or selectedLoadout.MeleeId == wId
			)
			local isPreviewed = (previewedWeaponId == wId and previewedGrenadeId == nil)
			local reqLevel = ProgressionConfig.GetUnlockLevel(wId)
			local isUnlocked = ProgressionConfig.IsItemUnlocked(currentProfile.Level, wId)
			local wKills = currentProfile.WeaponKills[wId] or 0
			local mastery = ProgressionConfig.GetWeaponMastery(wKills)

			local card = Instance.new("TextButton")
			card.Size = UDim2.new(1, -8, 0, 102)
			card.BackgroundColor3 = if isPreviewed or isEquipped then Colors.BgElevated else Colors.BgPanel
			card.BackgroundTransparency = if isUnlocked then 0 else 0.35
			card.AutoButtonColor = false
			card.Text = ""
			card.BorderSizePixel = 0
			card.Parent = itemsScroll
			FlockoTheme.AddAccentBar(
				card,
				"Left",
				3,
				if isEquipped then Colors.HealthOk elseif isPreviewed then Colors.Accent elseif isUnlocked then Colors.Border else Colors.Danger
			)

			local badgeText = if not isUnlocked
				then string.format("VERROUILLÉ // NIVEAU %d REQUIS", reqLevel)
				elseif stats.Category == "Melee" then "CORPS À CORPS // VITESSE+"
				elseif stats.HasScope then "LUNETTE MIL-DOT"
				elseif stats.Pellets > 1 then tostring(stats.Pellets) .. " PLOMBS"
				else string.upper(stats.FireMode) .. " // IRON SIGHT"

			local nameLbl = FlockoTheme.MakeLabel(
				card,
				string.upper(stats.DisplayName),
				Fonts.Display,
				20,
				if isUnlocked then Colors.TextPrimary else Colors.TextMuted
			)
			nameLbl.Position = UDim2.fromOffset(14, 6)
			nameLbl.Size = UDim2.fromOffset(260, 24)

			local tagLbl = FlockoTheme.MakeLabel(
				card,
				badgeText,
				Fonts.Mono,
				10,
				if isUnlocked then Colors.Accent else Colors.Danger
			)
			tagLbl.Position = UDim2.fromOffset(14, 29)
			tagLbl.Size = UDim2.fromOffset(270, 14)

			local magText = if stats.Category == "Melee"
				then if isUnlocked
					then string.format("VITESSE %.0f  |  %d ÉLIM. (%s)", stats.SprintSpeed, wKills, mastery.Title)
					else string.format("VITESSE %.0f  |  PORTÉE %.1fm", stats.SprintSpeed, stats.Range)
				elseif isUnlocked then string.format("CHARG. %d  |  %d ÉLIM. (%s)", stats.MagazineSize, wKills, mastery.Title)
				else string.format("CHARG. %d  |  RÉSERVE %d", stats.MagazineSize, stats.MaxReserveAmmo)
			local magLbl = FlockoTheme.MakeLabel(
				card,
				magText,
				Fonts.Mono,
				10,
				if isUnlocked then mastery.Color else Colors.TextMuted
			)
			magLbl.Position = UDim2.fromOffset(14, 82)
			magLbl.Size = UDim2.fromOffset(340, 14)

			local dmgRatio = math.clamp((stats.Damage * stats.Pellets) / 110, 0.15, 1)
			local rpmRatio = math.clamp(stats.FireRateRPM / 1120, 0.1, 1)
			local rangeRatio = math.clamp(stats.Range / 600, 0.15, 1)
			local mobRatio = math.clamp(stats.SprintSpeed / 26, 0.2, 1)
			makeStatBar(card, "DÉGÂTS", dmgRatio, 14, 48)
			makeStatBar(card, "CADENCE", rpmRatio, 198, 48)
			makeStatBar(card, "PORTÉE", rangeRatio, 198, 65)
			makeStatBar(card, "MOBIL.", mobRatio, 14, 65)

			local equipBtn = Instance.new("TextButton")
			equipBtn.AnchorPoint = Vector2.new(1, 0.5)
			equipBtn.Position = UDim2.new(1, -14, 0.5, 0)
			equipBtn.Size = UDim2.fromOffset(118, 36)
			equipBtn.BackgroundColor3 = if not isUnlocked
				then Colors.BgDark
				elseif isEquipped then Colors.HealthOk
				else Colors.BgDark
			equipBtn.Font = Fonts.Mono
			equipBtn.TextSize = 11
			equipBtn.TextColor3 = if not isUnlocked
				then Colors.Danger
				elseif isEquipped then Colors.BgDark
				else Colors.TextPrimary
			equipBtn.Text = if not isUnlocked
				then string.format("NIV. %d", reqLevel)
				elseif isEquipped then "ÉQUIPÉE"
				else "ÉQUIPER"
			equipBtn.Active = isUnlocked
			equipBtn.BorderSizePixel = 0
			equipBtn.Parent = card

			card.MouseButton1Click:Connect(function()
				previewedGrenadeId = nil
				previewedWeaponId = wId
				AudioManager.Play2D("Equip")
				renderPreviewAndSkins()
				renderArsenalItems()
			end)

			if isUnlocked then
				equipBtn.MouseButton1Click:Connect(function()
					if stats.SlotType == "Secondary" then
						selectedLoadout.SecondaryId = wId
					elseif stats.SlotType == "Melee" then
						selectedLoadout.MeleeId = wId
					else
						selectedLoadout.PrimaryId = wId
					end
					previewedGrenadeId = nil
					previewedWeaponId = wId
					AudioManager.Play2D("Equip")
					selectLoadoutRemote:FireServer(selectedLoadout)
					updateLoadoutSummaries()
					renderPreviewAndSkins()
					renderArsenalItems()
				end)
			end
		end
	end
end

for _, cat in arsenalCategories do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 44)
	btn.BackgroundColor3 = Colors.BgPanel
	btn.Font = Fonts.Mono
	btn.TextSize = 11
	btn.TextColor3 = Colors.TextSecondary
	btn.Text = string.upper(cat.Label)
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Parent = categoryColumn

	local bar = FlockoTheme.AddAccentBar(btn, "Left", 3, Colors.Border)
	categoryButtons[cat.Id] = { Btn = btn, Bar = bar }

	btn.MouseButton1Click:Connect(function()
		selectedArsenalCategory = cat.Id
		AudioManager.Play2D("Equip")
		renderArsenalItems()
	end)
end

local function setArsenalOpen(open: boolean): ()
	isArsenalOpen = open
	arsenalPanel.Visible = open
	if currentPhase == "ModeSelect" then
		lobbyPanel.Visible = not open
		rankCard.Visible = not open
	end
	local snap = FPSState.Get()
	snap.IsArsenalOpen = open
	FPSState.Notify()
	if open then
		updateLoadoutSummaries()
		renderPreviewAndSkins()
		renderArsenalItems()
	end
end

openArsenalBtn.MouseButton1Click:Connect(function()
	AudioManager.Play2D("Equip")
	setArsenalOpen(true)
end)

closeArsenalBtn.MouseButton1Click:Connect(function()
	AudioManager.Play2D("Equip")
	selectLoadoutRemote:FireServer(selectedLoadout)
	setArsenalOpen(false)
end)

updateLoadoutSummaries()
renderPreviewAndSkins()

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
	"FLOKO WAR // DÉPLOIEMENT",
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
-- 3. SCOREBAR TACTIQUE ÉPURÉE FLOKO WAR (HAUT GAUCHE)
-- ============================================================
local scoreBar = Instance.new("Frame")
scoreBar.Name = "FlokoScoreBar"
scoreBar.Position = UDim2.fromOffset(26, 18)
scoreBar.Size = UDim2.fromOffset(296, 84)
scoreBar.BackgroundTransparency = 1
scoreBar.BorderSizePixel = 0
scoreBar.Visible = false
scoreBar.Parent = screenGui
FlockoTheme.AttachResponsiveScale(scoreBar)

local scoreBarAccent = FlockoTheme.AddAccentBar(scoreBar, "Left", 2, Colors.TeamTaskForce)

local topRowMode = FlockoTheme.MakeLabel(scoreBar, "FLOKO WAR // MME", Fonts.Mono, 10, Colors.Accent)
topRowMode.Position = UDim2.fromOffset(10, 4)
topRowMode.Size = UDim2.fromOffset(188, 15)
topRowMode.TextStrokeTransparency = 0.45

local timerLabel = FlockoTheme.MakeLabel(scoreBar, "05:00", Fonts.Mono, 14, Colors.TextPrimary, Enum.TextXAlignment.Right)
timerLabel.Position = UDim2.new(1, -84, 0, 2)
timerLabel.Size = UDim2.fromOffset(74, 18)
timerLabel.TextStrokeTransparency = 0.45

FlockoTheme.AddHairline(scoreBar, UDim2.fromOffset(10, 21), UDim2.new(1, -20, 0, 1), Colors.BorderStrong, 0.4)

local allyRowLabel = FlockoTheme.MakeLabel(scoreBar, "TF141", Fonts.Mono, 11, Colors.TeamTaskForce)
allyRowLabel.Position = UDim2.fromOffset(10, 26)
allyRowLabel.Size = UDim2.fromOffset(56, 18)
allyRowLabel.TextStrokeTransparency = 0.45

local allyBarBg = Instance.new("Frame")
allyBarBg.Position = UDim2.fromOffset(70, 33)
allyBarBg.Size = UDim2.fromOffset(166, 5)
allyBarBg.BackgroundColor3 = Colors.BgDark
allyBarBg.BackgroundTransparency = 0.45
allyBarBg.BorderSizePixel = 0
allyBarBg.Parent = scoreBar

local allyBarFill = Instance.new("Frame")
allyBarFill.Size = UDim2.fromScale(0, 1)
allyBarFill.BackgroundColor3 = Colors.TeamTaskForce
allyBarFill.BorderSizePixel = 0
allyBarFill.Parent = allyBarBg

local allyScoreLabel = FlockoTheme.MakeLabel(scoreBar, "0", Fonts.Display, 20, Colors.TextPrimary, Enum.TextXAlignment.Right)
allyScoreLabel.Position = UDim2.new(1, -54, 0, 23)
allyScoreLabel.Size = UDim2.fromOffset(44, 22)
allyScoreLabel.TextStrokeTransparency = 0.4

local enemyRowLabel = FlockoTheme.MakeLabel(scoreBar, "OPFOR", Fonts.Mono, 11, Colors.TeamOpFor)
enemyRowLabel.Position = UDim2.fromOffset(10, 48)
enemyRowLabel.Size = UDim2.fromOffset(56, 18)
enemyRowLabel.TextStrokeTransparency = 0.45

local enemyBarBg = Instance.new("Frame")
enemyBarBg.Position = UDim2.fromOffset(70, 55)
enemyBarBg.Size = UDim2.fromOffset(166, 5)
enemyBarBg.BackgroundColor3 = Colors.BgDark
enemyBarBg.BackgroundTransparency = 0.45
enemyBarBg.BorderSizePixel = 0
enemyBarBg.Parent = scoreBar

local enemyBarFill = Instance.new("Frame")
enemyBarFill.Size = UDim2.fromScale(0, 1)
enemyBarFill.BackgroundColor3 = Colors.TeamOpFor
enemyBarFill.BorderSizePixel = 0
enemyBarFill.Parent = enemyBarBg

local enemyScoreLabel = FlockoTheme.MakeLabel(scoreBar, "0", Fonts.Display, 20, Colors.TextSecondary, Enum.TextXAlignment.Right)
enemyScoreLabel.Position = UDim2.new(1, -54, 0, 45)
enemyScoreLabel.Size = UDim2.fromOffset(44, 22)
enemyScoreLabel.TextStrokeTransparency = 0.4

local scoreFooterLabel = FlockoTheme.MakeLabel(scoreBar, "[TAB] SCORES | [M] ARSENAL | LIMITE 40", Fonts.Mono, 10, Colors.TextSecondary)
scoreFooterLabel.Position = UDim2.fromOffset(10, 68)
scoreFooterLabel.Size = UDim2.new(1, -18, 0, 14)
scoreFooterLabel.TextStrokeTransparency = 0.5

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
	local grenadeStats = WeaponConfig.GetGrenadeById(payload.WeaponId)
	local weaponTag = if weaponStats ~= nil
		then weaponStats.Id
		elseif grenadeStats ~= nil then grenadeStats.Id
		else payload.WeaponId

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
-- 6. TABLEAU DES SCORES FLOCKO WAR (TOUCHE TAB)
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

local sbHeader = Instance.new("Frame")
sbHeader.Name = "Header"
sbHeader.Size = UDim2.new(1, 0, 0, 78)
sbHeader.BackgroundColor3 = Colors.BgPanel
sbHeader.BackgroundTransparency = 0.05
sbHeader.BorderSizePixel = 0
sbHeader.Parent = scoreboardRoot

FlockoTheme.AddHairline(sbHeader, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.BorderStrong, 0.2)

local sbBrandLabel = FlockoTheme.MakeLabel(
	sbHeader,
	"FLOKO WAR // MATCH À MORT PAR ÉQUIPE",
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
	local lvlPrefix = string.format("[%d] ", entry.Level or 1)
	local nameLbl = FlockoTheme.MakeLabel(row, lvlPrefix .. entry.Name .. suffix, Fonts.Mono, 11, textColor)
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
	local lvlPrefix = string.format("[%d] ", entry.Level or 1)
	local nameLbl = FlockoTheme.MakeLabel(row, lvlPrefix .. entry.Name .. suffix, Fonts.Mono, 12, textColor)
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
	if state.Mode == "ZOMBIES" then
		sbCenterMeta.Text = string.format("MANCHE %d  |  ZOMBIES RESTANTS : %d", math.max(1, state.ZombieWave), state.ZombiesRemaining)
	else
		sbCenterMeta.Text = string.format("%s  |  LIMITE %d ÉLIM.", formatClock(state.TimeRemaining), state.ScoreLimit)
	end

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
-- 8. SYNCHRONISATION SERVEUR & ENTRÉES TAB / M (ARSENAL)
-- ============================================================
local function updateVisibilityAndHUD(state: MatchStatePayload): ()
	local phase = state.Phase
	currentPhase = phase

	lobbyOverlay.Visible = (phase == "ModeSelect")
	if phase == "ModeSelect" then
		lobbyPanel.Visible = not isArsenalOpen
		rankCard.Visible = not isArsenalOpen
	elseif phase == "MatchEnd" and isArsenalOpen then
		setArsenalOpen(false)
	end

	local showIntermission = (state.Mode == "ZOMBIES" and phase == "InProgress" and state.WaveIntermission > 0)
	countdownBanner.Visible = (phase == "Countdown") or showIntermission
	scoreBar.Visible = (phase == "InProgress" or phase == "Countdown") and not isArsenalOpen
	matchEndBanner.Visible = (phase == "MatchEnd")

	local shouldShowScoreboard = false
	if phase == "MatchEnd" then
		scoreboardRoot.Position = UDim2.fromScale(0.5, 0.565)
		shouldShowScoreboard = true
	else
		scoreboardRoot.Position = UDim2.fromScale(0.5, 0.5)
		shouldShowScoreboard = isTabHeld and (phase == "InProgress" or phase == "Countdown") and not isArsenalOpen
	end
	scoreboardRoot.Visible = shouldShowScoreboard

	if phase == "Countdown" then
		local modeDef = GameConfig.Modes[state.Mode]
		countdownTag.Text = "FLOKO WAR // DÉPLOIEMENT"
		countdownModeLabel.Text = string.upper(modeDef.DisplayName)
		countdownNumberLabel.Text = tostring(math.max(1, state.CountdownRemaining))
		if state.CountdownRemaining ~= lastCountdownSeen and state.CountdownRemaining > 0 then
			lastCountdownSeen = state.CountdownRemaining
			AudioManager.Play2D("CountdownTick")
		end
	elseif showIntermission then
		countdownTag.Text = string.format("VAGUE %d REPOUSSÉE (+%d $)", state.ZombieWave, GameConfig.Zombies.WaveClearBonus)
		countdownModeLabel.Text = "AMÉLIOREZ LE TASTY CROUSTY !"
		countdownNumberLabel.Text = tostring(state.WaveIntermission)
	elseif phase == "InProgress" and lastCountdownSeen ~= -1 then
		lastCountdownSeen = -1
		AudioManager.Play2D("MatchStart")
	end

	local modeDef = GameConfig.Modes[state.Mode]
	topRowMode.Text = string.format("%s // %s", FlockoTheme.GameTitle, modeDef.ShortName)
	if state.Mode == "ZOMBIES" then
		scoreFooterLabel.Text = "PADS TYCOON AU CENTRE | [E] MUR | [M] ARSENAL"
		timerLabel.Text = formatClock(state.TimeRemaining)
		timerLabel.TextColor3 = Colors.TextPrimary

		local waveNum = math.max(1, state.ZombieWave)
		local waveTotal = GameConfig.Zombies.BaseCount + (waveNum - 1) * GameConfig.Zombies.CountPerWave
		scoreBarAccent.BackgroundColor3 = Colors.Accent
		allyRowLabel.Text = "VAGUE"
		allyRowLabel.TextColor3 = Colors.HealthOk
		allyBarFill.BackgroundColor3 = Colors.HealthOk
		allyScoreLabel.Text = tostring(waveNum)
		allyBarFill.Size = UDim2.fromScale(math.clamp(state.ZombiesRemaining / math.max(1, waveTotal), 0, 1), 1)

		enemyRowLabel.Text = "CASH $"
		enemyRowLabel.TextColor3 = Colors.CoinGold
		enemyBarFill.BackgroundColor3 = Colors.CoinGold
		enemyScoreLabel.Text = tostring(zombiePoints) .. "$"
		enemyBarFill.Size = UDim2.fromScale(math.clamp(zombiePoints / 2200, 0.05, 1), 1)
	else
		scoreFooterLabel.Text = string.format("[TAB] SCORES | [M] ARSENAL | LIMITE %d", state.ScoreLimit)
		timerLabel.Text = formatClock(state.TimeRemaining)
		timerLabel.TextColor3 = if state.TimeRemaining <= 30 then Colors.Danger else Colors.TextPrimary
	end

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
	elseif state.Mode == "FFA" then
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
			"MVP : %s (%d ÉLIM.)  |  XP MATCH : +%d XP  |  NIV. %d (%s)",
			string.upper(state.MvpName),
			state.MvpKills,
			latestMatchXpEarned,
			currentProfile.Level,
			currentProfile.RankTitle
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
	if isArsenalOpen then
		WeaponViewport.StepRotation(mainPreviewHandle, dt, 0.55)
	end

	if scoreboardRoot.Visible then
		renderScoreboard()
	end
end

local function refreshRankCard(): ()
	rankCardLevel.Text = string.format("NIV. %d  //  %s", currentProfile.Level, currentProfile.RankTitle)
	if currentProfile.Level >= ProgressionConfig.MaxLevel then
		rankXpText.Text = "NIVEAU MAX"
	else
		rankXpText.Text = string.format("%d / %d XP", currentProfile.CurrentLevelXp, currentProfile.NextLevelXp)
	end
	rankBarFill.Size = UDim2.fromScale(currentProfile.ProgressRatio, 1)
	rankCoinsLabel.Text = string.format("FLOKO COINS : %d FC", currentProfile.FlokoCoins)

	local kd = if currentProfile.TotalDeaths > 0
		then (currentProfile.TotalKills / currentProfile.TotalDeaths)
		else currentProfile.TotalKills
	rankCareerLabel.Text = string.format(
		"ÉLIM. %d   |   VICTOIRES %d   |   K/D %.2f",
		currentProfile.TotalKills,
		currentProfile.TotalWins,
		kd
	)

	-- Trouve le prochain déblocage le plus proche
	local nextName: string? = nil
	local nextLvl = math.huge
	for itemId, reqLvl in ProgressionConfig.UnlockLevels do
		if reqLvl > currentProfile.Level and reqLvl < nextLvl then
			nextLvl = reqLvl
			local wStats = WeaponConfig.GetById(itemId)
			if wStats ~= nil then
				nextName = wStats.DisplayName
			else
				local gStats = WeaponConfig.GetGrenadeById(itemId)
				if gStats ~= nil then
					nextName = gStats.DisplayName
				end
			end
		end
	end

	if nextName ~= nil then
		rankNextUnlockLabel.Text = string.format("PROCHAIN DÉBLOCAGE : %s (NIV. %d)", string.upper(nextName), nextLvl)
		rankNextUnlockLabel.TextColor3 = Colors.HealthOk
	else
		rankNextUnlockLabel.Text = "ARSENAL COMPLET DÉBLOQUÉ"
		rankNextUnlockLabel.TextColor3 = Colors.Accent
	end
end

refreshRankCard()

progressionRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: ProgressionSyncPayload
	currentProfile = payload.Profile
	latestMatchXpEarned = payload.MatchXpEarned or 0

	-- Synchronise les skins équipés avec le viewmodel 1re personne
	local snap = FPSState.Get()
	table.clear(snap.EquippedSkins)
	for wId, sId in currentProfile.EquippedSkins do
		snap.EquippedSkins[wId] = WeaponConfig.GetSkinById(sId).Id
	end
	FPSState.Notify()

	refreshRankCard()
	if isArsenalOpen then
		updateLoadoutSummaries()
		renderPreviewAndSkins()
		renderArsenalItems()
	end
	if latestMatchState ~= nil and latestMatchState.Phase == "MatchEnd" then
		updateVisibilityAndHUD(latestMatchState)
	end
end)

zombiePointsRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: { Points: number?, Delta: number?, Reason: string? }
	if typeof(payload.Points) == "number" then
		zombiePoints = payload.Points
		if latestMatchState ~= nil then
			updateVisibilityAndHUD(latestMatchState)
		end
	end
	if typeof(payload.Delta) == "number" and payload.Delta ~= 0 then
		local sign = if payload.Delta > 0 then "+" else ""
		local color = if payload.Delta > 0 then Colors.Accent else Colors.HealthOk
		local deltaLbl = FlockoTheme.MakeLabel(
			scoreBar,
			string.format("%s%d $ (%s)", sign, payload.Delta, tostring(payload.Reason or "")),
			Fonts.Mono,
			11,
			color
		)
		deltaLbl.Position = UDim2.new(1, 10, 0, 48)
		deltaLbl.Size = UDim2.fromOffset(180, 18)
		task.delay(1.1, function()
			if deltaLbl.Parent == nil then
				return
			end
			local tw = TweenService:Create(deltaLbl, TweenInfo.new(0.25), { TextTransparency = 1 })
			tw:Play()
			tw.Completed:Once(function()
				if deltaLbl.Parent ~= nil then
					deltaLbl:Destroy()
				end
			end)
		end)
	elseif payload.Reason == "POINTS INSUFFISANTS" then
		local warnLbl = FlockoTheme.MakeLabel(scoreBar, "CASH INSUFFISANT", Fonts.Mono, 11, Colors.Danger)
		warnLbl.Position = UDim2.new(1, 10, 0, 48)
		warnLbl.Size = UDim2.fromOffset(180, 18)
		task.delay(1.2, function()
			if warnLbl.Parent ~= nil then
				warnLbl:Destroy()
			end
		end)
	end
end)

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

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if input.KeyCode == Enum.KeyCode.Tab then
		isTabHeld = true
		if (currentPhase == "InProgress" or currentPhase == "Countdown") and not isArsenalOpen then
			scoreboardRoot.Visible = true
			if scoreboardDirty then
				renderScoreboard()
			else
				updatePingReadout()
			end
		end
	elseif input.KeyCode == Enum.KeyCode.M and not gameProcessed then
		if currentPhase == "InProgress" or currentPhase == "Countdown" or currentPhase == "ModeSelect" then
			AudioManager.Play2D("Equip")
			setArsenalOpen(not isArsenalOpen)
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

RunService.RenderStepped:Connect(function(dt: number)
	local char = localPlayer.Character
	local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
	local isDeadInMatch = (currentPhase == "InProgress") and (char == nil or hum == nil or hum.Health <= 0)
	respawnBanner.Visible = isDeadInMatch and not isArsenalOpen

	if isArsenalOpen then
		WeaponViewport.StepRotation(mainPreviewHandle, dt, 0.55)
	end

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
