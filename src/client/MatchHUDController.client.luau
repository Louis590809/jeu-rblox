--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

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
local LobbyScene = require(script.Parent.LobbyScene)
local WeaponViewport = require(script.Parent.WeaponViewport)

type GameMode = GameConfig.GameMode
type BotDifficulty = GameConfig.BotDifficulty
type MatchPhase = GameConfig.MatchPhase
type TeamId = GameConfig.TeamId
type TeamPreference = GameConfig.TeamPreference
type LobbyTeamCountsPayload = GameConfig.LobbyTeamCountsPayload
type TeamSwitchFeedbackPayload = GameConfig.TeamSwitchFeedbackPayload
type MatchStatePayload = GameConfig.MatchStatePayload
type ScoreboardEntry = GameConfig.ScoreboardEntry
type KillFeedPayload = GameConfig.KillFeedPayload
type LoadoutPayload = WeaponConfig.LoadoutPayload
type ProgressionProfile = ProgressionConfig.ProgressionProfile
type ProgressionSyncPayload = ProgressionConfig.ProgressionSyncPayload

local Colors = FlockoTheme.Colors
local Fonts = FlockoTheme.Fonts
local upperFR = FlockoTheme.UpperFR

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
local selectTeamRemote = remotesFolder:WaitForChild("SelectTeamRequest") :: RemoteEvent
local lobbyTeamsRemote = remotesFolder:WaitForChild("LobbyTeamCountsUpdate") :: RemoteEvent
local teamSwitchFeedbackRemote = remotesFolder:WaitForChild("TeamSwitchFeedback") :: RemoteEvent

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
local selectedTeamPref: TeamPreference = "Auto"
local lobbyTeamCounts: LobbyTeamCountsPayload = { TaskForce = 0, OpFor = 0, Auto = 1 }
local isTeamSelectOpen = false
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

local function getEquippedSkinForWeapon(weaponId: WeaponConfig.WeaponId): WeaponConfig.WeaponSkinId
	local raw = currentProfile.EquippedSkins[weaponId]
	return WeaponConfig.GetSkinById(raw).Id
end

-- ============================================================
-- 1. LOBBY PRO STYLE COD / RIVALS (SCÈNE 3D AU CENTRE)
-- ============================================================
local lobbyOverlay = Instance.new("Frame")
lobbyOverlay.Name = "LobbyOverlay"
lobbyOverlay.Size = UDim2.fromScale(1, 1)
lobbyOverlay.BackgroundTransparency = 1
lobbyOverlay.BorderSizePixel = 0
lobbyOverlay.Parent = screenGui

if GameConfig.Branding.CoverImageId ~= "" then
	local coverImg = Instance.new("ImageLabel")
	coverImg.Name = "CoverArtwork"
	coverImg.Size = UDim2.fromScale(1, 1)
	coverImg.BackgroundTransparency = 1
	coverImg.Image = GameConfig.Branding.CoverImageId
	coverImg.ScaleType = Enum.ScaleType.Crop
	coverImg.ImageTransparency = 0.2
	coverImg.ZIndex = 0
	coverImg.Parent = lobbyOverlay
end

local topShade = Instance.new("Frame")
topShade.Size = UDim2.new(1, 0, 0, 110)
topShade.BackgroundColor3 = Color3.fromRGB(8, 9, 11)
topShade.BorderSizePixel = 0
topShade.ZIndex = 1
topShade.Parent = lobbyOverlay
local topShadeGrad = Instance.new("UIGradient")
topShadeGrad.Rotation = 90
topShadeGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.25),
	NumberSequenceKeypoint.new(1, 1),
})
topShadeGrad.Parent = topShade

local bottomShade = Instance.new("Frame")
bottomShade.AnchorPoint = Vector2.new(0, 1)
bottomShade.Position = UDim2.fromScale(0, 1)
bottomShade.Size = UDim2.new(1, 0, 0, 190)
bottomShade.BackgroundColor3 = Color3.fromRGB(8, 9, 11)
bottomShade.BorderSizePixel = 0
bottomShade.ZIndex = 1
bottomShade.Parent = lobbyOverlay
local bottomShadeGrad = Instance.new("UIGradient")
bottomShadeGrad.Rotation = 90
bottomShadeGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(1, 0.12),
})
bottomShadeGrad.Parent = bottomShade

-- Barre de navigation supérieure épurée
local topNavBar = Instance.new("Frame")
topNavBar.Name = "TopNavBar"
topNavBar.Position = UDim2.fromOffset(0, 14)
topNavBar.Size = UDim2.new(1, 0, 0, 56)
topNavBar.BackgroundTransparency = 1
topNavBar.ZIndex = 3
topNavBar.Parent = lobbyOverlay

local navLeft = Instance.new("Frame")
navLeft.Position = UDim2.fromOffset(36, 0)
navLeft.Size = UDim2.fromOffset(480, 56)
navLeft.BackgroundTransparency = 1
navLeft.Parent = topNavBar
FlockoTheme.AttachResponsiveScale(navLeft)

local logoAccent = Instance.new("Frame")
logoAccent.AnchorPoint = Vector2.new(0, 0.5)
logoAccent.Position = UDim2.new(0, 0, 0.5, 0)
logoAccent.Size = UDim2.fromOffset(4, 30)
logoAccent.BackgroundColor3 = Colors.Accent
logoAccent.BorderSizePixel = 0
logoAccent.Parent = navLeft

local logoTitle = FlockoTheme.MakeLabel(navLeft, FlockoTheme.GameTitle, Fonts.Display, 34, Colors.TextPrimary)
logoTitle.Position = UDim2.fromOffset(14, 6)
logoTitle.Size = UDim2.fromOffset(164, 42)
logoTitle.TextStrokeTransparency = 0.5

local playTabBtn = Instance.new("TextButton")
playTabBtn.Position = UDim2.fromOffset(196, 10)
playTabBtn.Size = UDim2.fromOffset(104, 36)
playTabBtn.Font = Fonts.Bold
playTabBtn.TextSize = 14
playTabBtn.TextColor3 = Colors.TextPrimary
playTabBtn.Text = "JOUER"
playTabBtn.Parent = navLeft
local playTabStyle = FlockoTheme.StyleButton(playTabBtn, "Tab", "Bottom")

local arsenalTabBtn = Instance.new("TextButton")
arsenalTabBtn.Position = UDim2.fromOffset(308, 10)
arsenalTabBtn.Size = UDim2.fromOffset(118, 36)
arsenalTabBtn.Font = Fonts.Bold
arsenalTabBtn.TextSize = 14
arsenalTabBtn.TextColor3 = Colors.TextSecondary
arsenalTabBtn.Text = "ARSENAL"
arsenalTabBtn.Parent = navLeft
local arsenalTabStyle = FlockoTheme.StyleButton(arsenalTabBtn, "Tab", "Bottom")

-- Pilule Opérateur compacte en haut à droite (Niveau + XP + Floko Coins)
local profilePill = Instance.new("Frame")
profilePill.Name = "OperatorPill"
profilePill.AnchorPoint = Vector2.new(1, 0)
profilePill.Position = UDim2.new(1, -36, 0, 8)
profilePill.Size = UDim2.fromOffset(312, 46)
profilePill.Parent = topNavBar
FlockoTheme.StyleSurface(profilePill, 0.24)
FlockoTheme.AttachResponsiveScale(profilePill)

local lvlBadge = Instance.new("Frame")
lvlBadge.Size = UDim2.fromOffset(48, 46)
lvlBadge.BackgroundColor3 = Colors.Accent
lvlBadge.BorderSizePixel = 0
lvlBadge.Parent = profilePill

local lvlBadgeText = FlockoTheme.MakeLabel(lvlBadge, "1", Fonts.Display, 26, Colors.BgDark, Enum.TextXAlignment.Center)
lvlBadgeText.Size = UDim2.fromScale(1, 1)

local rankTitleLbl = FlockoTheme.MakeLabel(profilePill, "RECRUE", Fonts.Bold, 14, Colors.TextPrimary)
rankTitleLbl.Position = UDim2.fromOffset(58, 7)
rankTitleLbl.Size = UDim2.fromOffset(132, 18)

local xpBarBg = Instance.new("Frame")
xpBarBg.Position = UDim2.fromOffset(58, 30)
xpBarBg.Size = UDim2.fromOffset(132, 4)
xpBarBg.BackgroundColor3 = Colors.BgDark
xpBarBg.BorderSizePixel = 0
xpBarBg.Parent = profilePill

local xpBarFill = Instance.new("Frame")
xpBarFill.Size = UDim2.fromScale(0, 1)
xpBarFill.BackgroundColor3 = Colors.Accent
xpBarFill.BorderSizePixel = 0
xpBarFill.Parent = xpBarBg

FlockoTheme.AddHairline(profilePill, UDim2.fromOffset(200, 10), UDim2.fromOffset(1, 26), Colors.Border, 0.3)

local coinValueLbl = FlockoTheme.MakeLabel(
	profilePill,
	"250 FC",
	Fonts.Display,
	22,
	Colors.CoinGold,
	Enum.TextXAlignment.Right
)
coinValueLbl.Position = UDim2.fromOffset(208, 8)
coinValueLbl.Size = UDim2.fromOffset(92, 28)

-- Dock bas-gauche : choix d'équipe (MME) + options compactes + 3 cartes de mode
local modeDock = Instance.new("Frame")
modeDock.Name = "ModeDock"
modeDock.AnchorPoint = Vector2.new(0, 1)
modeDock.Position = UDim2.new(0, 36, 1, -30)
modeDock.Size = UDim2.fromOffset(566, 174)
modeDock.BackgroundTransparency = 1
modeDock.ZIndex = 3
modeDock.Parent = lobbyOverlay
FlockoTheme.AttachResponsiveScale(modeDock)

local teamRow = Instance.new("Frame")
teamRow.Name = "TeamOptions"
teamRow.Position = UDim2.fromOffset(0, 0)
teamRow.Size = UDim2.new(1, 0, 0, 32)
teamRow.BackgroundTransparency = 1
teamRow.Parent = modeDock

local optionsRow = Instance.new("Frame")
optionsRow.Name = "QuickOptions"
optionsRow.Position = UDim2.fromOffset(0, 40)
optionsRow.Size = UDim2.new(1, 0, 0, 34)
optionsRow.BackgroundTransparency = 1
optionsRow.Parent = modeDock

type StyledChoice = {
	Btn: TextButton,
	Style: FlockoTheme.ProButtonStyle,
}
local countButtons: { [number]: StyledChoice } = {}
local diffButtons: { [string]: StyledChoice } = {}
local lobbyTeamButtons: { [TeamPreference]: StyledChoice } = {}

local refreshLobbyVisuals: () -> ()

local teamRowLabel = FlockoTheme.MakeLabel(teamRow, "CAMP", Fonts.Bold, 11, Colors.TextMuted)
teamRowLabel.Position = UDim2.fromOffset(0, 0)
teamRowLabel.Size = UDim2.fromOffset(46, 32)

local lobbyTeamSpecs: { { Id: TeamPreference, Width: number, Label: string } } = {
	{ Id = "Auto", Width = 104, Label = "AUTO" },
	{ Id = "TaskForce", Width = 136, Label = "TF141" },
	{ Id = "OpFor", Width = 136, Label = "OPFOR" },
}
local teamBtnX = 50
for _, spec in lobbyTeamSpecs do
	local btn = Instance.new("TextButton")
	btn.Name = "Team_" .. spec.Id
	btn.Position = UDim2.fromOffset(teamBtnX, 0)
	btn.Size = UDim2.fromOffset(spec.Width, 30)
	btn.Font = Fonts.Bold
	btn.TextSize = 12
	btn.TextColor3 = Colors.TextSecondary
	btn.Text = spec.Label
	btn.Parent = teamRow
	local st = FlockoTheme.StyleButton(btn, "Default", "Bottom")
	lobbyTeamButtons[spec.Id] = { Btn = btn, Style = st }
	teamBtnX += spec.Width + 6

	btn.MouseButton1Click:Connect(function()
		selectedTeamPref = spec.Id
		AudioManager.Play2D("Equip")
		selectTeamRemote:FireServer(spec.Id)
		refreshLobbyVisuals()
	end)
end

local countX = 0
for _, countVal in GameConfig.CombatantOptions do
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.fromOffset(countX, 0)
	btn.Size = UDim2.fromOffset(42, 32)
	btn.Font = Fonts.Display
	btn.TextSize = 18
	btn.TextColor3 = Colors.TextPrimary
	btn.Text = tostring(countVal)
	btn.Parent = optionsRow
	local st = FlockoTheme.StyleButton(btn, "Default", "Bottom")
	countButtons[countVal] = { Btn = btn, Style = st }
	countX += 46

	btn.MouseButton1Click:Connect(function()
		selectedCombatants = countVal
		AudioManager.Play2D("Equip")
		refreshLobbyVisuals()
	end)
end

local diffOrder: { BotDifficulty } = { "Recruit", "Regular", "Veteran" }
local diffX = countX + 14
for _, diffId in diffOrder do
	local def = GameConfig.Difficulties[diffId]
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.fromOffset(diffX, 0)
	btn.Size = UDim2.fromOffset(94, 32)
	btn.Font = Fonts.Bold
	btn.TextSize = 12
	btn.TextColor3 = Colors.TextPrimary
	btn.Text = upperFR(def.DisplayName)
	btn.Parent = optionsRow
	local st = FlockoTheme.StyleButton(btn, "Default", "Bottom")
	diffButtons[diffId] = { Btn = btn, Style = st }
	diffX += 98

	btn.MouseButton1Click:Connect(function()
		selectedDifficulty = diffId
		AudioManager.Play2D("Equip")
		refreshLobbyVisuals()
	end)
end

type ModeCardRef = {
	Btn: TextButton,
	Style: FlockoTheme.ProButtonStyle,
	Tag: TextLabel,
	Title: TextLabel,
	Meta: TextLabel,
}
local modeButtons: { [string]: ModeCardRef } = {}

local modeCardsSpec: { { Id: GameMode, Tag: string, Title: string, Meta: string } } = {
	{ Id = "TDM", Tag = "5V5", Title = "MME", Meta = "40 ÉLIM." },
	{ Id = "FFA", Tag = "SOLO", Title = "MÊLÉE GÉNÉRALE", Meta = "25 ÉLIM." },
	{ Id = "ZOMBIES", Tag = "TYCOON", Title = "TASTY CROUSTY", Meta = "VAGUES FLOKOS" },
}

for idx, spec in modeCardsSpec do
	local btn = Instance.new("TextButton")
	btn.Name = "Mode_" .. spec.Id
	btn.Position = UDim2.fromOffset((idx - 1) * 190, 86)
	btn.Size = UDim2.fromOffset(180, 86)
	btn.Text = ""
	btn.Parent = modeDock
	local st = FlockoTheme.StyleButton(btn, "Default", "Top")

	local tag = FlockoTheme.MakeLabel(btn, spec.Tag, Fonts.Bold, 11, Colors.Accent)
	tag.Position = UDim2.fromOffset(14, 12)
	tag.Size = UDim2.fromOffset(100, 14)

	local title = FlockoTheme.MakeLabel(btn, spec.Title, Fonts.Display, 24, Colors.TextPrimary)
	title.Position = UDim2.fromOffset(14, 28)
	title.Size = UDim2.new(1, -24, 0, 28)

	local meta = FlockoTheme.MakeLabel(btn, spec.Meta, Fonts.Body, 12, Colors.TextSecondary)
	meta.Position = UDim2.fromOffset(14, 60)
	meta.Size = UDim2.new(1, -24, 0, 16)

	modeButtons[spec.Id] = { Btn = btn, Style = st, Tag = tag, Title = title, Meta = meta }

	btn.MouseButton1Click:Connect(function()
		selectedMode = spec.Id
		selectedCombatants = GameConfig.Modes[spec.Id].DefaultCombatants
		AudioManager.Play2D("Equip")
		refreshLobbyVisuals()
	end)
end

-- Dock bas-droite : Puce classe équipée + Gros bouton JOUER
local playDock = Instance.new("Frame")
playDock.Name = "PlayDock"
playDock.AnchorPoint = Vector2.new(1, 1)
playDock.Position = UDim2.new(1, -36, 1, -30)
playDock.Size = UDim2.fromOffset(290, 108)
playDock.BackgroundTransparency = 1
playDock.ZIndex = 3
playDock.Parent = lobbyOverlay
FlockoTheme.AttachResponsiveScale(playDock)

local classChipBtn = Instance.new("TextButton")
classChipBtn.Name = "ClassChip"
classChipBtn.Position = UDim2.fromOffset(0, 0)
classChipBtn.Size = UDim2.new(1, 0, 0, 38)
classChipBtn.Text = ""
classChipBtn.Parent = playDock
FlockoTheme.StyleButton(classChipBtn, "Default", "Left")

local classSummaryText = FlockoTheme.MakeLabel(
	classChipBtn,
	"M4A1  •  GLOCK 19  •  KNIFE",
	Fonts.Bold,
	13,
	Colors.TextPrimary,
	Enum.TextXAlignment.Center
)
classSummaryText.Size = UDim2.fromScale(1, 1)

local launchBtn = Instance.new("TextButton")
launchBtn.Name = "LaunchMatchButton"
launchBtn.Position = UDim2.fromOffset(0, 48)
launchBtn.Size = UDim2.new(1, 0, 0, 60)
launchBtn.Font = Fonts.Display
launchBtn.TextSize = 30
launchBtn.TextColor3 = Colors.BgDark
launchBtn.Text = "JOUER"
launchBtn.Parent = playDock
FlockoTheme.StyleButton(launchBtn, "Primary")

launchBtn.MouseButton1Click:Connect(function()
	AudioManager.Play2D("MatchStart")
	startMatchRemote:FireServer({
		Mode = selectedMode,
		TotalCombatants = selectedCombatants,
		Difficulty = selectedDifficulty,
	})
end)

refreshLobbyVisuals = function(): ()
	local isCrousty = (selectedMode == "ZOMBIES")
	local isTdm = (selectedMode == "TDM")
	teamRow.Visible = isTdm
	optionsRow.Visible = not isCrousty

	local autoItem = lobbyTeamButtons["Auto"]
	if autoItem ~= nil then
		local active = (selectedTeamPref == "Auto")
		autoItem.Style.SetActive(active)
		autoItem.Btn.TextColor3 = if active then Colors.Accent else Colors.TextSecondary
		autoItem.Btn.Text = if lobbyTeamCounts.Auto > 0
			then string.format("AUTO • %d", lobbyTeamCounts.Auto)
			else "AUTO"
	end

	local tfItem = lobbyTeamButtons["TaskForce"]
	if tfItem ~= nil then
		local active = (selectedTeamPref == "TaskForce")
		tfItem.Style.SetActive(active)
		tfItem.Btn.TextColor3 = if active then Colors.TeamTaskForce else Colors.TextSecondary
		tfItem.Btn.Text = string.format("TF141 • %d", lobbyTeamCounts.TaskForce)
	end

	local opItem = lobbyTeamButtons["OpFor"]
	if opItem ~= nil then
		local active = (selectedTeamPref == "OpFor")
		opItem.Style.SetActive(active)
		opItem.Btn.TextColor3 = if active then Colors.TeamOpFor else Colors.TextSecondary
		opItem.Btn.Text = string.format("OPFOR • %d", lobbyTeamCounts.OpFor)
	end

	for modeId, item in modeButtons do
		local active = (selectedMode == modeId)
		item.Style.SetActive(active)
		item.Title.TextColor3 = if active then Colors.TextPrimary else Colors.TextSecondary
		item.Tag.TextColor3 = if active then Colors.Accent else Colors.TextMuted
	end

	for countVal, item in countButtons do
		local active = (selectedCombatants == countVal)
		item.Style.SetActive(active)
		item.Btn.TextColor3 = if active then Colors.Accent else Colors.TextSecondary
	end

	for diffId, item in diffButtons do
		local active = (selectedDifficulty == diffId)
		item.Style.SetActive(active)
		item.Btn.TextColor3 = if active then Colors.Accent else Colors.TextSecondary
	end

	launchBtn.Text = if isCrousty then "DÉFENDRE LE TASTY" else "JOUER"
end

refreshLobbyVisuals()

-- ============================================================
-- 1B. ARSENAL 3D UNIFIÉ (MÊME STYLE PRO + COUTEAUX + SKINS)
-- ============================================================
local arsenalPanel = Instance.new("Frame")
arsenalPanel.Name = "ArsenalPanel"
arsenalPanel.AnchorPoint = Vector2.new(0.5, 0.5)
arsenalPanel.Position = UDim2.fromScale(0.5, 0.52)
arsenalPanel.Size = UDim2.fromOffset(1060, 560)
arsenalPanel.Visible = false
arsenalPanel.ZIndex = 20
arsenalPanel.Parent = screenGui
FlockoTheme.StyleSurface(arsenalPanel, 0.08, Colors.BorderStrong, 0.45)
FlockoTheme.AttachResponsiveScale(arsenalPanel)
FlockoTheme.AddAccentBar(arsenalPanel, "Top", 3, Colors.Accent)

local arsenalHeader = Instance.new("Frame")
arsenalHeader.Size = UDim2.new(1, 0, 0, 58)
arsenalHeader.BackgroundColor3 = Colors.BgDark
arsenalHeader.BackgroundTransparency = 0.25
arsenalHeader.BorderSizePixel = 0
arsenalHeader.Parent = arsenalPanel
FlockoTheme.AddHairline(arsenalHeader, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.Border, 0.35)

local arsenalTitle = FlockoTheme.MakeLabel(arsenalHeader, "ARSENAL", Fonts.Display, 30, Colors.TextPrimary)
arsenalTitle.Position = UDim2.fromOffset(22, 12)
arsenalTitle.Size = UDim2.fromOffset(180, 34)

local arsenalCoinsLabel = FlockoTheme.MakeLabel(
	arsenalHeader,
	"250 FC",
	Fonts.Display,
	24,
	Colors.CoinGold,
	Enum.TextXAlignment.Right
)
arsenalCoinsLabel.AnchorPoint = Vector2.new(1, 0.5)
arsenalCoinsLabel.Position = UDim2.new(1, -168, 0.5, 0)
arsenalCoinsLabel.Size = UDim2.fromOffset(180, 30)

local closeArsenalBtn = Instance.new("TextButton")
closeArsenalBtn.AnchorPoint = Vector2.new(1, 0.5)
closeArsenalBtn.Position = UDim2.new(1, -18, 0.5, 0)
closeArsenalBtn.Size = UDim2.fromOffset(132, 38)
closeArsenalBtn.Font = Fonts.Display
closeArsenalBtn.TextSize = 20
closeArsenalBtn.TextColor3 = Colors.BgDark
closeArsenalBtn.Text = "VALIDER"
closeArsenalBtn.Parent = arsenalHeader
FlockoTheme.StyleButton(closeArsenalBtn, "Primary")

-- 4 vignettes 3D de la classe équipée ([1], [2], [3] Couteau, [G] Grenade)
local equippedStrip = Instance.new("Frame")
equippedStrip.Position = UDim2.fromOffset(18, 68)
equippedStrip.Size = UDim2.new(1, -36, 0, 76)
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
	btn.Size = UDim2.new(0.25, -7, 1, 0)
	btn.Text = ""
	btn.Parent = equippedStrip
	FlockoTheme.StyleButton(btn, "Default", "Left")

	local vpHandle = WeaponViewport.Create(btn, "SlotThumb_" .. tostring(slotIdx), UDim2.fromOffset(6, 4), UDim2.fromOffset(88, 68))

	local tagLbl = FlockoTheme.MakeLabel(btn, slotTag, Fonts.Bold, 10, Colors.Accent)
	tagLbl.Position = UDim2.fromOffset(98, 10)
	tagLbl.Size = UDim2.new(1, -104, 0, 14)

	local nameLbl = FlockoTheme.MakeLabel(btn, "-", Fonts.Display, 19, Colors.TextPrimary)
	nameLbl.Position = UDim2.fromOffset(98, 25)
	nameLbl.Size = UDim2.new(1, -104, 0, 22)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local skinLbl = FlockoTheme.MakeLabel(btn, "STANDARD", Fonts.Body, 10, Colors.TextSecondary)
	skinLbl.Position = UDim2.fromOffset(98, 50)
	skinLbl.Size = UDim2.new(1, -104, 0, 14)

	return {
		Btn = btn,
		Viewport = vpHandle,
		NameLbl = nameLbl,
		SkinLbl = skinLbl,
	}
end

local primaryThumb = makeEquippedThumb(1, "1 • PRINCIPALE", 0, 0)
local secondaryThumb = makeEquippedThumb(2, "2 • SECONDAIRE", 0.25, 2)
local meleeThumb = makeEquippedThumb(3, "3 • COUTEAU", 0.5, 4)
local grenadeThumb = makeEquippedThumb(4, "G • GRENADE", 0.75, 6)

-- Catégories à gauche
local categoryColumn = Instance.new("Frame")
categoryColumn.Position = UDim2.fromOffset(18, 156)
categoryColumn.Size = UDim2.fromOffset(156, 386)
categoryColumn.BackgroundTransparency = 1
categoryColumn.Parent = arsenalPanel

local catLayout = Instance.new("UIListLayout")
catLayout.Padding = UDim.new(0, 5)
catLayout.Parent = categoryColumn

local arsenalCategories = {
	{ Id = "AssaultRifle", Label = "FUSILS" },
	{ Id = "SMG", Label = "SMG" },
	{ Id = "Sniper", Label = "SNIPERS" },
	{ Id = "Shotgun", Label = "POMPES" },
	{ Id = "Pistol", Label = "PISTOLETS" },
	{ Id = "Melee", Label = "COUTEAUX" },
	{ Id = "Grenades", Label = "GRENADES" },
}

local categoryButtons: { [string]: StyledChoice } = {}

-- Liste centrale des armes
local itemsScroll = Instance.new("ScrollingFrame")
itemsScroll.Position = UDim2.fromOffset(186, 156)
itemsScroll.Size = UDim2.fromOffset(516, 386)
itemsScroll.BackgroundTransparency = 1
itemsScroll.BorderSizePixel = 0
itemsScroll.ScrollBarThickness = 3
itemsScroll.ScrollBarImageColor3 = Colors.BorderStrong
itemsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
itemsScroll.CanvasSize = UDim2.fromOffset(0, 0)
itemsScroll.Parent = arsenalPanel

local itemsLayout = Instance.new("UIListLayout")
itemsLayout.Padding = UDim.new(0, 8)
itemsLayout.Parent = itemsScroll

-- Panneau droit : Grand aperçu 3D rotatif + 6 Skins en Floko Coins
local previewPanel = Instance.new("Frame")
previewPanel.Position = UDim2.fromOffset(714, 156)
previewPanel.Size = UDim2.fromOffset(328, 386)
previewPanel.Parent = arsenalPanel
FlockoTheme.StyleSurface(previewPanel, 0.22)

local previewTitleLbl = FlockoTheme.MakeLabel(previewPanel, "M4A1 TACTICAL", Fonts.Display, 24, Colors.TextPrimary)
previewTitleLbl.Position = UDim2.fromOffset(14, 10)
previewTitleLbl.Size = UDim2.new(1, -28, 0, 26)

local mainViewportFrame = Instance.new("Frame")
mainViewportFrame.Position = UDim2.fromOffset(12, 42)
mainViewportFrame.Size = UDim2.new(1, -24, 0, 178)
mainViewportFrame.BackgroundColor3 = Colors.BgDark
mainViewportFrame.BackgroundTransparency = 0.25
mainViewportFrame.BorderSizePixel = 0
mainViewportFrame.Parent = previewPanel

local mainPreviewHandle = WeaponViewport.Create(mainViewportFrame, "MainWeapon3D", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

local skinSecLbl = FlockoTheme.MakeLabel(previewPanel, "SKINS", Fonts.Bold, 12, Colors.Accent)
skinSecLbl.Position = UDim2.fromOffset(14, 228)
skinSecLbl.Size = UDim2.new(1, -28, 0, 16)

local skinGrid = Instance.new("Frame")
skinGrid.Position = UDim2.fromOffset(14, 248)
skinGrid.Size = UDim2.new(1, -28, 0, 128)
skinGrid.BackgroundTransparency = 1
skinGrid.Parent = previewPanel

local skinGridLayout = Instance.new("UIGridLayout")
skinGridLayout.CellSize = UDim2.fromOffset(146, 38)
skinGridLayout.CellPadding = UDim2.fromOffset(8, 6)
skinGridLayout.Parent = skinGrid

local renderPreviewAndSkins: () -> ()

local function updateLoadoutSummaries(): ()
	local pStats = WeaponConfig.Weapons[selectedLoadout.PrimaryId]
	local sStats = WeaponConfig.Weapons[selectedLoadout.SecondaryId]
	local mStats = WeaponConfig.Weapons[selectedLoadout.MeleeId]
	local gStats = WeaponConfig.Grenades[selectedLoadout.GrenadeId]
	classSummaryText.Text = string.format("%s  •  %s  •  %s", upperFR(pStats.Id), upperFR(sStats.Id), upperFR(mStats.Id))

	local pSkin = getEquippedSkinForWeapon(selectedLoadout.PrimaryId)
	local sSkin = getEquippedSkinForWeapon(selectedLoadout.SecondaryId)
	local mSkin = getEquippedSkinForWeapon(selectedLoadout.MeleeId)

	primaryThumb.NameLbl.Text = upperFR(pStats.DisplayName)
	primaryThumb.SkinLbl.Text = upperFR(WeaponConfig.GetSkinById(pSkin).DisplayName)
	WeaponViewport.ShowWeapon(primaryThumb.Viewport, selectedLoadout.PrimaryId, pSkin)

	secondaryThumb.NameLbl.Text = upperFR(sStats.DisplayName)
	secondaryThumb.SkinLbl.Text = upperFR(WeaponConfig.GetSkinById(sSkin).DisplayName)
	WeaponViewport.ShowWeapon(secondaryThumb.Viewport, selectedLoadout.SecondaryId, sSkin)

	meleeThumb.NameLbl.Text = upperFR(mStats.DisplayName)
	meleeThumb.SkinLbl.Text = upperFR(WeaponConfig.GetSkinById(mSkin).DisplayName)
	WeaponViewport.ShowWeapon(meleeThumb.Viewport, selectedLoadout.MeleeId, mSkin)

	grenadeThumb.NameLbl.Text = upperFR(gStats.DisplayName)
	grenadeThumb.SkinLbl.Text = "X" .. tostring(gStats.MaxCount)
	WeaponViewport.ShowGrenade(grenadeThumb.Viewport, selectedLoadout.GrenadeId)

	arsenalCoinsLabel.Text = string.format("%d FC", currentProfile.FlokoCoins)
	LobbyScene.SetEquippedWeapon(selectedLoadout.PrimaryId, pSkin)
end

renderPreviewAndSkins = function(): ()
	for _, child in skinGrid:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	arsenalCoinsLabel.Text = string.format("%d FC", currentProfile.FlokoCoins)

	if previewedGrenadeId ~= nil then
		local gStats = WeaponConfig.Grenades[previewedGrenadeId]
		previewTitleLbl.Text = upperFR(gStats.DisplayName)
		skinSecLbl.Text = "GRENADE"
		WeaponViewport.ShowGrenade(mainPreviewHandle, previewedGrenadeId)
		return
	end

	local wId = previewedWeaponId or selectedLoadout.PrimaryId
	local wStats = WeaponConfig.Weapons[wId]
	local activeSkinId = getEquippedSkinForWeapon(wId)
	previewTitleLbl.Text = upperFR(wStats.DisplayName)
	skinSecLbl.Text = "SKINS • " .. upperFR(wStats.Id)
	WeaponViewport.ShowWeapon(mainPreviewHandle, wId, activeSkinId)

	for _, skinId in WeaponConfig.SkinCatalog do
		local skin = WeaponConfig.Skins[skinId]
		local isOwned = (skin.PriceCoins <= 0) or (currentProfile.OwnedSkins[skinId] == true)
		local isEquipped = (activeSkinId == skinId)
		local canAfford = currentProfile.FlokoCoins >= skin.PriceCoins

		local btn = Instance.new("TextButton")
		btn.Text = ""
		btn.Parent = skinGrid
		local st = FlockoTheme.StyleButton(btn, "Default")
		st.SetActive(isEquipped)

		local swatchColor = skin.AccentColor or skin.PrimaryColor or Colors.BorderStrong
		FlockoTheme.AddAccentBar(btn, "Left", 5, swatchColor)

		local sName = FlockoTheme.MakeLabel(
			btn,
			upperFR(skin.DisplayName),
			Fonts.Bold,
			12,
			if isEquipped then Colors.Accent else Colors.TextPrimary
		)
		sName.Position = UDim2.fromOffset(12, 4)
		sName.Size = UDim2.new(1, -16, 0, 15)

		local statusStr = if isEquipped
			then "ACTIF"
			elseif isOwned then "POSSÉDÉ"
			else string.format("%d FC", skin.PriceCoins)
		local statusCol = if isEquipped
			then Colors.HealthOk
			elseif isOwned then Colors.TextSecondary
			elseif canAfford then Colors.CoinGold
			else Colors.Danger

		local sPrice = FlockoTheme.MakeLabel(btn, statusStr, Fonts.Body, 11, statusCol)
		sPrice.Position = UDim2.fromOffset(12, 20)
		sPrice.Size = UDim2.new(1, -16, 0, 14)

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

meleeThumb.Btn.MouseButton1Click:Connect(function()
	previewedGrenadeId = nil
	previewedWeaponId = selectedLoadout.MeleeId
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
	local lbl = FlockoTheme.MakeLabel(parent, label, Fonts.Body, 11, Colors.TextMuted)
	lbl.Position = UDim2.fromOffset(posX, posY)
	lbl.Size = UDim2.fromOffset(56, 14)

	local bg = Instance.new("Frame")
	bg.Position = UDim2.fromOffset(posX + 58, posY + 4)
	bg.Size = UDim2.fromOffset(90, 5)
	bg.BackgroundColor3 = Colors.BgDark
	bg.BorderSizePixel = 0
	bg.Parent = parent

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(ratio, 0.08, 1), 1)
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
		item.Style.SetActive(active)
		item.Btn.TextColor3 = if active then Colors.Accent else Colors.TextSecondary
	end

	if selectedArsenalCategory == "Grenades" then
		for _, gId in WeaponConfig.GrenadeCatalog do
			local gStats = WeaponConfig.Grenades[gId]
			local isEquipped = (selectedLoadout.GrenadeId == gId)
			local isPreviewed = (previewedGrenadeId == gId)
			local reqLevel = ProgressionConfig.GetUnlockLevel(gId)
			local isUnlocked = ProgressionConfig.IsItemUnlocked(currentProfile.Level, gId)

			local card = Instance.new("TextButton")
			card.Size = UDim2.new(1, -6, 0, 70)
			card.Text = ""
			card.Parent = itemsScroll
			local cardSt = FlockoTheme.StyleButton(card, "Default", "Left")
			cardSt.SetActive(isEquipped or isPreviewed)

			local nameLbl = FlockoTheme.MakeLabel(
				card,
				upperFR(gStats.DisplayName),
				Fonts.Display,
				22,
				if isUnlocked then Colors.TextPrimary else Colors.TextMuted
			)
			nameLbl.Position = UDim2.fromOffset(16, 10)
			nameLbl.Size = UDim2.fromOffset(300, 26)

			local subLbl = FlockoTheme.MakeLabel(
				card,
				if isUnlocked then string.format("X%d  •  DÉGÂTS %d", gStats.MaxCount, gStats.Damage) else string.format("NIVEAU %d REQUIS", reqLevel),
				Fonts.Body,
				12,
				if isUnlocked then Colors.TextSecondary else Colors.Danger
			)
			subLbl.Position = UDim2.fromOffset(16, 40)
			subLbl.Size = UDim2.fromOffset(300, 18)

			local equipBtn = Instance.new("TextButton")
			equipBtn.AnchorPoint = Vector2.new(1, 0.5)
			equipBtn.Position = UDim2.new(1, -14, 0.5, 0)
			equipBtn.Size = UDim2.fromOffset(112, 36)
			equipBtn.Font = Fonts.Bold
			equipBtn.TextSize = 12
			equipBtn.TextColor3 = if not isUnlocked then Colors.Danger elseif isEquipped then Colors.BgDark else Colors.TextPrimary
			equipBtn.Text = if not isUnlocked then "NIV. " .. tostring(reqLevel) elseif isEquipped then "ÉQUIPÉE" else "ÉQUIPER"
			equipBtn.Active = isUnlocked
			equipBtn.Parent = card
			FlockoTheme.StyleButton(equipBtn, if isEquipped then "Primary" else "Default")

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
			card.Size = UDim2.new(1, -6, 0, 88)
			card.Text = ""
			card.Parent = itemsScroll
			local cardSt = FlockoTheme.StyleButton(card, "Default", "Left")
			cardSt.SetActive(isEquipped or isPreviewed)

			local nameLbl = FlockoTheme.MakeLabel(
				card,
				upperFR(stats.DisplayName),
				Fonts.Display,
				22,
				if isUnlocked then Colors.TextPrimary else Colors.TextMuted
			)
			nameLbl.Position = UDim2.fromOffset(16, 8)
			nameLbl.Size = UDim2.fromOffset(210, 26)

			local badgeLbl = FlockoTheme.MakeLabel(
				card,
				if isUnlocked then string.format("%s  •  %d ÉLIM.", mastery.Title, wKills) else string.format("NIV. %d REQUIS", reqLevel),
				Fonts.Bold,
				11,
				if isUnlocked then mastery.Color else Colors.Danger
			)
			badgeLbl.Position = UDim2.fromOffset(226, 14)
			badgeLbl.Size = UDim2.fromOffset(145, 16)

			local dmgRatio = math.clamp((stats.Damage * stats.Pellets) / 110, 0.15, 1)
			local rpmRatio = math.clamp(stats.FireRateRPM / 1120, 0.1, 1)
			local rangeRatio = math.clamp(stats.Range / 600, 0.12, 1)
			makeStatBar(card, "DÉGÂTS", dmgRatio, 16, 42)
			makeStatBar(card, "CADENCE", rpmRatio, 192, 42)
			makeStatBar(card, "PORTÉE", rangeRatio, 16, 62)

			local extraInfo = if stats.Category == "Melee"
				then string.format("VITESSE %.0f", stats.SprintSpeed)
				else string.format("CHARG. %d", stats.MagazineSize)
			local magLbl = FlockoTheme.MakeLabel(card, extraInfo, Fonts.Body, 11, Colors.TextSecondary)
			magLbl.Position = UDim2.fromOffset(192, 62)
			magLbl.Size = UDim2.fromOffset(120, 14)

			local equipBtn = Instance.new("TextButton")
			equipBtn.AnchorPoint = Vector2.new(1, 0.5)
			equipBtn.Position = UDim2.new(1, -14, 0.5, 0)
			equipBtn.Size = UDim2.fromOffset(112, 38)
			equipBtn.Font = Fonts.Bold
			equipBtn.TextSize = 12
			equipBtn.TextColor3 = if not isUnlocked then Colors.Danger elseif isEquipped then Colors.BgDark else Colors.TextPrimary
			equipBtn.Text = if not isUnlocked then "NIV. " .. tostring(reqLevel) elseif isEquipped then "ÉQUIPÉE" else "ÉQUIPER"
			equipBtn.Active = isUnlocked
			equipBtn.Parent = card
			FlockoTheme.StyleButton(equipBtn, if isEquipped then "Primary" else "Default")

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
	btn.Size = UDim2.new(1, 0, 0, 42)
	btn.Font = Fonts.Bold
	btn.TextSize = 13
	btn.TextColor3 = Colors.TextSecondary
	btn.Text = cat.Label
	btn.Parent = categoryColumn
	local st = FlockoTheme.StyleButton(btn, "Default", "Left")
	categoryButtons[cat.Id] = { Btn = btn, Style = st }

	btn.MouseButton1Click:Connect(function()
		selectedArsenalCategory = cat.Id
		AudioManager.Play2D("Equip")
		renderArsenalItems()
	end)
end

local setTeamSelectOpen: (boolean) -> ()

local function setArsenalOpen(open: boolean): ()
	if open and isTeamSelectOpen then
		setTeamSelectOpen(false)
	end
	isArsenalOpen = open
	arsenalPanel.Visible = open
	playTabStyle.SetActive(not open)
	arsenalTabStyle.SetActive(open)
	playTabBtn.TextColor3 = if open then Colors.TextSecondary else Colors.TextPrimary
	arsenalTabBtn.TextColor3 = if open then Colors.TextPrimary else Colors.TextSecondary

	if currentPhase == "ModeSelect" then
		modeDock.Visible = not open
		playDock.Visible = not open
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

playTabStyle.SetActive(true)
arsenalTabStyle.SetActive(false)

playTabBtn.MouseButton1Click:Connect(function()
	if isArsenalOpen then
		AudioManager.Play2D("Equip")
		setArsenalOpen(false)
	end
end)

arsenalTabBtn.MouseButton1Click:Connect(function()
	if not isArsenalOpen then
		AudioManager.Play2D("Equip")
		setArsenalOpen(true)
	end
end)

classChipBtn.MouseButton1Click:Connect(function()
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

LobbyScene.SetActive(true, selectedLoadout.PrimaryId, getEquippedSkinForWeapon(selectedLoadout.PrimaryId))

-- ============================================================
-- 2. COMPTE À REBOURS (COUNTDOWN & INTERMISSION)
-- ============================================================
local countdownBanner = Instance.new("Frame")
countdownBanner.Name = "CountdownBanner"
countdownBanner.AnchorPoint = Vector2.new(0.5, 0.5)
countdownBanner.Position = UDim2.fromScale(0.5, 0.30)
countdownBanner.Size = UDim2.fromOffset(360, 108)
countdownBanner.Visible = false
countdownBanner.Parent = screenGui
FlockoTheme.StyleSurface(countdownBanner, 0.2, Colors.Accent, 0.4)
FlockoTheme.AttachResponsiveScale(countdownBanner)

local countdownTag = FlockoTheme.MakeLabel(countdownBanner, "FLOKO WAR", Fonts.Bold, 12, Colors.Accent, Enum.TextXAlignment.Center)
countdownTag.Position = UDim2.fromOffset(0, 8)
countdownTag.Size = UDim2.new(1, 0, 0, 16)

local countdownModeLabel = FlockoTheme.MakeLabel(countdownBanner, "DÉPLOIEMENT", Fonts.Display, 20, Colors.TextPrimary, Enum.TextXAlignment.Center)
countdownModeLabel.Position = UDim2.fromOffset(0, 24)
countdownModeLabel.Size = UDim2.new(1, 0, 0, 22)

local countdownNumberLabel = FlockoTheme.MakeLabel(countdownBanner, "3", Fonts.Display, 56, Colors.TextPrimary, Enum.TextXAlignment.Center)
countdownNumberLabel.Position = UDim2.fromOffset(0, 44)
countdownNumberLabel.Size = UDim2.new(1, 0, 0, 60)

-- ============================================================
-- 3. SCOREBAR ÉPURÉE EN COMBAT (HAUT GAUCHE)
-- ============================================================
local scoreBar = Instance.new("Frame")
scoreBar.Name = "FlokoScoreBar"
scoreBar.Position = UDim2.fromOffset(26, 20)
scoreBar.Size = UDim2.fromOffset(264, 92)
scoreBar.BackgroundTransparency = 1
scoreBar.BorderSizePixel = 0
scoreBar.Visible = false
scoreBar.Parent = screenGui
FlockoTheme.AttachResponsiveScale(scoreBar)

local teamSwitchHint = FlockoTheme.MakeLabel(scoreBar, "[T] CHANGER D'ÉQUIPE", Fonts.Bold, 11, Colors.TextMuted)
teamSwitchHint.Position = UDim2.fromOffset(10, 72)
teamSwitchHint.Size = UDim2.fromOffset(170, 16)
teamSwitchHint.TextStrokeTransparency = 0.55
teamSwitchHint.Visible = false

local scoreBarAccent = FlockoTheme.AddAccentBar(scoreBar, "Left", 3, Colors.TeamTaskForce)

local topRowMode = FlockoTheme.MakeLabel(scoreBar, "MME", Fonts.Bold, 12, Colors.Accent)
topRowMode.Position = UDim2.fromOffset(10, 2)
topRowMode.Size = UDim2.fromOffset(160, 16)
topRowMode.TextStrokeTransparency = 0.5

local timerLabel = FlockoTheme.MakeLabel(scoreBar, "05:00", Fonts.Display, 18, Colors.TextPrimary, Enum.TextXAlignment.Right)
timerLabel.Position = UDim2.new(1, -76, 0, 0)
timerLabel.Size = UDim2.fromOffset(72, 20)
timerLabel.TextStrokeTransparency = 0.45

local allyRowLabel = FlockoTheme.MakeLabel(scoreBar, "TF141", Fonts.Bold, 12, Colors.TeamTaskForce)
allyRowLabel.Position = UDim2.fromOffset(10, 24)
allyRowLabel.Size = UDim2.fromOffset(58, 18)
allyRowLabel.TextStrokeTransparency = 0.5

local allyBarBg = Instance.new("Frame")
allyBarBg.Position = UDim2.fromOffset(72, 31)
allyBarBg.Size = UDim2.fromOffset(132, 5)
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
allyScoreLabel.Position = UDim2.new(1, -54, 0, 21)
allyScoreLabel.Size = UDim2.fromOffset(50, 22)
allyScoreLabel.TextStrokeTransparency = 0.45

local enemyRowLabel = FlockoTheme.MakeLabel(scoreBar, "OPFOR", Fonts.Bold, 12, Colors.TeamOpFor)
enemyRowLabel.Position = UDim2.fromOffset(10, 48)
enemyRowLabel.Size = UDim2.fromOffset(58, 18)
enemyRowLabel.TextStrokeTransparency = 0.5

local enemyBarBg = Instance.new("Frame")
enemyBarBg.Position = UDim2.fromOffset(72, 55)
enemyBarBg.Size = UDim2.fromOffset(132, 5)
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
enemyScoreLabel.Size = UDim2.fromOffset(50, 22)
enemyScoreLabel.TextStrokeTransparency = 0.45

-- ============================================================
-- 4. KILLFEED GLOBAL ÉPURÉ (HAUT DROITE)
-- ============================================================
local killFeedList = Instance.new("Frame")
killFeedList.Name = "GlobalKillFeed"
killFeedList.AnchorPoint = Vector2.new(1, 0)
killFeedList.Position = UDim2.new(1, -26, 0, 20)
killFeedList.Size = UDim2.fromOffset(400, 160)
killFeedList.BackgroundTransparency = 1
killFeedList.Parent = screenGui
FlockoTheme.AttachResponsiveScale(killFeedList)

local killFeedLayout = Instance.new("UIListLayout")
killFeedLayout.SortOrder = Enum.SortOrder.LayoutOrder
killFeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
killFeedLayout.Padding = UDim.new(0, 4)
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
	row.Size = UDim2.fromOffset(0, 26)
	row.BackgroundColor3 = Colors.BgDark
	row.BackgroundTransparency = 0.35
	row.BorderSizePixel = 0
	row.Parent = killFeedList

	FlockoTheme.AddAccentBar(row, "Right", 3, getFeedNameColor(payload.KillerTeam, payload.KillerName))

	local inner = Instance.new("Frame")
	inner.AutomaticSize = Enum.AutomaticSize.X
	inner.Size = UDim2.fromOffset(0, 26)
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

	local killerLbl = FlockoTheme.MakeLabel(inner, payload.KillerName, Fonts.Bold, 12, getFeedNameColor(payload.KillerTeam, payload.KillerName))
	killerLbl.AutomaticSize = Enum.AutomaticSize.X
	killerLbl.Size = UDim2.fromOffset(0, 22)

	local weaponLbl = FlockoTheme.MakeLabel(inner, weaponTag, Fonts.Body, 11, Colors.TextMuted)
	weaponLbl.AutomaticSize = Enum.AutomaticSize.X
	weaponLbl.Size = UDim2.fromOffset(0, 22)

	local hsLbl: TextLabel? = nil
	if payload.IsHeadshot then
		local lbl = FlockoTheme.MakeLabel(inner, "TÊTE", Fonts.Bold, 11, Colors.Accent)
		lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.Size = UDim2.fromOffset(0, 22)
		hsLbl = lbl
	end

	local victimLbl = FlockoTheme.MakeLabel(inner, payload.VictimName, Fonts.Bold, 12, getFeedNameColor(payload.VictimTeam, payload.VictimName))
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

	task.delay(4.5, function()
		if row.Parent == nil then
			return
		end
		local info = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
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
-- 5. OVERLAY RÉAPPARITION
-- ============================================================
local respawnBanner = Instance.new("Frame")
respawnBanner.Name = "RespawnOverlay"
respawnBanner.AnchorPoint = Vector2.new(0.5, 0.5)
respawnBanner.Position = UDim2.fromScale(0.5, 0.48)
respawnBanner.Size = UDim2.fromOffset(260, 46)
respawnBanner.Visible = false
respawnBanner.Parent = screenGui
FlockoTheme.StyleSurface(respawnBanner, 0.16, Colors.Danger, 0.35)
FlockoTheme.AttachResponsiveScale(respawnBanner)

local respawnLabel = FlockoTheme.MakeLabel(respawnBanner, "ÉLIMINÉ", Fonts.Display, 24, Colors.Danger, Enum.TextXAlignment.Center)
respawnLabel.Size = UDim2.fromScale(1, 1)

-- ============================================================
-- 6. TABLEAU DES SCORES PRO (TOUCHE TAB)
-- ============================================================
local scoreboardRoot = Instance.new("Frame")
scoreboardRoot.Name = "FlokoScoreboard"
scoreboardRoot.AnchorPoint = Vector2.new(0.5, 0.5)
scoreboardRoot.Position = UDim2.fromScale(0.5, 0.5)
scoreboardRoot.Size = UDim2.fromOffset(880, 480)
scoreboardRoot.Visible = false
scoreboardRoot.Parent = screenGui
FlockoTheme.StyleSurface(scoreboardRoot, 0.10, Colors.BorderStrong, 0.45)
FlockoTheme.AttachResponsiveScale(scoreboardRoot)
FlockoTheme.AddAccentBar(scoreboardRoot, "Top", 3, Colors.Accent)

local sbHeader = Instance.new("Frame")
sbHeader.Size = UDim2.new(1, 0, 0, 74)
sbHeader.BackgroundColor3 = Colors.BgDark
sbHeader.BackgroundTransparency = 0.25
sbHeader.BorderSizePixel = 0
sbHeader.Parent = scoreboardRoot
FlockoTheme.AddHairline(sbHeader, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Colors.Border, 0.35)

local sbBrandLabel = FlockoTheme.MakeLabel(sbHeader, "FLOKO WAR", Fonts.Bold, 12, Colors.Accent, Enum.TextXAlignment.Center)
sbBrandLabel.Position = UDim2.fromOffset(0, 10)
sbBrandLabel.Size = UDim2.new(1, 0, 0, 16)

local sbCenterMeta = FlockoTheme.MakeLabel(sbHeader, "05:00  •  40 ÉLIM.", Fonts.Display, 20, Colors.TextPrimary, Enum.TextXAlignment.Center)
sbCenterMeta.Position = UDim2.fromOffset(0, 26)
sbCenterMeta.Size = UDim2.new(1, 0, 0, 24)

local sbLeftTeamLabel = FlockoTheme.MakeLabel(sbHeader, "TASK FORCE 141", Fonts.Bold, 12, Colors.TeamTaskForce)
sbLeftTeamLabel.Position = UDim2.fromOffset(22, 10)
sbLeftTeamLabel.Size = UDim2.fromOffset(180, 16)

local sbLeftScoreLabel = FlockoTheme.MakeLabel(sbHeader, "0", Fonts.Display, 40, Colors.TeamTaskForce)
sbLeftScoreLabel.Position = UDim2.fromOffset(22, 24)
sbLeftScoreLabel.Size = UDim2.fromOffset(120, 42)

local sbRightTeamLabel = FlockoTheme.MakeLabel(sbHeader, "OPFOR", Fonts.Bold, 12, Colors.TeamOpFor, Enum.TextXAlignment.Right)
sbRightTeamLabel.Position = UDim2.new(1, -202, 0, 10)
sbRightTeamLabel.Size = UDim2.fromOffset(180, 16)

local sbRightScoreLabel = FlockoTheme.MakeLabel(sbHeader, "0", Fonts.Display, 40, Colors.TeamOpFor, Enum.TextXAlignment.Right)
sbRightScoreLabel.Position = UDim2.new(1, -142, 0, 24)
sbRightScoreLabel.Size = UDim2.fromOffset(120, 42)

local domBarBg = Instance.new("Frame")
domBarBg.AnchorPoint = Vector2.new(0.5, 0)
domBarBg.Position = UDim2.new(0.5, 0, 0, 56)
domBarBg.Size = UDim2.fromOffset(300, 5)
domBarBg.BackgroundColor3 = Colors.TeamOpFor
domBarBg.BorderSizePixel = 0
domBarBg.Parent = sbHeader

local domBarLeft = Instance.new("Frame")
domBarLeft.Size = UDim2.fromScale(0.5, 1)
domBarLeft.BackgroundColor3 = Colors.TeamTaskForce
domBarLeft.BorderSizePixel = 0
domBarLeft.Parent = domBarBg

local tdmBody = Instance.new("Frame")
tdmBody.Position = UDim2.fromOffset(16, 84)
tdmBody.Size = UDim2.new(1, -32, 1, -126)
tdmBody.BackgroundTransparency = 1
tdmBody.Parent = scoreboardRoot

local function createTeamColumn(name: string, posXScale: number, posXOffset: number, accent: Color3, title: string): ScrollingFrame
	local col = Instance.new("Frame")
	col.Name = name
	col.Position = UDim2.new(posXScale, posXOffset, 0, 0)
	col.Size = UDim2.new(0.5, -8, 1, 0)
	col.BackgroundColor3 = Colors.BgDark
	col.BackgroundTransparency = 0.32
	col.BorderSizePixel = 0
	col.Parent = tdmBody
	FlockoTheme.AddAccentBar(col, "Top", 2, accent)

	local colHead = Instance.new("Frame")
	colHead.Size = UDim2.new(1, 0, 0, 28)
	colHead.BackgroundColor3 = Colors.BgElevated
	colHead.BackgroundTransparency = 0.35
	colHead.BorderSizePixel = 0
	colHead.Parent = col

	local tLbl = FlockoTheme.MakeLabel(colHead, title, Fonts.Bold, 11, accent)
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
		local cLbl = FlockoTheme.MakeLabel(colHead, hc.Text, Fonts.Bold, 11, Colors.TextMuted, Enum.TextXAlignment.Center)
		cLbl.Position = UDim2.fromOffset(hc.X, 0)
		cLbl.Size = UDim2.fromOffset(hc.W, 28)
	end

	local scroll = Instance.new("ScrollingFrame")
	scroll.Position = UDim2.fromOffset(0, 30)
	scroll.Size = UDim2.new(1, 0, 1, -30)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 3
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
ffaBody.Position = UDim2.fromOffset(16, 84)
ffaBody.Size = UDim2.new(1, -32, 1, -126)
ffaBody.BackgroundColor3 = Colors.BgDark
ffaBody.BackgroundTransparency = 0.32
ffaBody.BorderSizePixel = 0
ffaBody.Visible = false
ffaBody.Parent = scoreboardRoot
FlockoTheme.AddAccentBar(ffaBody, "Top", 2, Colors.TeamFFA)

local ffaHeader = Instance.new("Frame")
ffaHeader.Size = UDim2.new(1, 0, 0, 28)
ffaHeader.BackgroundColor3 = Colors.BgElevated
ffaHeader.BackgroundTransparency = 0.35
ffaHeader.BorderSizePixel = 0
ffaHeader.Parent = ffaBody

local ffaCols = {
	{ Text = "#", X = 14, W = 44, Align = Enum.TextXAlignment.Left },
	{ Text = "JOUEUR", X = 70, W = 340, Align = Enum.TextXAlignment.Left },
	{ Text = "K", X = 460, W = 64, Align = Enum.TextXAlignment.Center },
	{ Text = "D", X = 532, W = 64, Align = Enum.TextXAlignment.Center },
	{ Text = "K/D", X = 604, W = 72, Align = Enum.TextXAlignment.Center },
	{ Text = "SÉRIE", X = 684, W = 64, Align = Enum.TextXAlignment.Center },
	{ Text = "SCORE", X = 756, W = 80, Align = Enum.TextXAlignment.Center },
}
for _, fc in ffaCols do
	local lbl = FlockoTheme.MakeLabel(ffaHeader, fc.Text, Fonts.Bold, 11, Colors.TextMuted, fc.Align)
	lbl.Position = UDim2.fromOffset(fc.X, 0)
	lbl.Size = UDim2.fromOffset(fc.W, 28)
end

local ffaScroll = Instance.new("ScrollingFrame")
ffaScroll.Position = UDim2.fromOffset(0, 30)
ffaScroll.Size = UDim2.new(1, 0, 1, -30)
ffaScroll.BackgroundTransparency = 1
ffaScroll.BorderSizePixel = 0
ffaScroll.ScrollBarThickness = 3
ffaScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
ffaScroll.CanvasSize = UDim2.fromOffset(0, 0)
ffaScroll.Parent = ffaBody

local ffaLayout = Instance.new("UIListLayout")
ffaLayout.SortOrder = Enum.SortOrder.LayoutOrder
ffaLayout.Padding = UDim.new(0, 2)
ffaLayout.Parent = ffaScroll

local sbFooter = Instance.new("Frame")
sbFooter.AnchorPoint = Vector2.new(0, 1)
sbFooter.Position = UDim2.fromScale(0, 1)
sbFooter.Size = UDim2.new(1, 0, 0, 34)
sbFooter.BackgroundColor3 = Colors.BgDark
sbFooter.BackgroundTransparency = 0.2
sbFooter.BorderSizePixel = 0
sbFooter.Parent = scoreboardRoot

local sbPersonalStats = FlockoTheme.MakeLabel(sbFooter, "", Fonts.Bold, 12, Colors.TextSecondary)
sbPersonalStats.Position = UDim2.fromOffset(18, 0)
sbPersonalStats.Size = UDim2.new(1, -180, 1, 0)

local sbPingLabel = FlockoTheme.MakeLabel(sbFooter, "PING -- MS", Fonts.Bold, 12, Colors.HealthOk, Enum.TextXAlignment.Right)
sbPingLabel.Position = UDim2.new(1, -150, 0, 0)
sbPingLabel.Size = UDim2.fromOffset(132, 34)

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
	row.BackgroundColor3 = if isLocal then Colors.BgElevated elseif order % 2 == 0 then Colors.BgRowAlt else Colors.BgDark
	row.BackgroundTransparency = if entry.IsAlive then 0.2 else 0.5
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

	local textColor = if isLocal then Colors.Accent elseif entry.IsAlive then Colors.TextPrimary else Colors.TextMuted
	local suffix = if entry.IsBot then " [BOT]" else ""
	local nameLbl = FlockoTheme.MakeLabel(row, string.format("[%d] %s%s", entry.Level or 1, entry.Name, suffix), Fonts.Body, 12, textColor)
	nameLbl.Position = UDim2.fromOffset(22, 0)
	nameLbl.Size = UDim2.fromOffset(166, 28)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local kd = if entry.Deaths > 0 then (entry.Kills / entry.Deaths) else entry.Kills
	local streakColor = if entry.Streak >= 3 then Colors.Accent else textColor

	local vals = {
		{ Text = tostring(entry.Kills), X = 192, W = 34, Color = textColor },
		{ Text = tostring(entry.Deaths), X = 230, W = 34, Color = textColor },
		{ Text = string.format("%.1f", kd), X = 268, W = 48, Color = textColor },
		{ Text = tostring(entry.Streak), X = 320, W = 36, Color = streakColor },
		{ Text = tostring(entry.Score), X = 360, W = 50, Color = textColor },
	}
	for _, v in vals do
		local lbl = FlockoTheme.MakeLabel(row, v.Text, Fonts.Bold, 12, v.Color, Enum.TextXAlignment.Center)
		lbl.Position = UDim2.fromOffset(v.X, 0)
		lbl.Size = UDim2.fromOffset(v.W, 28)
	end
end

local function createFfaRow(parent: ScrollingFrame, entry: ScoreboardEntry, rank: number): ()
	local isLocal = (entry.Id == "player_" .. tostring(localPlayer.UserId))
	local row = Instance.new("Frame")
	row.LayoutOrder = rank
	row.Size = UDim2.new(1, 0, 0, 28)
	row.BackgroundColor3 = if isLocal then Colors.BgElevated elseif rank % 2 == 0 then Colors.BgRowAlt else Colors.BgDark
	row.BackgroundTransparency = if entry.IsAlive then 0.2 else 0.5
	row.BorderSizePixel = 0
	row.Parent = parent

	if isLocal then
		FlockoTheme.AddAccentBar(row, "Left", 3, Colors.Accent)
	end

	local textColor = if isLocal then Colors.Accent elseif entry.IsAlive then Colors.TextPrimary else Colors.TextMuted
	local rankLbl = FlockoTheme.MakeLabel(row, tostring(rank), Fonts.Display, 16, if rank == 1 then Colors.Accent else Colors.TextSecondary)
	rankLbl.Position = UDim2.fromOffset(14, 0)
	rankLbl.Size = UDim2.fromOffset(36, 28)

	local suffix = if entry.IsBot then " [BOT]" else ""
	local nameLbl = FlockoTheme.MakeLabel(row, string.format("[%d] %s%s", entry.Level or 1, entry.Name, suffix), Fonts.Body, 13, textColor)
	nameLbl.Position = UDim2.fromOffset(70, 0)
	nameLbl.Size = UDim2.fromOffset(360, 28)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local kd = if entry.Deaths > 0 then (entry.Kills / entry.Deaths) else entry.Kills
	local streakColor = if entry.Streak >= 3 then Colors.Accent else textColor

	local vals = {
		{ Text = tostring(entry.Kills), X = 460, W = 64, Color = textColor },
		{ Text = tostring(entry.Deaths), X = 532, W = 64, Color = textColor },
		{ Text = string.format("%.1f", kd), X = 604, W = 72, Color = textColor },
		{ Text = tostring(entry.Streak), X = 684, W = 64, Color = streakColor },
		{ Text = tostring(entry.Score), X = 756, W = 80, Color = textColor },
	}
	for _, v in vals do
		local lbl = FlockoTheme.MakeLabel(row, v.Text, Fonts.Bold, 12, v.Color, Enum.TextXAlignment.Center)
		lbl.Position = UDim2.fromOffset(v.X, 0)
		lbl.Size = UDim2.fromOffset(v.W, 28)
	end
end

local function updatePingReadout(): ()
	local pingMs = math.max(0, math.round(localPlayer:GetNetworkPing() * 1000))
	sbPingLabel.Text = string.format("%d MS", pingMs)
	sbPingLabel.TextColor3 = if pingMs >= 140 then Colors.Danger elseif pingMs >= 80 then Colors.Accent else Colors.HealthOk
end

local function renderScoreboard(): ()
	scoreboardDirty = false
	local state = latestMatchState
	if state == nil then
		return
	end

	local modeDef = GameConfig.Modes[state.Mode]
	sbBrandLabel.Text = string.format("%s  •  %s", FlockoTheme.GameTitle, upperFR(modeDef.DisplayName))
	if state.Mode == "ZOMBIES" then
		sbCenterMeta.Text = string.format("VAGUE %d  •  %d FLOKOS", math.max(1, state.ZombieWave), state.ZombiesRemaining)
	else
		sbCenterMeta.Text = string.format("%s  •  %d ÉLIM.", formatClock(state.TimeRemaining), state.ScoreLimit)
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
		domBarLeft.Size = UDim2.fromScale(if total > 0 then math.clamp(tfScore / total, 0.08, 0.92) else 0.5, 1)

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
			"%d K  •  %d D  •  K/D %.2f  •  SÉRIE %d",
			myEntry.Kills,
			myEntry.Deaths,
			kd,
			myEntry.Streak
		)
	else
		sbPersonalStats.Text = ""
	end

	updatePingReadout()
end

-- ============================================================
-- 7. BANNIÈRE FIN DE PARTIE
-- ============================================================
local matchEndBanner = Instance.new("Frame")
matchEndBanner.Name = "MatchEndBanner"
matchEndBanner.AnchorPoint = Vector2.new(0.5, 0)
matchEndBanner.Position = UDim2.fromScale(0.5, 0.04)
matchEndBanner.Size = UDim2.fromOffset(640, 82)
matchEndBanner.Visible = false
matchEndBanner.Parent = screenGui
FlockoTheme.StyleSurface(matchEndBanner, 0.12)
FlockoTheme.AttachResponsiveScale(matchEndBanner)

local matchEndAccentTop = FlockoTheme.AddAccentBar(matchEndBanner, "Top", 3, Colors.Accent)

local matchEndTitle = FlockoTheme.MakeLabel(matchEndBanner, "VICTOIRE", Fonts.Display, 38, Colors.Accent, Enum.TextXAlignment.Center)
matchEndTitle.Position = UDim2.fromOffset(0, 6)
matchEndTitle.Size = UDim2.new(1, 0, 0, 42)

local matchEndMvp = FlockoTheme.MakeLabel(matchEndBanner, "", Fonts.Bold, 13, Colors.TextSecondary, Enum.TextXAlignment.Center)
matchEndMvp.Position = UDim2.fromOffset(0, 52)
matchEndMvp.Size = UDim2.new(1, 0, 0, 20)

-- ============================================================
-- 7B. SÉLECTEUR D'ÉQUIPE EN COURS DE PARTIE (TOUCHE T, MME)
-- ============================================================
local teamSwitchPanel = Instance.new("Frame")
teamSwitchPanel.Name = "TeamSwitchPanel"
teamSwitchPanel.AnchorPoint = Vector2.new(0.5, 0.5)
teamSwitchPanel.Position = UDim2.fromScale(0.5, 0.5)
teamSwitchPanel.Size = UDim2.fromOffset(500, 246)
teamSwitchPanel.Visible = false
teamSwitchPanel.ZIndex = 22
teamSwitchPanel.Parent = screenGui
FlockoTheme.StyleSurface(teamSwitchPanel, 0.08, Colors.BorderStrong, 0.4)
FlockoTheme.AttachResponsiveScale(teamSwitchPanel)

FlockoTheme.AddAccentBar(teamSwitchPanel, "Top", 3, Colors.Accent)

local tsHeaderTitle = FlockoTheme.MakeLabel(teamSwitchPanel, "CHANGER D'ÉQUIPE", Fonts.Display, 26, Colors.TextPrimary)
tsHeaderTitle.Position = UDim2.fromOffset(20, 14)
tsHeaderTitle.Size = UDim2.fromOffset(280, 30)

local tsCloseBtn = Instance.new("TextButton")
tsCloseBtn.Name = "CloseTeamSwitch"
tsCloseBtn.AnchorPoint = Vector2.new(1, 0)
tsCloseBtn.Position = UDim2.new(1, -18, 0, 14)
tsCloseBtn.Size = UDim2.fromOffset(96, 28)
tsCloseBtn.Font = Fonts.Bold
tsCloseBtn.TextSize = 11
tsCloseBtn.TextColor3 = Colors.TextSecondary
tsCloseBtn.Text = "[T] FERMER"
tsCloseBtn.Parent = teamSwitchPanel
FlockoTheme.StyleButton(tsCloseBtn, "Default", "Bottom")

FlockoTheme.AddHairline(teamSwitchPanel, UDim2.fromOffset(20, 52), UDim2.new(1, -40, 0, 1), Colors.Border, 0.35)

type TeamCardUI = {
	Btn: TextButton,
	Style: FlockoTheme.ProButtonStyle,
	CountLbl: TextLabel,
	StatusLbl: TextLabel,
}
local teamSwitchCards: { [string]: TeamCardUI } = {}

local function buildTeamSwitchCard(teamId: TeamId, xOffset: number, accentColor: Color3, displayName: string): TeamCardUI
	local cardBtn = Instance.new("TextButton")
	cardBtn.Name = "Switch_" .. teamId
	cardBtn.Position = UDim2.fromOffset(xOffset, 66)
	cardBtn.Size = UDim2.fromOffset(222, 132)
	cardBtn.Text = ""
	cardBtn.Parent = teamSwitchPanel
	local st = FlockoTheme.StyleButton(cardBtn, "Default", "Top")

	FlockoTheme.AddAccentBar(cardBtn, "Top", 3, accentColor)

	local nameLbl = FlockoTheme.MakeLabel(cardBtn, displayName, Fonts.Display, 24, accentColor)
	nameLbl.Position = UDim2.fromOffset(14, 16)
	nameLbl.Size = UDim2.new(1, -28, 0, 28)

	local countLbl = FlockoTheme.MakeLabel(cardBtn, "0 JOUEURS  •  0 BOTS", Fonts.Bold, 12, Colors.TextPrimary)
	countLbl.Position = UDim2.fromOffset(14, 52)
	countLbl.Size = UDim2.new(1, -28, 0, 18)

	local statusLbl = FlockoTheme.MakeLabel(cardBtn, "REJOINDRE", Fonts.Bold, 12, Colors.TextSecondary)
	statusLbl.Position = UDim2.fromOffset(14, 98)
	statusLbl.Size = UDim2.new(1, -28, 0, 18)

	cardBtn.MouseButton1Click:Connect(function()
		if getLocalTeam() == teamId then
			return
		end
		AudioManager.Play2D("Equip")
		selectTeamRemote:FireServer(teamId)
	end)

	return {
		Btn = cardBtn,
		Style = st,
		CountLbl = countLbl,
		StatusLbl = statusLbl,
	}
end

teamSwitchCards["TaskForce"] = buildTeamSwitchCard("TaskForce", 20, Colors.TeamTaskForce, "TASK FORCE 141")
teamSwitchCards["OpFor"] = buildTeamSwitchCard("OpFor", 258, Colors.TeamOpFor, "OPFOR")

local tsFeedbackLbl = FlockoTheme.MakeLabel(
	teamSwitchPanel,
	"Respawn immédiat — aucune mort comptabilisée",
	Fonts.Body,
	12,
	Colors.TextMuted,
	Enum.TextXAlignment.Center
)
tsFeedbackLbl.Position = UDim2.fromOffset(20, 210)
tsFeedbackLbl.Size = UDim2.new(1, -40, 0, 20)

local function refreshTeamSwitchPanel(): ()
	local myTeam = getLocalTeam()
	local maxHumansPerTeam = math.ceil((if latestMatchState ~= nil then latestMatchState.TotalCombatants else 10) / 2)

	local humans = { TaskForce = 0, OpFor = 0 }
	local bots = { TaskForce = 0, OpFor = 0 }
	for _, entry in latestScoreboard do
		if entry.Team == "TaskForce" or entry.Team == "OpFor" then
			if entry.IsBot then
				bots[entry.Team] += 1
			else
				humans[entry.Team] += 1
			end
		end
	end

	for _, tId in { "TaskForce", "OpFor" } do
		local card = teamSwitchCards[tId]
		if card ~= nil then
			local hCount = humans[tId]
			local bCount = bots[tId]
			local isMine = (myTeam == tId)
			local isFull = (not isMine and hCount >= maxHumansPerTeam)

			card.CountLbl.Text = string.format("%d/%d JOUEURS  •  %d BOTS", hCount, maxHumansPerTeam, bCount)
			card.Style.SetActive(isMine)

			if isMine then
				card.StatusLbl.Text = "CAMP ACTUEL"
				card.StatusLbl.TextColor3 = Colors.Accent
			elseif isFull then
				card.StatusLbl.Text = "ÉQUIPE COMPLÈTE"
				card.StatusLbl.TextColor3 = Colors.Danger
			else
				card.StatusLbl.Text = "REJOINDRE"
				card.StatusLbl.TextColor3 = Colors.TextPrimary
			end
		end
	end
end

setTeamSelectOpen = function(open: boolean): ()
	if open and isArsenalOpen then
		setArsenalOpen(false)
	end
	isTeamSelectOpen = open
	teamSwitchPanel.Visible = open
	if open then
		tsFeedbackLbl.Text = "Respawn immédiat — aucune mort comptabilisée"
		tsFeedbackLbl.TextColor3 = Colors.TextMuted
		refreshTeamSwitchPanel()
	end
	local snap = FPSState.Get()
	snap.IsTeamSelectOpen = open
	FPSState.Notify()
end

tsCloseBtn.MouseButton1Click:Connect(function()
	AudioManager.Play2D("Equip")
	setTeamSelectOpen(false)
end)

-- ============================================================
-- 8. SYNCHRONISATION SERVEUR & ENTRÉES
-- ============================================================
local function refreshProfilePill(): ()
	lvlBadgeText.Text = tostring(currentProfile.Level)
	rankTitleLbl.Text = upperFR(currentProfile.RankTitle)
	xpBarFill.Size = UDim2.fromScale(currentProfile.ProgressRatio, 1)
	coinValueLbl.Text = string.format("%d FC", currentProfile.FlokoCoins)
end

refreshProfilePill()

local function updateVisibilityAndHUD(state: MatchStatePayload): ()
	local phase = state.Phase
	currentPhase = phase

	local inLobby = (phase == "ModeSelect")
	lobbyOverlay.Visible = inLobby
	LobbyScene.SetActive(
		inLobby or phase == "MatchEnd",
		selectedLoadout.PrimaryId,
		getEquippedSkinForWeapon(selectedLoadout.PrimaryId)
	)

	if inLobby then
		modeDock.Visible = not isArsenalOpen
		playDock.Visible = not isArsenalOpen
		if isTeamSelectOpen then
			setTeamSelectOpen(false)
		end
	elseif phase == "MatchEnd" then
		if isArsenalOpen then
			setArsenalOpen(false)
		end
		if isTeamSelectOpen then
			setTeamSelectOpen(false)
		end
	elseif state.Mode ~= "TDM" and isTeamSelectOpen then
		setTeamSelectOpen(false)
	end

	local showIntermission = (phase == "InProgress" and state.Mode == "ZOMBIES" and state.WaveIntermission > 0)
	countdownBanner.Visible = (phase == "Countdown" or showIntermission)
	scoreBar.Visible = (phase == "InProgress" or phase == "Countdown")
	teamSwitchHint.Visible = scoreBar.Visible and (state.Mode == "TDM")
	matchEndBanner.Visible = (phase == "MatchEnd")

	local shouldShowScoreboard = false
	if phase == "MatchEnd" then
		scoreboardRoot.Position = UDim2.fromScale(0.5, 0.565)
		shouldShowScoreboard = true
	else
		scoreboardRoot.Position = UDim2.fromScale(0.5, 0.5)
		shouldShowScoreboard = isTabHeld and not isArsenalOpen and not isTeamSelectOpen and (phase == "InProgress" or phase == "Countdown")
	end
	scoreboardRoot.Visible = shouldShowScoreboard

	if phase == "Countdown" then
		local modeDef = GameConfig.Modes[state.Mode]
		countdownTag.Text = FlockoTheme.GameTitle
		countdownModeLabel.Text = upperFR(modeDef.DisplayName)
		countdownNumberLabel.Text = tostring(math.max(1, state.CountdownRemaining))
		if state.CountdownRemaining ~= lastCountdownSeen and state.CountdownRemaining > 0 then
			lastCountdownSeen = state.CountdownRemaining
			AudioManager.Play2D("CountdownTick")
		end
	elseif showIntermission then
		countdownTag.Text = string.format("VAGUE %d TERMINÉE  •  +%d $", state.ZombieWave, GameConfig.Zombies.WaveClearBonus)
		countdownModeLabel.Text = "PROCHAINE VAGUE"
		countdownNumberLabel.Text = tostring(state.WaveIntermission)
	elseif phase == "InProgress" and lastCountdownSeen ~= -1 then
		lastCountdownSeen = -1
		AudioManager.Play2D("MatchStart")
	end

	local modeDef = GameConfig.Modes[state.Mode]
	topRowMode.Text = upperFR(modeDef.ShortName)
	timerLabel.Text = formatClock(state.TimeRemaining)

	if state.Mode == "ZOMBIES" then
		timerLabel.TextColor3 = Colors.TextPrimary
		local waveNum = math.max(1, state.ZombieWave)
		local waveTotal = GameConfig.Zombies.BaseCount + (waveNum - 1) * GameConfig.Zombies.CountPerWave
		scoreBarAccent.BackgroundColor3 = Colors.Accent
		allyRowLabel.Text = "VAGUE"
		allyRowLabel.TextColor3 = Colors.HealthOk
		allyBarFill.BackgroundColor3 = Colors.HealthOk
		allyScoreLabel.Text = tostring(waveNum)
		allyBarFill.Size = UDim2.fromScale(math.clamp(state.ZombiesRemaining / math.max(1, waveTotal), 0, 1), 1)

		enemyRowLabel.Text = "CASH"
		enemyRowLabel.TextColor3 = Colors.CoinGold
		enemyBarFill.BackgroundColor3 = Colors.CoinGold
		enemyScoreLabel.Text = tostring(zombiePoints) .. "$"
		enemyBarFill.Size = UDim2.fromScale(math.clamp(zombiePoints / 2200, 0.05, 1), 1)
	elseif state.Mode == "TDM" then
		timerLabel.TextColor3 = if state.TimeRemaining <= 30 then Colors.Danger else Colors.TextPrimary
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
		timerLabel.TextColor3 = if state.TimeRemaining <= 30 then Colors.Danger else Colors.TextPrimary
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
		matchEndTitle.Text = upperFR(state.WinnerText)
		matchEndMvp.Text = string.format(
			"MVP %s (%d K)  •  +%d XP  •  NIV. %d",
			upperFR(state.MvpName),
			state.MvpKills,
			latestMatchXpEarned,
			currentProfile.Level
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
	if isTeamSelectOpen then
		refreshTeamSwitchPanel()
	end
end

progressionRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: ProgressionSyncPayload
	currentProfile = payload.Profile
	latestMatchXpEarned = payload.MatchXpEarned or 0

	local snap = FPSState.Get()
	table.clear(snap.EquippedSkins)
	for wId, sId in currentProfile.EquippedSkins do
		snap.EquippedSkins[wId] = WeaponConfig.GetSkinById(sId).Id
	end
	FPSState.Notify()

	refreshProfilePill()
	LobbyScene.SetEquippedWeapon(selectedLoadout.PrimaryId, getEquippedSkinForWeapon(selectedLoadout.PrimaryId))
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
		local color = if payload.Delta > 0 then Colors.CoinGold else Colors.HealthOk
		local deltaLbl = FlockoTheme.MakeLabel(scoreBar, string.format("%s%d$", sign, payload.Delta), Fonts.Display, 18, color)
		deltaLbl.Position = UDim2.new(1, 8, 0, 44)
		deltaLbl.Size = UDim2.fromOffset(90, 22)
		deltaLbl.TextStrokeTransparency = 0.45
		task.delay(0.9, function()
			if deltaLbl.Parent == nil then
				return
			end
			local tw = TweenService:Create(deltaLbl, TweenInfo.new(0.22), { TextTransparency = 1 })
			tw:Play()
			tw.Completed:Once(function()
				if deltaLbl.Parent ~= nil then
					deltaLbl:Destroy()
				end
			end)
		end)
	elseif payload.Reason == "POINTS INSUFFISANTS" then
		local warnLbl = FlockoTheme.MakeLabel(scoreBar, "CASH INSUFFISANT", Fonts.Bold, 12, Colors.Danger)
		warnLbl.Position = UDim2.new(1, 8, 0, 46)
		warnLbl.Size = UDim2.fromOffset(140, 20)
		warnLbl.TextStrokeTransparency = 0.45
		task.delay(1.1, function()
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

lobbyTeamsRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: LobbyTeamCountsPayload
	lobbyTeamCounts = {
		TaskForce = if typeof(payload.TaskForce) == "number" then payload.TaskForce else 0,
		OpFor = if typeof(payload.OpFor) == "number" then payload.OpFor else 0,
		Auto = if typeof(payload.Auto) == "number" then payload.Auto else 0,
	}
	refreshLobbyVisuals()
end)

teamSwitchFeedbackRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: TeamSwitchFeedbackPayload
	if payload.Success then
		if payload.Team == "TaskForce" or payload.Team == "OpFor" then
			selectedTeamPref = payload.Team
		end
		setTeamSelectOpen(false)
		if latestMatchState ~= nil then
			updateVisibilityAndHUD(latestMatchState)
		end
	elseif typeof(payload.Message) == "string" and payload.Message ~= "" then
		tsFeedbackLbl.Text = payload.Message
		tsFeedbackLbl.TextColor3 = Colors.Danger
	end
end)

localPlayer:GetAttributeChangedSignal("MatchTeam"):Connect(function()
	if latestMatchState ~= nil then
		updateVisibilityAndHUD(latestMatchState)
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if input.KeyCode == Enum.KeyCode.Tab then
		isTabHeld = true
		if (currentPhase == "InProgress" or currentPhase == "Countdown") and not isArsenalOpen and not isTeamSelectOpen then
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
	elseif input.KeyCode == Enum.KeyCode.T and not gameProcessed then
		if (currentPhase == "InProgress" or currentPhase == "Countdown") and latestMatchState ~= nil and latestMatchState.Mode == "TDM" then
			AudioManager.Play2D("Equip")
			setTeamSelectOpen(not isTeamSelectOpen)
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
	respawnBanner.Visible = isDeadInMatch and not isArsenalOpen and not isTeamSelectOpen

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
			LobbyScene.StepCamera(dt, cam)
		end
	end
end)
