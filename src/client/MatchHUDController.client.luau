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
local equipAttachmentRemote = remotesFolder:WaitForChild("EquipAttachmentRequest") :: RemoteEvent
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

local safeTopY = FlockoTheme.GetTopbarSafeY(12)

-- État local UI
local selectedMode: GameMode = "TDM"
local selectedTeamPref: TeamPreference = "Auto"
local isTeamSelectOpen = false
local selectedLoadout: LoadoutPayload = {
	PrimaryId = WeaponConfig.DefaultLoadout.PrimaryId,
	SecondaryId = WeaponConfig.DefaultLoadout.SecondaryId,
	MeleeId = WeaponConfig.DefaultLoadout.MeleeId,
	GrenadeId = WeaponConfig.DefaultLoadout.GrenadeId,
}
local selectedArsenalCategory = "AssaultRifle"
local selectedCustomizeMode: "Skins" | "Attachments" = "Skins"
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
	EquippedAttachments = {},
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

local function getEquippedAttachmentsForWeapon(weaponId: WeaponConfig.WeaponId): WeaponConfig.WeaponAttachments?
	if currentProfile.EquippedAttachments == nil then
		return nil
	end
	return currentProfile.EquippedAttachments[weaponId] :: WeaponConfig.WeaponAttachments?
end

-- ============================================================
-- 1. LOBBY STYLE ARSENAL (COLONNE GAUCHE SOUS TOPBAR + OPÉRATEUR 3D À DROITE)
-- ============================================================
local lobbyOverlay = Instance.new("Frame")
lobbyOverlay.Name = "LobbyOverlay"
lobbyOverlay.Size = UDim2.fromScale(1, 1)
lobbyOverlay.BackgroundTransparency = 1
lobbyOverlay.BorderSizePixel = 0
lobbyOverlay.Parent = screenGui

-- Pilule Profil & Floko Coins en HAUT À DROITE (hors zone boutons Roblox)
local profilePill = Instance.new("Frame")
profilePill.Name = "OperatorPill"
profilePill.AnchorPoint = Vector2.new(1, 0)
profilePill.Position = UDim2.new(1, -20, 0, 14)
profilePill.Size = UDim2.fromOffset(338, 56)
profilePill.ZIndex = 4
profilePill.Parent = lobbyOverlay
local profileCard = FlockoTheme.StyleCard(profilePill, Colors.SurfaceLight, Colors.SurfaceDepth, 14, 2.5, 4)
FlockoTheme.AttachResponsiveScale(profilePill)

local profileAvatarFrame = Instance.new("Frame")
profileAvatarFrame.AnchorPoint = Vector2.new(0, 0.5)
profileAvatarFrame.Position = UDim2.new(0, 8, 0.5, 0)
profileAvatarFrame.Size = UDim2.fromOffset(38, 38)
profileAvatarFrame.BackgroundColor3 = Color3.fromRGB(214, 232, 255)
profileAvatarFrame.BorderSizePixel = 0
profileAvatarFrame.ClipsDescendants = true
profileAvatarFrame.Parent = profileCard.Face
FlockoTheme.AddPillCorner(profileAvatarFrame)
FlockoTheme.AddStroke(profileAvatarFrame, 2, Colors.Ink, 0)

local profileAvatarImg = Instance.new("ImageLabel")
profileAvatarImg.Size = UDim2.fromScale(1, 1)
profileAvatarImg.BackgroundTransparency = 1
profileAvatarImg.ScaleType = Enum.ScaleType.Crop
profileAvatarImg.Parent = profileAvatarFrame

task.spawn(function()
	local ok, content = pcall(function()
		return Players:GetUserThumbnailAsync(
			localPlayer.UserId,
			Enum.ThumbnailType.HeadShot,
			Enum.ThumbnailSize.Size100x100
		)
	end)
	if ok and typeof(content) == "string" and content ~= "" then
		profileAvatarImg.Image = content
	end
end)

local lvlBadge = Instance.new("Frame")
lvlBadge.Position = UDim2.fromOffset(54, 7)
lvlBadge.Size = UDim2.fromOffset(52, 20)
lvlBadge.Parent = profileCard.Face
FlockoTheme.StylePill(lvlBadge, Colors.Accent, 7, 1.8, Colors.Ink)

local lvlBadgeText = FlockoTheme.MakeLabel(lvlBadge, "NIV. 1", Fonts.Bold, 11, Colors.Ink, Enum.TextXAlignment.Center)
lvlBadgeText.Size = UDim2.fromScale(1, 1)

local rankTitleLbl = FlockoTheme.MakeLabel(profileCard.Face, "RECRUE", Fonts.Display, 15, Colors.Ink)
rankTitleLbl.Position = UDim2.fromOffset(112, 7)
rankTitleLbl.Size = UDim2.fromOffset(104, 20)
rankTitleLbl.TextTruncate = Enum.TextTruncate.AtEnd

local profileSubLbl = FlockoTheme.MakeLabel(profileCard.Face, localPlayer.DisplayName, Fonts.Body, 11, Colors.InkMuted)
profileSubLbl.Position = UDim2.fromOffset(54, 30)
profileSubLbl.Size = UDim2.fromOffset(158, 16)
profileSubLbl.TextTruncate = Enum.TextTruncate.AtEnd

-- Pilule Floko Coins dorée (façon monnaies Hypershot image 02)
local coinPill = Instance.new("Frame")
coinPill.AnchorPoint = Vector2.new(1, 0.5)
coinPill.Position = UDim2.new(1, -8, 0.5, 0)
coinPill.Size = UDim2.fromOffset(112, 34)
coinPill.Parent = profileCard.Face
FlockoTheme.StylePill(coinPill, Colors.CoinGold, nil, 2.2, Colors.Ink)

local coinIcon = Instance.new("Frame")
coinIcon.AnchorPoint = Vector2.new(0, 0.5)
coinIcon.Position = UDim2.new(0, 5, 0.5, 0)
coinIcon.Size = UDim2.fromOffset(24, 24)
coinIcon.BackgroundColor3 = Colors.AccentBright
coinIcon.BorderSizePixel = 0
coinIcon.Parent = coinPill
FlockoTheme.AddPillCorner(coinIcon)
FlockoTheme.AddStroke(coinIcon, 1.8, Colors.Ink, 0)

local coinIconLbl = FlockoTheme.MakeLabel(coinIcon, "F", Fonts.Display, 14, Colors.Ink, Enum.TextXAlignment.Center)
coinIconLbl.Size = UDim2.fromScale(1, 1)

local coinValueLbl = FlockoTheme.MakeLabel(coinPill, "250", Fonts.Display, 19, Colors.Ink, Enum.TextXAlignment.Right)
coinValueLbl.Position = UDim2.fromOffset(32, 0)
coinValueLbl.Size = UDim2.new(1, -42, 1, 0)

-- Menu FLOKO WAR épuré en BAS À DROITE (opérateur 3D bien dégagé à gauche)
local lobbyLeftCol = Instance.new("Frame")
lobbyLeftCol.Name = "LobbyMenuDock"
lobbyLeftCol.AnchorPoint = Vector2.new(1, 1)
lobbyLeftCol.Position = UDim2.new(1, -24, 1, -22)
lobbyLeftCol.Size = UDim2.fromOffset(430, 358)
lobbyLeftCol.BackgroundTransparency = 1
lobbyLeftCol.ZIndex = 4
lobbyLeftCol.Parent = lobbyOverlay
FlockoTheme.AttachResponsiveScale(lobbyLeftCol)

-- Titre du jeu FLOKO WAR (gros blanc contouré sombre, zéro boîte derrière)
local logoTitle = FlockoTheme.MakeOutlinedLabel(
	lobbyLeftCol,
	FlockoTheme.GameTitle,
	Fonts.Display,
	48,
	Colors.TextOnDark,
	Enum.TextXAlignment.Left,
	3.4
)
logoTitle.Position = UDim2.fromOffset(0, 0)
logoTitle.Size = UDim2.fromOffset(278, 50)

local logoTagPill = Instance.new("Frame")
logoTagPill.Position = UDim2.fromOffset(282, 13)
logoTagPill.Size = UDim2.fromOffset(132, 24)
logoTagPill.Parent = lobbyLeftCol
FlockoTheme.StylePill(logoTagPill, Colors.Accent, 8, 2, Colors.Ink)

local logoTagLbl = FlockoTheme.MakeLabel(logoTagPill, "5V5 ROBLOX", Fonts.Bold, 11, Colors.Ink, Enum.TextXAlignment.Center)
logoTagLbl.Size = UDim2.fromScale(1, 1)

-- Barre d'XP segmentée façon Arsenal (image 10)
local xpHeaderLbl = FlockoTheme.MakeOutlinedLabel(
	lobbyLeftCol,
	string.format("%s  •  Niveau 1", localPlayer.DisplayName),
	Fonts.Bold,
	13,
	Colors.TextOnDark,
	Enum.TextXAlignment.Left,
	2
)
xpHeaderLbl.Position = UDim2.fromOffset(2, 54)
xpHeaderLbl.Size = UDim2.fromOffset(260, 18)

local xpRightLbl = FlockoTheme.MakeOutlinedLabel(
	lobbyLeftCol,
	"0 / 100 XP",
	Fonts.Bold,
	12,
	Colors.AccentBright,
	Enum.TextXAlignment.Right,
	2
)
xpRightLbl.Position = UDim2.fromOffset(264, 54)
xpRightLbl.Size = UDim2.fromOffset(162, 18)

local xpSegContainer = Instance.new("Frame")
xpSegContainer.Name = "XpSegments"
xpSegContainer.Position = UDim2.fromOffset(2, 76)
xpSegContainer.Size = UDim2.fromOffset(424, 14)
xpSegContainer.BackgroundTransparency = 1
xpSegContainer.Parent = lobbyLeftCol

local XP_SEG_COUNT = 10
local xpSegFills: { Frame } = {}
local xpSegW = 39
local xpSegGap = 4

for i = 1, XP_SEG_COUNT do
	local segTrack = Instance.new("Frame")
	segTrack.Position = UDim2.fromOffset((i - 1) * (xpSegW + xpSegGap), 0)
	segTrack.Size = UDim2.fromOffset(xpSegW, 13)
	segTrack.BackgroundColor3 = Colors.SurfaceCream
	segTrack.BackgroundTransparency = 0.15
	segTrack.BorderSizePixel = 0
	segTrack.ClipsDescendants = true
	segTrack.Parent = xpSegContainer
	FlockoTheme.AddCorner(segTrack, 4)
	FlockoTheme.AddStroke(segTrack, 2, Colors.Ink, 0)

	local segFill = Instance.new("Frame")
	segFill.Size = UDim2.fromScale(0, 1)
	segFill.BackgroundColor3 = Colors.PlayGreen
	segFill.BorderSizePixel = 0
	segFill.Parent = segTrack
	table.insert(xpSegFills, segFill)
end

-- Gros bouton vert 3D JOUER (façon Arsenal image 10 + Hypershot image 02)
local launchBtn = Instance.new("TextButton")
launchBtn.Name = "LaunchMatchButton"
launchBtn.Position = UDim2.fromOffset(0, 104)
launchBtn.Size = UDim2.fromOffset(428, 64)
launchBtn.Text = ""
launchBtn.Parent = lobbyLeftCol
local launchBtnStyle = FlockoTheme.StyleButton(launchBtn, "Play", 14, 6)

-- Badge icône Play blanc à gauche du bouton JOUER (zéro emoji)
local playIconHolder = Instance.new("Frame")
playIconHolder.AnchorPoint = Vector2.new(0, 0.5)
playIconHolder.Position = UDim2.new(0, 14, 0.5, 0)
playIconHolder.Size = UDim2.fromOffset(38, 38)
playIconHolder.BackgroundColor3 = Colors.PlayGreenDark
playIconHolder.BorderSizePixel = 0
playIconHolder.ZIndex = launchBtnStyle.Face.ZIndex + 1
playIconHolder.Parent = launchBtnStyle.Face
FlockoTheme.AddCorner(playIconHolder, 9)

local playArrow = FlockoTheme.MakeLabel(playIconHolder, "▶", Fonts.Display, 22, Colors.TextOnDark, Enum.TextXAlignment.Center)
playArrow.Size = UDim2.fromScale(1, 1)
playArrow.ZIndex = playIconHolder.ZIndex + 1

local launchTitleLbl = FlockoTheme.MakeOutlinedLabel(
	launchBtnStyle.Face,
	"JOUER",
	Fonts.Display,
	32,
	Colors.TextOnDark,
	Enum.TextXAlignment.Left,
	2.8
)
launchTitleLbl.Position = UDim2.fromOffset(66, 4)
launchTitleLbl.Size = UDim2.new(1, -80, 0, 34)
launchTitleLbl.ZIndex = launchBtnStyle.Face.ZIndex + 1

local launchSubLbl = FlockoTheme.MakeLabel(
	launchBtnStyle.Face,
	"LANCER LA PARTIE",
	Fonts.Bold,
	11,
	Color3.fromRGB(232, 255, 240)
)
launchSubLbl.Position = UDim2.fromOffset(68, 38)
launchSubLbl.Size = UDim2.new(1, -80, 0, 16)
launchSubLbl.ZIndex = launchBtnStyle.Face.ZIndex + 1

-- Gros bouton ARSENAL (orange/or tactile avec résumé de la classe équipée)
local arsenalOpenBtn = Instance.new("TextButton")
arsenalOpenBtn.Name = "OpenArsenalButton"
arsenalOpenBtn.Position = UDim2.fromOffset(0, 178)
arsenalOpenBtn.Size = UDim2.fromOffset(428, 56)
arsenalOpenBtn.Text = ""
arsenalOpenBtn.Parent = lobbyLeftCol
local arsenalBtnStyle = FlockoTheme.StyleButton(arsenalOpenBtn, "Orange", 14, 5)

local arsenalIconBox = Instance.new("Frame")
arsenalIconBox.AnchorPoint = Vector2.new(0, 0.5)
arsenalIconBox.Position = UDim2.new(0, 14, 0.5, 0)
arsenalIconBox.Size = UDim2.fromOffset(34, 34)
arsenalIconBox.BackgroundColor3 = Colors.AccentOrangeDark
arsenalIconBox.BorderSizePixel = 0
arsenalIconBox.ZIndex = arsenalBtnStyle.Face.ZIndex + 1
arsenalIconBox.Parent = arsenalBtnStyle.Face
FlockoTheme.AddCorner(arsenalIconBox, 8)

local arsenalKeyLbl = FlockoTheme.MakeLabel(arsenalIconBox, "M", Fonts.Display, 18, Colors.TextOnDark, Enum.TextXAlignment.Center)
arsenalKeyLbl.Size = UDim2.fromScale(1, 1)
arsenalKeyLbl.ZIndex = arsenalIconBox.ZIndex + 1

local arsenalBtnTitle = FlockoTheme.MakeOutlinedLabel(
	arsenalBtnStyle.Face,
	"ARSENAL & SKINS",
	Fonts.Display,
	24,
	Colors.TextOnDark,
	Enum.TextXAlignment.Left,
	2.4
)
arsenalBtnTitle.Position = UDim2.fromOffset(60, 4)
arsenalBtnTitle.Size = UDim2.new(1, -74, 0, 26)
arsenalBtnTitle.ZIndex = arsenalBtnStyle.Face.ZIndex + 1

local classSummaryText = FlockoTheme.MakeLabel(
	arsenalBtnStyle.Face,
	"M4A1  •  G34  •  KARAMBIT",
	Fonts.Bold,
	11,
	Color3.fromRGB(255, 245, 224)
)
classSummaryText.Position = UDim2.fromOffset(61, 30)
classSummaryText.Size = UDim2.new(1, -74, 0, 16)
classSummaryText.ZIndex = arsenalBtnStyle.Face.ZIndex + 1

-- Sélecteur de Mode (3 cartes tactiles lumineuses)
local modeSectionLbl = FlockoTheme.MakeOutlinedLabel(
	lobbyLeftCol,
	"MODE DE JEU",
	Fonts.Bold,
	12,
	Colors.TextOnDark,
	Enum.TextXAlignment.Left,
	2
)
modeSectionLbl.Position = UDim2.fromOffset(2, 248)
modeSectionLbl.Size = UDim2.fromOffset(200, 18)

local modeDock = Instance.new("Frame")
modeDock.Name = "ModeDock"
modeDock.Position = UDim2.fromOffset(0, 270)
modeDock.Size = UDim2.fromOffset(428, 86)
modeDock.BackgroundTransparency = 1
modeDock.Parent = lobbyLeftCol

type StyledChoice = {
	Btn: TextButton,
	Style: FlockoTheme.RobloxButtonStyle,
}
type ModeCardRef = {
	Btn: TextButton,
	Style: FlockoTheme.RobloxButtonStyle,
	TagPill: Frame,
	Tag: TextLabel,
	Title: TextLabel,
	Meta: TextLabel,
}

local modeButtons: { [string]: ModeCardRef } = {}

local refreshLobbyVisuals: () -> ()

local modeCardsSpec: { { Id: GameMode, Tag: string, Title: string, Meta: string, TagCol: Color3 } } = {
	{ Id = "TDM", Tag = "5V5", Title = "MME", Meta = "40 ÉLIM.", TagCol = Colors.TeamTaskForce },
	{ Id = "FFA", Tag = "SOLO", Title = "MÊLÉE", Meta = "25 ÉLIM.", TagCol = Colors.AccentOrange },
	{ Id = "ZOMBIES", Tag = "TYCOON", Title = "CROUSTY", Meta = "VAGUES", TagCol = Colors.PlayGreen },
}

for idx, spec in modeCardsSpec do
	local btn = Instance.new("TextButton")
	btn.Name = "Mode_" .. spec.Id
	btn.Position = UDim2.fromOffset((idx - 1) * 145, 0)
	btn.Size = UDim2.fromOffset(138, 82)
	btn.Text = ""
	btn.Parent = modeDock
	local st = FlockoTheme.StyleButton(btn, "Neutral", 12, 4)

	local tagPill = Instance.new("Frame")
	tagPill.Position = UDim2.fromOffset(8, 8)
	tagPill.Size = UDim2.fromOffset(58, 18)
	tagPill.ZIndex = st.Face.ZIndex + 1
	tagPill.Parent = st.Face
	FlockoTheme.StylePill(tagPill, spec.TagCol, 6, 1.5, Colors.Ink)

	local tag = FlockoTheme.MakeLabel(tagPill, spec.Tag, Fonts.Bold, 10, Colors.TextOnDark, Enum.TextXAlignment.Center)
	tag.Size = UDim2.fromScale(1, 1)
	tag.ZIndex = tagPill.ZIndex + 1

	local title = FlockoTheme.MakeLabel(st.Face, spec.Title, Fonts.Display, 21, Colors.Ink)
	title.Position = UDim2.fromOffset(10, 30)
	title.Size = UDim2.new(1, -18, 0, 24)
	title.ZIndex = st.Face.ZIndex + 1

	local meta = FlockoTheme.MakeLabel(st.Face, spec.Meta, Fonts.Bold, 11, Colors.InkMuted)
	meta.Position = UDim2.fromOffset(10, 54)
	meta.Size = UDim2.new(1, -18, 0, 16)
	meta.ZIndex = st.Face.ZIndex + 1

	modeButtons[spec.Id] = { Btn = btn, Style = st, TagPill = tagPill, Tag = tag, Title = title, Meta = meta }

	btn.MouseButton1Click:Connect(function()
		selectedMode = spec.Id
		AudioManager.Play2D("Equip")
		FlockoTheme.PopScale(btn, 1.06, 0.14)
		refreshLobbyVisuals()
	end)
end

launchBtn.MouseButton1Click:Connect(function()
	AudioManager.Play2D("MatchStart")
	FlockoTheme.PopScale(launchBtn, 1.05, 0.14)
	local modeDef = GameConfig.Modes[selectedMode]
	startMatchRemote:FireServer({
		Mode = selectedMode,
		TotalCombatants = modeDef.DefaultCombatants,
		Difficulty = "Recruit",
	})
end)

refreshLobbyVisuals = function(): ()
	local isCrousty = (selectedMode == "ZOMBIES")
	local isTdm = (selectedMode == "TDM")

	for modeId, item in modeButtons do
		local active = (selectedMode == modeId)
		item.Style.SetActive(active)
		item.Title.TextColor3 = Colors.Ink
		item.Meta.TextColor3 = if active then Colors.Ink else Colors.InkMuted
	end

	launchTitleLbl.Text = if isCrousty then "DÉFENDRE" else "JOUER"
	launchSubLbl.Text = if isCrousty
		then "TASTY CROUSTY  •  VAGUES TYCOON"
		elseif isTdm then "MME 5V5  •  BOTS ADAPTATIFS"
		else "MÊLÉE GÉNÉRALE  •  BOTS ADAPTATIFS"
end

refreshLobbyVisuals()

-- ============================================================
-- 1B. ARSENAL LUMINEUX EN GRILLE 3D (INSPIRÉ IMAGE 08)
-- ============================================================
local arsenalBackdrop = Instance.new("Frame")
arsenalBackdrop.Name = "ArsenalBackdrop"
arsenalBackdrop.Size = UDim2.fromScale(1, 1)
arsenalBackdrop.BackgroundColor3 = Color3.fromRGB(20, 28, 44)
arsenalBackdrop.BackgroundTransparency = 0.55
arsenalBackdrop.BorderSizePixel = 0
arsenalBackdrop.Visible = false
arsenalBackdrop.ZIndex = 19
arsenalBackdrop.Parent = screenGui

local arsenalPanel = Instance.new("Frame")
arsenalPanel.Name = "ArsenalPanel"
arsenalPanel.AnchorPoint = Vector2.new(0.5, 0.5)
arsenalPanel.Position = UDim2.new(0.5, 0, 0.5, 16)
arsenalPanel.Size = UDim2.fromOffset(1060, 580)
arsenalPanel.Visible = false
arsenalPanel.ZIndex = 20
arsenalPanel.Parent = screenGui
local arsenalCard = FlockoTheme.StyleCard(arsenalPanel, Colors.SurfaceLight, Colors.SurfaceDepth, 16, 3, 6)
FlockoTheme.AttachResponsiveScale(arsenalPanel)

local arsenalHeader = Instance.new("Frame")
arsenalHeader.Size = UDim2.new(1, 0, 0, 58)
arsenalHeader.BackgroundColor3 = Colors.SurfaceCream
arsenalHeader.BorderSizePixel = 0
arsenalHeader.Parent = arsenalCard.Face
FlockoTheme.AddHairline(arsenalHeader, UDim2.new(0, 0, 1, -2), UDim2.new(1, 0, 0, 2), Colors.Border, 0)

local arsenalTitle = FlockoTheme.MakeLabel(arsenalHeader, "ARSENAL", Fonts.Display, 30, Colors.Ink)
arsenalTitle.Position = UDim2.fromOffset(22, 11)
arsenalTitle.Size = UDim2.fromOffset(180, 34)

local arsenalSubTag = Instance.new("Frame")
arsenalSubTag.Position = UDim2.fromOffset(172, 18)
arsenalSubTag.Size = UDim2.fromOffset(144, 22)
arsenalSubTag.Parent = arsenalHeader
FlockoTheme.StylePill(arsenalSubTag, Colors.Accent, 7, 1.8, Colors.Ink)

local arsenalSubTagLbl = FlockoTheme.MakeLabel(arsenalSubTag, "CLASSE & SKINS", Fonts.Bold, 11, Colors.Ink, Enum.TextXAlignment.Center)
arsenalSubTagLbl.Size = UDim2.fromScale(1, 1)

local arsenalCoinsPill = Instance.new("Frame")
arsenalCoinsPill.AnchorPoint = Vector2.new(1, 0.5)
arsenalCoinsPill.Position = UDim2.new(1, -166, 0.5, 0)
arsenalCoinsPill.Size = UDim2.fromOffset(124, 34)
arsenalCoinsPill.Parent = arsenalHeader
FlockoTheme.StylePill(arsenalCoinsPill, Colors.CoinGold, nil, 2.2, Colors.Ink)

local arsenalCoinsLabel = FlockoTheme.MakeLabel(
	arsenalCoinsPill,
	"250 FC",
	Fonts.Display,
	19,
	Colors.Ink,
	Enum.TextXAlignment.Center
)
arsenalCoinsLabel.Size = UDim2.fromScale(1, 1)

local closeArsenalBtn = Instance.new("TextButton")
closeArsenalBtn.AnchorPoint = Vector2.new(1, 0.5)
closeArsenalBtn.Position = UDim2.new(1, -16, 0.5, 0)
closeArsenalBtn.Size = UDim2.fromOffset(136, 40)
closeArsenalBtn.Font = Fonts.Display
closeArsenalBtn.TextSize = 20
closeArsenalBtn.TextColor3 = Colors.TextOnDark
closeArsenalBtn.Text = "VALIDER"
closeArsenalBtn.Parent = arsenalHeader
FlockoTheme.StyleButton(closeArsenalBtn, "Play", 10, 4)

-- Bandeau des 4 vignettes 3D équipées ([1], [2], [3], [G])
local equippedStrip = Instance.new("Frame")
equippedStrip.Position = UDim2.fromOffset(16, 66)
equippedStrip.Size = UDim2.new(1, -32, 0, 74)
equippedStrip.BackgroundTransparency = 1
equippedStrip.Parent = arsenalCard.Face

type SlotThumbCard = {
	Btn: TextButton,
	Style: FlockoTheme.RobloxButtonStyle,
	Viewport: WeaponViewport.ViewportHandle,
	NameLbl: TextLabel,
	SkinLbl: TextLabel,
}

local function makeEquippedThumb(slotIdx: number, keyTag: string, slotLabel: string, xScale: number, xOffset: number): SlotThumbCard
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.new(xScale, xOffset, 0, 0)
	btn.Size = UDim2.new(0.25, -7, 1, 0)
	btn.Text = ""
	btn.Parent = equippedStrip
	local st = FlockoTheme.StyleButton(btn, "Neutral", 11, 3)

	local vpBox = Instance.new("Frame")
	vpBox.Position = UDim2.fromOffset(6, 5)
	vpBox.Size = UDim2.fromOffset(88, 60)
	vpBox.BackgroundColor3 = Colors.ViewportBg
	vpBox.BorderSizePixel = 0
	vpBox.ZIndex = st.Face.ZIndex + 1
	vpBox.Parent = st.Face
	FlockoTheme.AddCorner(vpBox, 8)

	local vpHandle = WeaponViewport.Create(vpBox, "SlotThumb_" .. tostring(slotIdx), UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

	local keyBadge = Instance.new("Frame")
	keyBadge.Position = UDim2.fromOffset(100, 7)
	keyBadge.Size = UDim2.fromOffset(20, 18)
	keyBadge.ZIndex = st.Face.ZIndex + 1
	keyBadge.Parent = st.Face
	FlockoTheme.StylePill(keyBadge, Colors.Accent, 5, 1.5, Colors.Ink)

	local keyLbl = FlockoTheme.MakeLabel(keyBadge, keyTag, Fonts.Display, 12, Colors.Ink, Enum.TextXAlignment.Center)
	keyLbl.Size = UDim2.fromScale(1, 1)
	keyLbl.ZIndex = keyBadge.ZIndex + 1

	local tagLbl = FlockoTheme.MakeLabel(st.Face, slotLabel, Fonts.Bold, 10, Colors.InkMuted)
	tagLbl.Position = UDim2.fromOffset(124, 9)
	tagLbl.Size = UDim2.new(1, -130, 0, 14)
	tagLbl.ZIndex = st.Face.ZIndex + 1

	local nameLbl = FlockoTheme.MakeLabel(st.Face, "-", Fonts.Display, 18, Colors.Ink)
	nameLbl.Position = UDim2.fromOffset(100, 27)
	nameLbl.Size = UDim2.new(1, -106, 0, 22)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.ZIndex = st.Face.ZIndex + 1

	local skinLbl = FlockoTheme.MakeLabel(st.Face, "STANDARD", Fonts.Body, 10, Colors.InkSoft)
	skinLbl.Position = UDim2.fromOffset(100, 50)
	skinLbl.Size = UDim2.new(1, -106, 0, 14)
	skinLbl.ZIndex = st.Face.ZIndex + 1

	return {
		Btn = btn,
		Style = st,
		Viewport = vpHandle,
		NameLbl = nameLbl,
		SkinLbl = skinLbl,
	}
end

local primaryThumb = makeEquippedThumb(1, "1", "PRINCIPALE", 0, 0)
local secondaryThumb = makeEquippedThumb(2, "2", "SECONDAIRE", 0.25, 2)
local meleeThumb = makeEquippedThumb(3, "3", "COUTEAU", 0.5, 4)
local grenadeThumb = makeEquippedThumb(4, "G", "GRENADE", 0.75, 6)

-- Colonne catégories à gauche
local categoryColumn = Instance.new("Frame")
categoryColumn.Position = UDim2.fromOffset(16, 150)
categoryColumn.Size = UDim2.fromOffset(140, 410)
categoryColumn.BackgroundTransparency = 1
categoryColumn.Parent = arsenalCard.Face

local catLayout = Instance.new("UIListLayout")
catLayout.Padding = UDim.new(0, 6)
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

-- Grille centrale d'armes 3D (2 colonnes façon image 08)
local itemsScroll = Instance.new("ScrollingFrame")
itemsScroll.Position = UDim2.fromOffset(166, 150)
itemsScroll.Size = UDim2.fromOffset(546, 410)
itemsScroll.BackgroundColor3 = Colors.SurfaceCream
itemsScroll.BorderSizePixel = 0
itemsScroll.ScrollBarThickness = 5
itemsScroll.ScrollBarImageColor3 = Colors.InkSoft
itemsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
itemsScroll.CanvasSize = UDim2.fromOffset(0, 0)
itemsScroll.Parent = arsenalCard.Face
FlockoTheme.AddCorner(itemsScroll, 12)
FlockoTheme.AddStroke(itemsScroll, 2, Colors.Border, 0)

local itemsPad = Instance.new("UIPadding")
itemsPad.PaddingTop = UDim.new(0, 10)
itemsPad.PaddingBottom = UDim.new(0, 10)
itemsPad.PaddingLeft = UDim.new(0, 10)
itemsPad.PaddingRight = UDim.new(0, 10)
itemsPad.Parent = itemsScroll

local itemsGridLayout = Instance.new("UIGridLayout")
itemsGridLayout.CellSize = UDim2.fromOffset(254, 146)
itemsGridLayout.CellPadding = UDim2.fromOffset(12, 12)
itemsGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
itemsGridLayout.Parent = itemsScroll

-- Panneau droit : Aperçu 3D rotatif + Stats + 6 Skins + Gros bouton ÉQUIPER (image 08)
local previewPanel = Instance.new("Frame")
previewPanel.Position = UDim2.fromOffset(722, 150)
previewPanel.Size = UDim2.fromOffset(322, 410)
previewPanel.Parent = arsenalCard.Face
local previewCard = FlockoTheme.StyleCard(previewPanel, Colors.SurfaceCream, Colors.SurfaceDepth, 12, 2.2, 4)

local previewTitleLbl = FlockoTheme.MakeLabel(previewCard.Face, "M4A1 TACTICAL", Fonts.Display, 23, Colors.Ink)
previewTitleLbl.Position = UDim2.fromOffset(14, 8)
previewTitleLbl.Size = UDim2.new(1, -28, 0, 26)
previewTitleLbl.TextTruncate = Enum.TextTruncate.AtEnd

local mainViewportFrame = Instance.new("Frame")
mainViewportFrame.Position = UDim2.fromOffset(12, 36)
mainViewportFrame.Size = UDim2.new(1, -24, 0, 128)
mainViewportFrame.BackgroundColor3 = Colors.ViewportActiveBg
mainViewportFrame.BorderSizePixel = 0
mainViewportFrame.Parent = previewCard.Face
FlockoTheme.AddCorner(mainViewportFrame, 10)
FlockoTheme.AddStroke(mainViewportFrame, 2, Colors.Ink, 0)

local mainPreviewHandle = WeaponViewport.Create(mainViewportFrame, "MainWeapon3D", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

local previewStatsBox = Instance.new("Frame")
previewStatsBox.Position = UDim2.fromOffset(12, 170)
previewStatsBox.Size = UDim2.new(1, -24, 0, 56)
previewStatsBox.BackgroundTransparency = 1
previewStatsBox.Parent = previewCard.Face

local skinSecLbl = FlockoTheme.MakeLabel(previewCard.Face, "SKINS", Fonts.Bold, 11, Colors.InkMuted)
skinSecLbl.Position = UDim2.fromOffset(14, 224)
skinSecLbl.Size = UDim2.new(0.42, 0, 0, 18)

local modeToggleBar = Instance.new("Frame")
modeToggleBar.AnchorPoint = Vector2.new(1, 0)
modeToggleBar.Position = UDim2.new(1, -12, 0, 222)
modeToggleBar.Size = UDim2.fromOffset(168, 22)
modeToggleBar.BackgroundTransparency = 1
modeToggleBar.Parent = previewCard.Face

local skinsModeBtn = Instance.new("TextButton")
skinsModeBtn.Position = UDim2.fromOffset(0, 0)
skinsModeBtn.Size = UDim2.fromOffset(66, 22)
skinsModeBtn.Font = Fonts.Bold
skinsModeBtn.TextSize = 10
skinsModeBtn.Text = "SKINS"
skinsModeBtn.Parent = modeToggleBar
local skinsModeSt = FlockoTheme.StyleButton(skinsModeBtn, "Neutral", 6, 2)
skinsModeSt.SetActive(true)

local attModeBtn = Instance.new("TextButton")
attModeBtn.Position = UDim2.fromOffset(72, 0)
attModeBtn.Size = UDim2.fromOffset(96, 22)
attModeBtn.Font = Fonts.Bold
attModeBtn.TextSize = 10
attModeBtn.Text = "ÉQUIPEMENTS"
attModeBtn.Parent = modeToggleBar
local attModeSt = FlockoTheme.StyleButton(attModeBtn, "Neutral", 6, 2)

local skinGrid = Instance.new("Frame")
skinGrid.Position = UDim2.fromOffset(12, 248)
skinGrid.Size = UDim2.new(1, -24, 0, 104)
skinGrid.BackgroundTransparency = 1
skinGrid.Parent = previewCard.Face

local skinGridLayout = Instance.new("UIGridLayout")
skinGridLayout.CellSize = UDim2.fromOffset(144, 31)
skinGridLayout.CellPadding = UDim2.fromOffset(8, 4)
skinGridLayout.Parent = skinGrid

local attachGrid = Instance.new("ScrollingFrame")
attachGrid.Position = UDim2.fromOffset(12, 248)
attachGrid.Size = UDim2.new(1, -24, 0, 104)
attachGrid.BackgroundTransparency = 1
attachGrid.BorderSizePixel = 0
attachGrid.ScrollBarThickness = 4
attachGrid.ScrollBarImageColor3 = Colors.BorderDark
attachGrid.CanvasSize = UDim2.new(0, 0, 0, 0)
attachGrid.AutomaticCanvasSize = Enum.AutomaticSize.Y
attachGrid.Visible = false
attachGrid.Parent = previewCard.Face

local attachGridLayout = Instance.new("UIGridLayout")
attachGridLayout.CellSize = UDim2.fromOffset(141, 33)
attachGridLayout.CellPadding = UDim2.fromOffset(6, 4)
attachGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
attachGridLayout.Parent = attachGrid

local previewEquipBtn = Instance.new("TextButton")
previewEquipBtn.Name = "PreviewEquipButton"
previewEquipBtn.AnchorPoint = Vector2.new(0, 1)
previewEquipBtn.Position = UDim2.new(0, 12, 1, -8)
previewEquipBtn.Size = UDim2.new(1, -24, 0, 42)
previewEquipBtn.Font = Fonts.Display
previewEquipBtn.TextSize = 20
previewEquipBtn.TextColor3 = Colors.Ink
previewEquipBtn.Text = "ÉQUIPER"
previewEquipBtn.Parent = previewCard.Face
local previewEquipStyle = FlockoTheme.StyleButton(previewEquipBtn, "Primary", 10, 4)

local renderPreviewAndSkins: () -> ()
local renderArsenalItems: () -> ()

local function makeStatBar(parent: Instance, label: string, ratio: number, posX: number, posY: number, barW: number): ()
	local lbl = FlockoTheme.MakeLabel(parent, label, Fonts.Bold, 10, Colors.InkMuted)
	lbl.Position = UDim2.fromOffset(posX, posY)
	lbl.Size = UDim2.fromOffset(58, 14)

	local bg = Instance.new("Frame")
	bg.Position = UDim2.fromOffset(posX + 58, posY + 3)
	bg.Size = UDim2.fromOffset(barW, 8)
	bg.BackgroundColor3 = Colors.SurfaceSoft
	bg.BorderSizePixel = 0
	bg.ClipsDescendants = true
	bg.Parent = parent
	FlockoTheme.AddPillCorner(bg)
	FlockoTheme.AddStroke(bg, 1.4, Colors.Ink, 0.2)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(ratio, 0.08, 1), 1)
	fill.BackgroundColor3 = Colors.AccentOrange
	fill.BorderSizePixel = 0
	fill.Parent = bg
	FlockoTheme.AddPillCorner(fill)
end

local function updateLoadoutSummaries(): ()
	local pStats = WeaponConfig.Weapons[selectedLoadout.PrimaryId]
	local sStats = WeaponConfig.Weapons[selectedLoadout.SecondaryId]
	local mStats = WeaponConfig.Weapons[selectedLoadout.MeleeId]
	local gStats = WeaponConfig.Grenades[selectedLoadout.GrenadeId]
	classSummaryText.Text = string.format("%s  •  %s  •  %s", upperFR(pStats.Id), upperFR(sStats.Id), upperFR(mStats.Id))

	local pSkin = getEquippedSkinForWeapon(selectedLoadout.PrimaryId)
	local sSkin = getEquippedSkinForWeapon(selectedLoadout.SecondaryId)
	local mSkin = getEquippedSkinForWeapon(selectedLoadout.MeleeId)
	local pAtt = getEquippedAttachmentsForWeapon(selectedLoadout.PrimaryId)
	local sAtt = getEquippedAttachmentsForWeapon(selectedLoadout.SecondaryId)

	primaryThumb.NameLbl.Text = upperFR(pStats.DisplayName)
	primaryThumb.SkinLbl.Text = upperFR(WeaponConfig.GetSkinById(pSkin).DisplayName)
	WeaponViewport.ShowWeapon(primaryThumb.Viewport, selectedLoadout.PrimaryId, pSkin, pAtt)

	secondaryThumb.NameLbl.Text = upperFR(sStats.DisplayName)
	secondaryThumb.SkinLbl.Text = upperFR(WeaponConfig.GetSkinById(sSkin).DisplayName)
	WeaponViewport.ShowWeapon(secondaryThumb.Viewport, selectedLoadout.SecondaryId, sSkin, sAtt)

	meleeThumb.NameLbl.Text = upperFR(mStats.DisplayName)
	meleeThumb.SkinLbl.Text = upperFR(WeaponConfig.GetSkinById(mSkin).DisplayName)
	WeaponViewport.ShowWeapon(meleeThumb.Viewport, selectedLoadout.MeleeId, mSkin)

	grenadeThumb.NameLbl.Text = upperFR(gStats.DisplayName)
	grenadeThumb.SkinLbl.Text = "X" .. tostring(gStats.MaxCount)
	WeaponViewport.ShowGrenade(grenadeThumb.Viewport, selectedLoadout.GrenadeId)

	arsenalCoinsLabel.Text = string.format("%d FC", currentProfile.FlokoCoins)
	LobbyScene.SetEquippedWeapon(selectedLoadout.PrimaryId, pSkin, pAtt)
end

previewEquipBtn.MouseButton1Click:Connect(function()
	if previewedGrenadeId ~= nil then
		local gId = previewedGrenadeId
		if not ProgressionConfig.IsItemUnlocked(currentProfile.Level, gId) then
			return
		end
		selectedLoadout.GrenadeId = gId
		AudioManager.Play2D("Equip")
		selectLoadoutRemote:FireServer(selectedLoadout)
		updateLoadoutSummaries()
		renderPreviewAndSkins()
		renderArsenalItems()
		return
	end

	local wId = previewedWeaponId or selectedLoadout.PrimaryId
	if not ProgressionConfig.IsItemUnlocked(currentProfile.Level, wId) then
		return
	end
	local stats = WeaponConfig.Weapons[wId]
	if stats.SlotType == "Secondary" then
		selectedLoadout.SecondaryId = wId
	elseif stats.SlotType == "Melee" then
		selectedLoadout.MeleeId = wId
	else
		selectedLoadout.PrimaryId = wId
	end
	AudioManager.Play2D("Equip")
	FlockoTheme.PopScale(previewEquipBtn, 1.06, 0.14)
	selectLoadoutRemote:FireServer(selectedLoadout)
	updateLoadoutSummaries()
	renderPreviewAndSkins()
	renderArsenalItems()
end)

renderPreviewAndSkins = function(): ()
	for _, child in skinGrid:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	for _, child in attachGrid:GetChildren() do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	for _, child in previewStatsBox:GetChildren() do
		child:Destroy()
	end

	arsenalCoinsLabel.Text = string.format("%d FC", currentProfile.FlokoCoins)

	if previewedGrenadeId ~= nil then
		modeToggleBar.Visible = false
		skinGrid.Visible = false
		attachGrid.Visible = false
		local gStats = WeaponConfig.Grenades[previewedGrenadeId]
		local isUnlocked = ProgressionConfig.IsItemUnlocked(currentProfile.Level, previewedGrenadeId)
		local isEquipped = (selectedLoadout.GrenadeId == previewedGrenadeId)
		local reqLevel = ProgressionConfig.GetUnlockLevel(previewedGrenadeId)

		previewTitleLbl.Text = upperFR(gStats.DisplayName)
		skinSecLbl.Text = string.format("GRENADE  •  X%d  •  DÉGÂTS %d", gStats.MaxCount, gStats.Damage)
		WeaponViewport.ShowGrenade(mainPreviewHandle, previewedGrenadeId)
		makeStatBar(previewStatsBox, "DÉGÂTS", math.clamp(gStats.Damage / 160, 0.15, 1), 0, 8, 220)
		makeStatBar(previewStatsBox, "PORTÉE", math.clamp(gStats.Radius / 34, 0.2, 1), 0, 30, 220)

		if not isUnlocked then
			previewEquipStyle.SetColors(Colors.Danger, Colors.DangerBright, Colors.DangerDark)
			FlockoTheme.SetButtonLabelText(previewEquipBtn, "NIV. " .. tostring(reqLevel) .. " REQUIS", Colors.TextOnDark)
		elseif isEquipped then
			previewEquipStyle.SetColors(Colors.PlayGreen, Colors.PlayGreenBright, Colors.PlayGreenDark)
			FlockoTheme.SetButtonLabelText(previewEquipBtn, "ÉQUIPÉE ✓", Colors.TextOnDark)
		else
			previewEquipStyle.SetColors(Colors.Accent, Colors.AccentBright, Colors.AccentDark)
			FlockoTheme.SetButtonLabelText(previewEquipBtn, "ÉQUIPER", Colors.Ink)
		end
		return
	end

	modeToggleBar.Visible = true
	local wId = previewedWeaponId or selectedLoadout.PrimaryId
	local wStats = WeaponConfig.Weapons[wId]
	local activeSkinId = getEquippedSkinForWeapon(wId)
	local activeAtts = getEquippedAttachmentsForWeapon(wId)
	local effStats = WeaponConfig.ResolveEffectiveStats(wStats, activeAtts)
	local wKills = currentProfile.WeaponKills[wId] or 0
	local isUnlocked = ProgressionConfig.IsItemUnlocked(currentProfile.Level, wId)
	local reqLevel = ProgressionConfig.GetUnlockLevel(wId)
	local isEquipped = (
		selectedLoadout.PrimaryId == wId
		or selectedLoadout.SecondaryId == wId
		or selectedLoadout.MeleeId == wId
	)

	previewTitleLbl.Text = upperFR(wStats.DisplayName)
	WeaponViewport.ShowWeapon(mainPreviewHandle, wId, activeSkinId, activeAtts)

	local dmgRatio = math.clamp((effStats.Damage * effStats.Pellets) / 110, 0.15, 1)
	local rpmRatio = math.clamp(effStats.FireRateRPM / 1120, 0.1, 1)
	local rangeRatio = math.clamp(effStats.Range / 600, 0.12, 1)
	makeStatBar(previewStatsBox, "DÉGÂTS", dmgRatio, 0, 4, 84)
	makeStatBar(previewStatsBox, "CADENCE", rpmRatio, 152, 4, 84)
	makeStatBar(previewStatsBox, "PORTÉE", rangeRatio, 0, 28, 84)
	local extraVal = if effStats.Category == "Melee"
		then string.format("VIT. %.0f", effStats.SprintSpeed)
		else string.format("CHARG. %d", effStats.MagazineSize)
	local extraLbl = FlockoTheme.MakeLabel(previewStatsBox, extraVal, Fonts.Bold, 11, Colors.Ink)
	extraLbl.Position = UDim2.fromOffset(152, 26)
	extraLbl.Size = UDim2.fromOffset(140, 16)

	if not isUnlocked then
		previewEquipStyle.SetColors(Colors.Danger, Colors.DangerBright, Colors.DangerDark)
		FlockoTheme.SetButtonLabelText(previewEquipBtn, "NIV. " .. tostring(reqLevel) .. " REQUIS", Colors.TextOnDark)
	elseif isEquipped then
		previewEquipStyle.SetColors(Colors.PlayGreen, Colors.PlayGreenBright, Colors.PlayGreenDark)
		FlockoTheme.SetButtonLabelText(previewEquipBtn, "ÉQUIPÉE ✓", Colors.TextOnDark)
	else
		previewEquipStyle.SetColors(Colors.Accent, Colors.AccentBright, Colors.AccentDark)
		FlockoTheme.SetButtonLabelText(previewEquipBtn, "ÉQUIPER", Colors.Ink)
	end

	skinsModeSt.SetActive(selectedCustomizeMode == "Skins")
	attModeSt.SetActive(selectedCustomizeMode == "Attachments")

	if selectedCustomizeMode == "Attachments" then
		skinGrid.Visible = false
		attachGrid.Visible = true
		skinSecLbl.Text = string.format("ÉQUIPEMENTS • %d KILLS", wKills)

		local slotLabels: { [string]: string } = {
			Optic = "OPTIQUE",
			Muzzle = "CANON",
			Underbarrel = "POIGNÉE",
			Magazine = "CHARG.",
		}
		local orderCount = 0
		for _, attId in WeaponConfig.AttachmentCatalog do
			if WeaponConfig.IsAttachmentSupported(wId, attId) then
				orderCount += 1
				local def = WeaponConfig.GetAttachmentById(attId)
				if def ~= nil then
					local reqKills = WeaponConfig.GetAttachmentUnlockKills(attId)
					local isAttUnlocked = WeaponConfig.IsAttachmentUnlocked(wKills, attId)
					local currentSlotVal = if activeAtts ~= nil then (activeAtts :: { [string]: string? })[def.Slot] else nil
					local isAttEquipped = (currentSlotVal == attId)

					local btn = Instance.new("TextButton")
					btn.Text = ""
					btn.LayoutOrder = orderCount
					btn.Parent = attachGrid
					local st = FlockoTheme.StyleButton(btn, "Neutral", 8, 3)
					st.SetActive(isAttEquipped)

					local tagTxt = slotLabels[def.Slot] or upperFR(def.Slot)
					local shortName = upperFR(def.DisplayName)
						:gsub("VISEUR ", "")
						:gsub("LUNETTE ", "")
						:gsub("TACTIQUE ", "")
						:gsub("CHARGEUR ", "CHARG. ")
					local titleLbl = FlockoTheme.MakeLabel(st.Face, shortName, Fonts.Bold, 9.5, Colors.Ink)
					titleLbl.Position = UDim2.fromOffset(6, 2)
					titleLbl.Size = UDim2.new(1, -12, 0, 13)
					titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
					titleLbl.ZIndex = st.Face.ZIndex + 1

					local stStr = if isAttEquipped
						then tagTxt .. " • ACTIF ✓"
						elseif isAttUnlocked then tagTxt .. " • DÉBLOQUÉ"
						else string.format("%s • %d/%d KILLS", tagTxt, wKills, reqKills)
					local stCol = if isAttEquipped
						then Colors.PlayGreenDark
						elseif isAttUnlocked then Colors.AccentOrangeDark
						else Colors.DangerDark
					local subLbl = FlockoTheme.MakeLabel(st.Face, stStr, Fonts.Bold, 8.5, stCol)
					subLbl.Position = UDim2.fromOffset(6, 16)
					subLbl.Size = UDim2.new(1, -12, 0, 12)
					subLbl.TextTruncate = Enum.TextTruncate.AtEnd
					subLbl.ZIndex = st.Face.ZIndex + 1

					btn.MouseButton1Click:Connect(function()
						if not isAttUnlocked then
							AudioManager.Play2D("Equip")
							return
						end
						AudioManager.Play2D("WallBuy")
						local nextAttId: string = if isAttEquipped then "" else attId
						equipAttachmentRemote:FireServer(wId, def.Slot, nextAttId)
					end)
				end
			end
		end

		if orderCount == 0 then
			local emptyLbl = FlockoTheme.MakeLabel(attachGrid, "AUCUN ÉQUIPEMENT COMPATIBLE", Fonts.Bold, 11, Colors.InkMuted, Enum.TextXAlignment.Center)
			emptyLbl.Size = UDim2.fromScale(1, 0.7)
		end
		return
	end

	skinGrid.Visible = true
	attachGrid.Visible = false
	skinSecLbl.Text = "SKINS  •  " .. upperFR(wStats.Id)

	for _, skinId in WeaponConfig.SkinCatalog do
		local skin = WeaponConfig.Skins[skinId]
		local isOwned = (skin.PriceCoins <= 0) or (currentProfile.OwnedSkins[skinId] == true)
		local isSkinEquipped = (activeSkinId == skinId)
		local canAfford = currentProfile.FlokoCoins >= skin.PriceCoins

		local btn = Instance.new("TextButton")
		btn.Text = ""
		btn.Parent = skinGrid
		local st = FlockoTheme.StyleButton(btn, "Neutral", 8, 3)
		st.SetActive(isSkinEquipped)

		local swatchColor = skin.AccentColor or skin.PrimaryColor or Colors.Border
		local swatch = Instance.new("Frame")
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.Position = UDim2.new(0, 6, 0.5, 0)
		swatch.Size = UDim2.fromOffset(14, 14)
		swatch.BackgroundColor3 = swatchColor
		swatch.BorderSizePixel = 0
		swatch.ZIndex = st.Face.ZIndex + 1
		swatch.Parent = st.Face
		FlockoTheme.AddPillCorner(swatch)
		FlockoTheme.AddStroke(swatch, 1.5, Colors.Ink, 0)

		local sName = FlockoTheme.MakeLabel(st.Face, upperFR(skin.DisplayName), Fonts.Bold, 10, Colors.Ink)
		sName.Position = UDim2.fromOffset(25, 2)
		sName.Size = UDim2.new(1, -28, 0, 12)
		sName.TextTruncate = Enum.TextTruncate.AtEnd
		sName.ZIndex = st.Face.ZIndex + 1

		local statusStr = if isSkinEquipped
			then "ACTIF"
			elseif isOwned then "POSSÉDÉ"
			else string.format("%d FC", skin.PriceCoins)
		local statusCol = if isSkinEquipped
			then Colors.PlayGreenDark
			elseif isOwned then Colors.InkMuted
			elseif canAfford then Colors.AccentOrangeDark
			else Colors.DangerDark

		local sPrice = FlockoTheme.MakeLabel(st.Face, statusStr, Fonts.Bold, 9, statusCol)
		sPrice.Position = UDim2.fromOffset(25, 14)
		sPrice.Size = UDim2.new(1, -28, 0, 12)
		sPrice.ZIndex = st.Face.ZIndex + 1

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

renderArsenalItems = function(): ()
	for _, child in itemsScroll:GetChildren() do
		if child:IsA("TextButton") or child:IsA("Frame") then
			child:Destroy()
		end
	end

	for catId, item in categoryButtons do
		item.Style.SetActive(catId == selectedArsenalCategory)
	end

	if selectedArsenalCategory == "Grenades" then
		for orderIdx, gId in WeaponConfig.GrenadeCatalog do
			local gStats = WeaponConfig.Grenades[gId]
			local isEquipped = (selectedLoadout.GrenadeId == gId)
			local isPreviewed = (previewedGrenadeId == gId)
			local reqLevel = ProgressionConfig.GetUnlockLevel(gId)
			local isUnlocked = ProgressionConfig.IsItemUnlocked(currentProfile.Level, gId)

			local card = Instance.new("TextButton")
			card.LayoutOrder = orderIdx
			card.Text = ""
			card.Parent = itemsScroll
			local cardSt = FlockoTheme.StyleButton(card, "Neutral", 12, 4)
			cardSt.SetActive(isPreviewed)
			if isEquipped then
				cardSt.Stroke.Color = Colors.PlayGreen
				cardSt.Stroke.Thickness = 3
			end

			local vpBox = Instance.new("Frame")
			vpBox.Position = UDim2.fromOffset(10, 28)
			vpBox.Size = UDim2.new(1, -20, 0, 78)
			vpBox.BackgroundColor3 = if isPreviewed then Colors.ViewportActiveBg else Colors.ViewportBg
			vpBox.BorderSizePixel = 0
			vpBox.ZIndex = cardSt.Face.ZIndex + 1
			vpBox.Parent = cardSt.Face
			FlockoTheme.AddCorner(vpBox, 9)

			local vp = WeaponViewport.Create(vpBox, "GridGrenVP_" .. gId, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
			WeaponViewport.ShowGrenade(vp, gId)

			local nameLbl = FlockoTheme.MakeLabel(cardSt.Face, upperFR(gStats.DisplayName), Fonts.Display, 17, Colors.Ink)
			nameLbl.Position = UDim2.fromOffset(10, 5)
			nameLbl.Size = UDim2.new(1, -78, 0, 20)
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.ZIndex = cardSt.Face.ZIndex + 1

			local badgePill = Instance.new("Frame")
			badgePill.AnchorPoint = Vector2.new(1, 0)
			badgePill.Position = UDim2.new(1, -8, 0, 6)
			badgePill.Size = UDim2.fromOffset(62, 18)
			badgePill.ZIndex = cardSt.Face.ZIndex + 2
			badgePill.Parent = cardSt.Face
			local badgeCol = if not isUnlocked then Colors.Accent elseif isEquipped then Colors.PlayGreen else Colors.SurfaceSoft
			FlockoTheme.StylePill(badgePill, badgeCol, 6, 1.5, Colors.Ink)

			local badgeLbl = FlockoTheme.MakeLabel(
				badgePill,
				if not isUnlocked then "NIV. " .. tostring(reqLevel) elseif isEquipped then "ÉQUIPÉE" else "X" .. tostring(gStats.MaxCount),
				Fonts.Bold,
				10,
				if isEquipped then Colors.TextOnDark else Colors.Ink,
				Enum.TextXAlignment.Center
			)
			badgeLbl.Size = UDim2.fromScale(1, 1)
			badgeLbl.ZIndex = badgePill.ZIndex + 1

			local footerLbl = FlockoTheme.MakeLabel(
				cardSt.Face,
				if isUnlocked then string.format("DÉGÂTS %d  •  RAYON %d", gStats.Damage, gStats.Radius) else string.format("DÉBLOQUÉ NIV. %d", reqLevel),
				Fonts.Bold,
				11,
				if isUnlocked then Colors.InkMuted else Colors.DangerDark
			)
			footerLbl.Position = UDim2.fromOffset(10, 114)
			footerLbl.Size = UDim2.new(1, -20, 0, 18)
			footerLbl.ZIndex = cardSt.Face.ZIndex + 1

			card.MouseButton1Click:Connect(function()
				local alreadyPreviewed = (previewedGrenadeId == gId)
				previewedWeaponId = nil
				previewedGrenadeId = gId
				AudioManager.Play2D("Equip")
				if alreadyPreviewed and isUnlocked then
					selectedLoadout.GrenadeId = gId
					selectLoadoutRemote:FireServer(selectedLoadout)
					updateLoadoutSummaries()
				end
				renderPreviewAndSkins()
				renderArsenalItems()
			end)
		end
		return
	end

	local pool = if selectedArsenalCategory == "Pistol"
		then WeaponConfig.SecondaryCatalog
		elseif selectedArsenalCategory == "Melee" then WeaponConfig.MeleeCatalog
		else WeaponConfig.PrimaryCatalog

	local orderIdx = 0
	for _, wId in pool do
		local stats = WeaponConfig.Weapons[wId]
		if stats.Category == selectedArsenalCategory then
			orderIdx += 1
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
			card.LayoutOrder = orderIdx
			card.Text = ""
			card.Parent = itemsScroll
			local cardSt = FlockoTheme.StyleButton(card, "Neutral", 12, 4)
			cardSt.SetActive(isPreviewed)
			if isEquipped then
				cardSt.Stroke.Color = Colors.PlayGreen
				cardSt.Stroke.Thickness = 3
			end

			local vpBox = Instance.new("Frame")
			vpBox.Position = UDim2.fromOffset(10, 28)
			vpBox.Size = UDim2.new(1, -20, 0, 80)
			vpBox.BackgroundColor3 = if isPreviewed then Colors.ViewportActiveBg else Colors.ViewportBg
			vpBox.BorderSizePixel = 0
			vpBox.ZIndex = cardSt.Face.ZIndex + 1
			vpBox.Parent = cardSt.Face
			FlockoTheme.AddCorner(vpBox, 9)

			local vp = WeaponViewport.Create(vpBox, "GridWeapVP_" .. wId, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
			WeaponViewport.ShowWeapon(vp, wId, getEquippedSkinForWeapon(wId), getEquippedAttachmentsForWeapon(wId))

			-- Badge cadenas jaune si verrouillé (façon image 08)
			if not isUnlocked then
				local lockShade = Instance.new("Frame")
				lockShade.Size = UDim2.fromScale(1, 1)
				lockShade.BackgroundColor3 = Color3.fromRGB(30, 36, 52)
				lockShade.BackgroundTransparency = 0.45
				lockShade.BorderSizePixel = 0
				lockShade.ZIndex = vpBox.ZIndex + 2
				lockShade.Parent = vpBox
				FlockoTheme.AddCorner(lockShade, 9)

				local lockPill = Instance.new("Frame")
				lockPill.AnchorPoint = Vector2.new(0.5, 0.5)
				lockPill.Position = UDim2.fromScale(0.5, 0.5)
				lockPill.Size = UDim2.fromOffset(92, 26)
				lockPill.ZIndex = lockShade.ZIndex + 1
				lockPill.Parent = lockShade
				FlockoTheme.StylePill(lockPill, Colors.Accent, 8, 2, Colors.Ink)

				local lockTxt = FlockoTheme.MakeLabel(lockPill, "NIV. " .. tostring(reqLevel), Fonts.Display, 14, Colors.Ink, Enum.TextXAlignment.Center)
				lockTxt.Size = UDim2.fromScale(1, 1)
				lockTxt.ZIndex = lockPill.ZIndex + 1
			end

			local nameLbl = FlockoTheme.MakeLabel(cardSt.Face, upperFR(stats.DisplayName), Fonts.Display, 17, Colors.Ink)
			nameLbl.Position = UDim2.fromOffset(10, 5)
			nameLbl.Size = UDim2.new(1, -78, 0, 20)
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.ZIndex = cardSt.Face.ZIndex + 1

			local badgePill = Instance.new("Frame")
			badgePill.AnchorPoint = Vector2.new(1, 0)
			badgePill.Position = UDim2.new(1, -8, 0, 6)
			badgePill.Size = UDim2.fromOffset(62, 18)
			badgePill.ZIndex = cardSt.Face.ZIndex + 3
			badgePill.Parent = cardSt.Face
			local badgeCol = if not isUnlocked then Colors.Danger elseif isEquipped then Colors.PlayGreen else Colors.SurfaceSoft
			FlockoTheme.StylePill(badgePill, badgeCol, 6, 1.5, Colors.Ink)

			local badgeLbl = FlockoTheme.MakeLabel(
				badgePill,
				if not isUnlocked then "BLOQUÉ" elseif isEquipped then "ÉQUIPÉ ✓" else upperFR(mastery.Title),
				Fonts.Bold,
				10,
				if isEquipped or not isUnlocked then Colors.TextOnDark else Colors.Ink,
				Enum.TextXAlignment.Center
			)
			badgeLbl.Size = UDim2.fromScale(1, 1)
			badgeLbl.ZIndex = badgePill.ZIndex + 1

			local statSummary = if stats.Category == "Melee"
				then string.format("DÉGÂTS %d  •  VITESSE %.0f", stats.Damage, stats.SprintSpeed)
				else string.format("DÉGÂTS %d  •  CHARG. %d  •  %d ÉLIM.", stats.Damage * stats.Pellets, stats.MagazineSize, wKills)
			local footerLbl = FlockoTheme.MakeLabel(
				cardSt.Face,
				statSummary,
				Fonts.Bold,
				10,
				Colors.InkMuted
			)
			footerLbl.Position = UDim2.fromOffset(10, 114)
			footerLbl.Size = UDim2.new(1, -20, 0, 18)
			footerLbl.TextTruncate = Enum.TextTruncate.AtEnd
			footerLbl.ZIndex = cardSt.Face.ZIndex + 1

			card.MouseButton1Click:Connect(function()
				local alreadyPreviewed = (previewedWeaponId == wId and previewedGrenadeId == nil)
				previewedGrenadeId = nil
				previewedWeaponId = wId
				AudioManager.Play2D("Equip")
				if alreadyPreviewed and isUnlocked then
					if stats.SlotType == "Secondary" then
						selectedLoadout.SecondaryId = wId
					elseif stats.SlotType == "Melee" then
						selectedLoadout.MeleeId = wId
					else
						selectedLoadout.PrimaryId = wId
					end
					selectLoadoutRemote:FireServer(selectedLoadout)
					updateLoadoutSummaries()
				end
				renderPreviewAndSkins()
				renderArsenalItems()
			end)
		end
	end
end

for _, cat in arsenalCategories do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 44)
	btn.Font = Fonts.Display
	btn.TextSize = 16
	btn.TextColor3 = Colors.Ink
	btn.Text = cat.Label
	btn.Parent = categoryColumn
	local st = FlockoTheme.StyleButton(btn, "Neutral", 10, 3)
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
	arsenalBackdrop.Visible = open
	arsenalPanel.Visible = open

	if currentPhase == "ModeSelect" then
		lobbyLeftCol.Visible = not open
	end

	local snap = FPSState.Get()
	snap.IsArsenalOpen = open
	FPSState.Notify()
	if open then
		updateLoadoutSummaries()
		renderPreviewAndSkins()
		renderArsenalItems()
		FlockoTheme.PopScale(arsenalPanel, 1.04, 0.16)
	end
end

arsenalOpenBtn.MouseButton1Click:Connect(function()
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

skinsModeBtn.MouseButton1Click:Connect(function()
	if selectedCustomizeMode ~= "Skins" then
		selectedCustomizeMode = "Skins"
		AudioManager.Play2D("Equip")
		renderPreviewAndSkins()
	end
end)

attModeBtn.MouseButton1Click:Connect(function()
	if selectedCustomizeMode ~= "Attachments" then
		selectedCustomizeMode = "Attachments"
		AudioManager.Play2D("Equip")
		renderPreviewAndSkins()
	end
end)

LobbyScene.SetActive(
	true,
	selectedLoadout.PrimaryId,
	getEquippedSkinForWeapon(selectedLoadout.PrimaryId),
	getEquippedAttachmentsForWeapon(selectedLoadout.PrimaryId)
)

-- ============================================================
-- 2. COMPTE À REBOURS LUMINEUX (COUNTDOWN & INTERMISSION)
-- ============================================================
local countdownBanner = Instance.new("Frame")
countdownBanner.Name = "CountdownBanner"
countdownBanner.AnchorPoint = Vector2.new(0.5, 0.5)
countdownBanner.Position = UDim2.fromScale(0.5, 0.30)
countdownBanner.Size = UDim2.fromOffset(370, 122)
countdownBanner.Visible = false
countdownBanner.ZIndex = 12
countdownBanner.Parent = screenGui
local countdownCard = FlockoTheme.StyleCard(countdownBanner, Colors.SurfaceLight, Colors.AccentDark, 16, 3, 5)
countdownCard.Stroke.Color = Colors.Ink
FlockoTheme.AttachResponsiveScale(countdownBanner)

local countdownTagPill = Instance.new("Frame")
countdownTagPill.AnchorPoint = Vector2.new(0.5, 0)
countdownTagPill.Position = UDim2.new(0.5, 0, 0, 8)
countdownTagPill.Size = UDim2.fromOffset(220, 20)
countdownTagPill.Parent = countdownCard.Face
FlockoTheme.StylePill(countdownTagPill, Colors.Accent, nil, 1.8, Colors.Ink)

local countdownTag = FlockoTheme.MakeLabel(countdownTagPill, "FLOKO WAR", Fonts.Bold, 11, Colors.Ink, Enum.TextXAlignment.Center)
countdownTag.Size = UDim2.fromScale(1, 1)

local countdownModeLabel = FlockoTheme.MakeLabel(countdownCard.Face, "DÉPLOIEMENT", Fonts.Display, 20, Colors.Ink, Enum.TextXAlignment.Center)
countdownModeLabel.Position = UDim2.fromOffset(10, 30)
countdownModeLabel.Size = UDim2.new(1, -20, 0, 24)

local countdownNumberLabel = FlockoTheme.MakeOutlinedLabel(
	countdownCard.Face,
	"3",
	Fonts.Display,
	54,
	Colors.AccentOrange,
	Enum.TextXAlignment.Center,
	3
)
countdownNumberLabel.Position = UDim2.fromOffset(0, 52)
countdownNumberLabel.Size = UDim2.new(1, 0, 0, 58)

-- ============================================================
-- 3. SCOREBAR STYLE ROBLOX EN HAUT À DROITE (ZÉRO BOUTONS ROBLOX !)
-- ============================================================
local scoreBar = Instance.new("Frame")
scoreBar.Name = "FlokoScoreBar"
scoreBar.AnchorPoint = Vector2.new(1, 0)
scoreBar.Position = UDim2.new(1, -20, 0, 14)
scoreBar.Size = UDim2.fromOffset(326, 76)
scoreBar.BackgroundTransparency = 1
scoreBar.BorderSizePixel = 0
scoreBar.Visible = false
scoreBar.ZIndex = 7
scoreBar.Parent = screenGui
FlockoTheme.AttachResponsiveScale(scoreBar)

-- Bloc Gauche (Équipe Alliée / VOUS / VAGUE)
local leftScoreBox = Instance.new("Frame")
leftScoreBox.Position = UDim2.fromOffset(0, 0)
leftScoreBox.Size = UDim2.fromOffset(106, 56)
leftScoreBox.Parent = scoreBar
local leftScoreCard = FlockoTheme.StyleCard(leftScoreBox, Colors.TeamTaskForce, Colors.TeamTaskForceDark, 11, 2.5, 4)

local allyRowLabel = FlockoTheme.MakeLabel(leftScoreCard.Face, "TF141", Fonts.Bold, 10, Color3.fromRGB(235, 246, 255), Enum.TextXAlignment.Center)
allyRowLabel.Position = UDim2.fromOffset(4, 3)
allyRowLabel.Size = UDim2.new(1, -8, 0, 13)

local allyScoreLabel = FlockoTheme.MakeOutlinedLabel(leftScoreCard.Face, "0", Fonts.Display, 27, Colors.TextOnDark, Enum.TextXAlignment.Center, 2.2)
allyScoreLabel.Position = UDim2.fromOffset(4, 15)
allyScoreLabel.Size = UDim2.new(1, -8, 0, 27)

local allyBarBg = Instance.new("Frame")
allyBarBg.Position = UDim2.fromOffset(10, 44)
allyBarBg.Size = UDim2.new(1, -20, 0, 5)
allyBarBg.BackgroundColor3 = Color3.fromRGB(20, 34, 62)
allyBarBg.BackgroundTransparency = 0.45
allyBarBg.BorderSizePixel = 0
allyBarBg.ClipsDescendants = true
allyBarBg.Parent = leftScoreCard.Face
FlockoTheme.AddPillCorner(allyBarBg)

local allyBarFill = Instance.new("Frame")
allyBarFill.Size = UDim2.fromScale(0, 1)
allyBarFill.BackgroundColor3 = Colors.TextOnDark
allyBarFill.BorderSizePixel = 0
allyBarFill.Parent = allyBarBg
FlockoTheme.AddPillCorner(allyBarFill)

-- Bloc Central (Timer + Mode)
local centerTimerBox = Instance.new("Frame")
centerTimerBox.Position = UDim2.fromOffset(110, 0)
centerTimerBox.Size = UDim2.fromOffset(106, 56)
centerTimerBox.Parent = scoreBar
local centerTimerCard = FlockoTheme.StyleCard(centerTimerBox, Colors.SurfaceLight, Colors.SurfaceDepth, 11, 2.5, 4)

local topRowMode = FlockoTheme.MakeLabel(centerTimerCard.Face, "MME", Fonts.Bold, 10, Colors.AccentOrangeDark, Enum.TextXAlignment.Center)
topRowMode.Position = UDim2.fromOffset(4, 4)
topRowMode.Size = UDim2.new(1, -8, 0, 13)

local timerLabel = FlockoTheme.MakeLabel(centerTimerCard.Face, "05:00", Fonts.Display, 26, Colors.Ink, Enum.TextXAlignment.Center)
timerLabel.Position = UDim2.fromOffset(4, 17)
timerLabel.Size = UDim2.new(1, -8, 0, 30)

-- Bloc Droit (Équipe Ennemie / 1ER / CASH $)
local rightScoreBox = Instance.new("Frame")
rightScoreBox.Position = UDim2.fromOffset(220, 0)
rightScoreBox.Size = UDim2.fromOffset(106, 56)
rightScoreBox.Parent = scoreBar
local rightScoreCard = FlockoTheme.StyleCard(rightScoreBox, Colors.TeamOpFor, Colors.TeamOpForDark, 11, 2.5, 4)

local enemyRowLabel = FlockoTheme.MakeLabel(rightScoreCard.Face, "OPFOR", Fonts.Bold, 10, Color3.fromRGB(255, 236, 236), Enum.TextXAlignment.Center)
enemyRowLabel.Position = UDim2.fromOffset(4, 3)
enemyRowLabel.Size = UDim2.new(1, -8, 0, 13)

local enemyScoreLabel = FlockoTheme.MakeOutlinedLabel(rightScoreCard.Face, "0", Fonts.Display, 27, Colors.TextOnDark, Enum.TextXAlignment.Center, 2.2)
enemyScoreLabel.Position = UDim2.fromOffset(4, 15)
enemyScoreLabel.Size = UDim2.new(1, -8, 0, 27)

local enemyBarBg = Instance.new("Frame")
enemyBarBg.Position = UDim2.fromOffset(10, 44)
enemyBarBg.Size = UDim2.new(1, -20, 0, 5)
enemyBarBg.BackgroundColor3 = Color3.fromRGB(58, 16, 20)
enemyBarBg.BackgroundTransparency = 0.45
enemyBarBg.BorderSizePixel = 0
enemyBarBg.ClipsDescendants = true
enemyBarBg.Parent = rightScoreCard.Face
FlockoTheme.AddPillCorner(enemyBarBg)

local enemyBarFill = Instance.new("Frame")
enemyBarFill.Size = UDim2.fromScale(0, 1)
enemyBarFill.BackgroundColor3 = Colors.TextOnDark
enemyBarFill.BorderSizePixel = 0
enemyBarFill.Parent = enemyBarBg
FlockoTheme.AddPillCorner(enemyBarFill)

-- Petit rappel discret [T] ÉQUIPE sous la barre de score (MME uniquement)
local teamSwitchHint = FlockoTheme.MakeOutlinedLabel(
	scoreBar,
	"[T] CHANGER D'ÉQUIPE",
	Fonts.Bold,
	11,
	Colors.TextOnDark,
	Enum.TextXAlignment.Right,
	2
)
teamSwitchHint.Position = UDim2.fromOffset(0, 60)
teamSwitchHint.Size = UDim2.new(1, -2, 0, 16)
teamSwitchHint.Visible = false

-- ============================================================
-- 4. KILLFEED GLOBAL LUMINEUX (HAUT DROITE, SOUS LE SCORE)
-- ============================================================
local killFeedList = Instance.new("Frame")
killFeedList.Name = "GlobalKillFeed"
killFeedList.AnchorPoint = Vector2.new(1, 0)
killFeedList.Position = UDim2.new(1, -20, 0, 98)
killFeedList.Size = UDim2.fromOffset(400, 170)
killFeedList.BackgroundTransparency = 1
killFeedList.ZIndex = 6
killFeedList.Parent = screenGui
FlockoTheme.AttachResponsiveScale(killFeedList)

local killFeedLayout = Instance.new("UIListLayout")
killFeedLayout.SortOrder = Enum.SortOrder.LayoutOrder
killFeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
killFeedLayout.Padding = UDim.new(0, 5)
killFeedLayout.Parent = killFeedList

local feedOrder = 0

local function getFeedNameColor(teamId: TeamId, name: string): Color3
	if name == localPlayer.DisplayName then
		return Colors.AccentOrangeDark
	end
	if latestMatchState ~= nil and latestMatchState.Mode == "FFA" then
		return Colors.Ink
	end
	if teamId == "TaskForce" then
		return Colors.TeamTaskForceDark
	elseif teamId == "OpFor" then
		return Colors.TeamOpForDark
	end
	return Colors.Ink
end

local function pushKillFeedItem(payload: KillFeedPayload): ()
	feedOrder += 1

	local isLocalKiller = (payload.KillerName == localPlayer.DisplayName)
	local row = Instance.new("Frame")
	row.LayoutOrder = -feedOrder
	row.AutomaticSize = Enum.AutomaticSize.X
	row.Size = UDim2.fromOffset(0, 28)
	row.Parent = killFeedList
	FlockoTheme.StylePill(
		row,
		if isLocalKiller then Colors.ViewportActiveBg else Colors.SurfaceLight,
		9,
		2,
		if isLocalKiller then Colors.AccentDark else Colors.Ink,
		0.06
	)

	local inner = Instance.new("Frame")
	inner.AutomaticSize = Enum.AutomaticSize.X
	inner.Size = UDim2.fromOffset(0, 28)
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

	local weaponLbl = FlockoTheme.MakeLabel(inner, "[" .. weaponTag .. "]", Fonts.Bold, 11, Colors.InkMuted)
	weaponLbl.AutomaticSize = Enum.AutomaticSize.X
	weaponLbl.Size = UDim2.fromOffset(0, 22)

	local hsLbl: TextLabel? = nil
	if payload.IsHeadshot then
		local lbl = FlockoTheme.MakeLabel(inner, "TÊTE", Fonts.Display, 12, Colors.AccentOrangeDark)
		lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.Size = UDim2.fromOffset(0, 22)
		hsLbl = lbl
	end

	local victimLbl = FlockoTheme.MakeLabel(inner, payload.VictimName, Fonts.Bold, 12, getFeedNameColor(payload.VictimTeam, payload.VictimName))
	victimLbl.AutomaticSize = Enum.AutomaticSize.X
	victimLbl.Size = UDim2.fromOffset(0, 22)

	FlockoTheme.PopScale(row, 1.08, 0.14)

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
		local info = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local tween = TweenService:Create(row, info, { BackgroundTransparency = 1 })
		local st = row:FindFirstChildOfClass("UIStroke")
		if st ~= nil then
			TweenService:Create(st, info, { Transparency = 1 }):Play()
		end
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
-- 5. OVERLAY RÉAPPARITION (PILULE ROUGE ROBLOX)
-- ============================================================
local respawnBanner = Instance.new("Frame")
respawnBanner.Name = "RespawnOverlay"
respawnBanner.AnchorPoint = Vector2.new(0.5, 0.5)
respawnBanner.Position = UDim2.fromScale(0.5, 0.48)
respawnBanner.Size = UDim2.fromOffset(264, 52)
respawnBanner.Visible = false
respawnBanner.ZIndex = 12
respawnBanner.Parent = screenGui
local respawnCard = FlockoTheme.StyleCard(respawnBanner, Colors.Danger, Colors.DangerDark, 14, 3, 4)
FlockoTheme.AttachResponsiveScale(respawnBanner)

local respawnLabel = FlockoTheme.MakeOutlinedLabel(respawnCard.Face, "ÉLIMINÉ", Fonts.Display, 28, Colors.TextOnDark, Enum.TextXAlignment.Center, 2.4)
respawnLabel.Size = UDim2.fromScale(1, 1)

-- ============================================================
-- 6. TABLEAU DES SCORES LUMINEUX (TOUCHE TAB)
-- ============================================================
local scoreboardRoot = Instance.new("Frame")
scoreboardRoot.Name = "FlokoScoreboard"
scoreboardRoot.AnchorPoint = Vector2.new(0.5, 0.5)
scoreboardRoot.Position = UDim2.fromScale(0.5, 0.52)
scoreboardRoot.Size = UDim2.fromOffset(880, 490)
scoreboardRoot.Visible = false
scoreboardRoot.ZIndex = 16
scoreboardRoot.Parent = screenGui
local sbCard = FlockoTheme.StyleCard(scoreboardRoot, Colors.SurfaceLight, Colors.SurfaceDepth, 16, 3, 6)
FlockoTheme.AttachResponsiveScale(scoreboardRoot)

local sbHeader = Instance.new("Frame")
sbHeader.Size = UDim2.new(1, 0, 0, 80)
sbHeader.BackgroundColor3 = Colors.SurfaceCream
sbHeader.BorderSizePixel = 0
sbHeader.Parent = sbCard.Face
FlockoTheme.AddHairline(sbHeader, UDim2.new(0, 0, 1, -2), UDim2.new(1, 0, 0, 2), Colors.Border, 0)

local sbBrandLabel = FlockoTheme.MakeLabel(sbHeader, "FLOKO WAR", Fonts.Bold, 12, Colors.AccentOrangeDark, Enum.TextXAlignment.Center)
sbBrandLabel.Position = UDim2.fromOffset(0, 8)
sbBrandLabel.Size = UDim2.new(1, 0, 0, 16)

local sbCenterMeta = FlockoTheme.MakeLabel(sbHeader, "05:00  •  40 ÉLIM.", Fonts.Display, 22, Colors.Ink, Enum.TextXAlignment.Center)
sbCenterMeta.Position = UDim2.fromOffset(0, 24)
sbCenterMeta.Size = UDim2.new(1, 0, 0, 26)

local sbLeftTeamLabel = FlockoTheme.MakeLabel(sbHeader, "TASK FORCE 141", Fonts.Bold, 12, Colors.TeamTaskForceDark)
sbLeftTeamLabel.Position = UDim2.fromOffset(22, 10)
sbLeftTeamLabel.Size = UDim2.fromOffset(180, 16)

local sbLeftScoreLabel = FlockoTheme.MakeOutlinedLabel(sbHeader, "0", Fonts.Display, 40, Colors.TeamTaskForce, Enum.TextXAlignment.Left, 2.4)
sbLeftScoreLabel.Position = UDim2.fromOffset(22, 26)
sbLeftScoreLabel.Size = UDim2.fromOffset(120, 44)

local sbRightTeamLabel = FlockoTheme.MakeLabel(sbHeader, "OPFOR", Fonts.Bold, 12, Colors.TeamOpForDark, Enum.TextXAlignment.Right)
sbRightTeamLabel.Position = UDim2.new(1, -202, 0, 10)
sbRightTeamLabel.Size = UDim2.fromOffset(180, 16)

local sbRightScoreLabel = FlockoTheme.MakeOutlinedLabel(sbHeader, "0", Fonts.Display, 40, Colors.TeamOpFor, Enum.TextXAlignment.Right, 2.4)
sbRightScoreLabel.Position = UDim2.new(1, -142, 0, 26)
sbRightScoreLabel.Size = UDim2.fromOffset(120, 44)

local domBarBg = Instance.new("Frame")
domBarBg.AnchorPoint = Vector2.new(0.5, 0)
domBarBg.Position = UDim2.new(0.5, 0, 0, 58)
domBarBg.Size = UDim2.fromOffset(310, 10)
domBarBg.BackgroundColor3 = Colors.TeamOpFor
domBarBg.BorderSizePixel = 0
domBarBg.ClipsDescendants = true
domBarBg.Parent = sbHeader
FlockoTheme.AddPillCorner(domBarBg)
FlockoTheme.AddStroke(domBarBg, 2, Colors.Ink, 0)

local domBarLeft = Instance.new("Frame")
domBarLeft.Size = UDim2.fromScale(0.5, 1)
domBarLeft.BackgroundColor3 = Colors.TeamTaskForce
domBarLeft.BorderSizePixel = 0
domBarLeft.Parent = domBarBg

local tdmBody = Instance.new("Frame")
tdmBody.Position = UDim2.fromOffset(16, 90)
tdmBody.Size = UDim2.new(1, -32, 1, -134)
tdmBody.BackgroundTransparency = 1
tdmBody.Parent = sbCard.Face

local function createTeamColumn(name: string, posXScale: number, posXOffset: number, headerBg: Color3, title: string): ScrollingFrame
	local col = Instance.new("Frame")
	col.Name = name
	col.Position = UDim2.new(posXScale, posXOffset, 0, 0)
	col.Size = UDim2.new(0.5, -8, 1, 0)
	col.BackgroundColor3 = Colors.SurfaceCream
	col.BorderSizePixel = 0
	col.ClipsDescendants = true
	col.Parent = tdmBody
	FlockoTheme.AddCorner(col, 11)
	FlockoTheme.AddStroke(col, 2, Colors.Ink, 0)

	local colHead = Instance.new("Frame")
	colHead.Size = UDim2.new(1, 0, 0, 32)
	colHead.BackgroundColor3 = headerBg
	colHead.BorderSizePixel = 0
	colHead.Parent = col

	local tLbl = FlockoTheme.MakeLabel(colHead, title, Fonts.Display, 14, Colors.TextOnDark)
	tLbl.Position = UDim2.fromOffset(12, 0)
	tLbl.Size = UDim2.fromOffset(168, 32)

	local headCols = {
		{ Text = "K", X = 192, W = 34 },
		{ Text = "D", X = 230, W = 34 },
		{ Text = "K/D", X = 268, W = 48 },
		{ Text = "SÉR", X = 320, W = 36 },
		{ Text = "PTS", X = 360, W = 50 },
	}
	for _, hc in headCols do
		local cLbl = FlockoTheme.MakeLabel(colHead, hc.Text, Fonts.Bold, 11, Color3.fromRGB(240, 246, 255), Enum.TextXAlignment.Center)
		cLbl.Position = UDim2.fromOffset(hc.X, 0)
		cLbl.Size = UDim2.fromOffset(hc.W, 32)
	end

	local scroll = Instance.new("ScrollingFrame")
	scroll.Position = UDim2.fromOffset(0, 34)
	scroll.Size = UDim2.new(1, 0, 1, -34)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Colors.InkSoft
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
ffaBody.Position = UDim2.fromOffset(16, 90)
ffaBody.Size = UDim2.new(1, -32, 1, -134)
ffaBody.BackgroundColor3 = Colors.SurfaceCream
ffaBody.BorderSizePixel = 0
ffaBody.ClipsDescendants = true
ffaBody.Visible = false
ffaBody.Parent = sbCard.Face
FlockoTheme.AddCorner(ffaBody, 11)
FlockoTheme.AddStroke(ffaBody, 2, Colors.Ink, 0)

local ffaHeader = Instance.new("Frame")
ffaHeader.Size = UDim2.new(1, 0, 0, 32)
ffaHeader.BackgroundColor3 = Colors.AccentOrange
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
	local lbl = FlockoTheme.MakeLabel(ffaHeader, fc.Text, Fonts.Bold, 11, Colors.TextOnDark, fc.Align)
	lbl.Position = UDim2.fromOffset(fc.X, 0)
	lbl.Size = UDim2.fromOffset(fc.W, 32)
end

local ffaScroll = Instance.new("ScrollingFrame")
ffaScroll.Position = UDim2.fromOffset(0, 34)
ffaScroll.Size = UDim2.new(1, 0, 1, -34)
ffaScroll.BackgroundTransparency = 1
ffaScroll.BorderSizePixel = 0
ffaScroll.ScrollBarThickness = 4
ffaScroll.ScrollBarImageColor3 = Colors.InkSoft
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
sbFooter.Size = UDim2.new(1, 0, 0, 36)
sbFooter.BackgroundColor3 = Colors.SurfaceCream
sbFooter.BorderSizePixel = 0
sbFooter.Parent = sbCard.Face
FlockoTheme.AddHairline(sbFooter, UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 2), Colors.Border, 0)

local sbPersonalStats = FlockoTheme.MakeLabel(sbFooter, "", Fonts.Bold, 12, Colors.Ink)
sbPersonalStats.Position = UDim2.fromOffset(18, 0)
sbPersonalStats.Size = UDim2.new(1, -180, 1, 0)

local sbPingPill = Instance.new("Frame")
sbPingPill.AnchorPoint = Vector2.new(1, 0.5)
sbPingPill.Position = UDim2.new(1, -14, 0.5, 0)
sbPingPill.Size = UDim2.fromOffset(88, 24)
sbPingPill.Parent = sbFooter
FlockoTheme.StylePill(sbPingPill, Colors.PlayGreen, nil, 1.6, Colors.Ink)

local sbPingLabel = FlockoTheme.MakeLabel(sbPingPill, "-- MS", Fonts.Bold, 11, Colors.TextOnDark, Enum.TextXAlignment.Center)
sbPingLabel.Size = UDim2.fromScale(1, 1)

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
	row.Size = UDim2.new(1, 0, 0, 30)
	row.BackgroundColor3 = if isLocal then Colors.ViewportActiveBg elseif order % 2 == 0 then Colors.SurfaceLight else Colors.SurfaceCream
	row.BackgroundTransparency = if entry.IsAlive then 0 else 0.4
	row.BorderSizePixel = 0
	row.Parent = parent

	if isLocal then
		local marker = Instance.new("Frame")
		marker.Size = UDim2.new(0, 4, 1, 0)
		marker.BackgroundColor3 = Colors.AccentOrange
		marker.BorderSizePixel = 0
		marker.Parent = row
	end

	local statusDot = Instance.new("Frame")
	statusDot.AnchorPoint = Vector2.new(0, 0.5)
	statusDot.Position = UDim2.new(0, 10, 0.5, 0)
	statusDot.Size = UDim2.fromOffset(7, 7)
	statusDot.BackgroundColor3 = if entry.IsAlive then Colors.PlayGreen else Colors.InkSoft
	statusDot.BorderSizePixel = 0
	statusDot.Parent = row
	FlockoTheme.AddPillCorner(statusDot)

	local textColor = if isLocal then Colors.AccentOrangeDark elseif entry.IsAlive then Colors.Ink else Colors.InkSoft
	local suffix = if entry.IsBot then " [BOT]" else ""
	local nameLbl = FlockoTheme.MakeLabel(row, string.format("[%d] %s%s", entry.Level or 1, entry.Name, suffix), Fonts.Bold, 12, textColor)
	nameLbl.Position = UDim2.fromOffset(22, 0)
	nameLbl.Size = UDim2.fromOffset(166, 30)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local kd = if entry.Deaths > 0 then (entry.Kills / entry.Deaths) else entry.Kills
	local streakColor = if entry.Streak >= 3 then Colors.AccentOrangeDark else textColor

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
		lbl.Size = UDim2.fromOffset(v.W, 30)
	end
end

local function createFfaRow(parent: ScrollingFrame, entry: ScoreboardEntry, rank: number): ()
	local isLocal = (entry.Id == "player_" .. tostring(localPlayer.UserId))
	local row = Instance.new("Frame")
	row.LayoutOrder = rank
	row.Size = UDim2.new(1, 0, 0, 30)
	row.BackgroundColor3 = if isLocal then Colors.ViewportActiveBg elseif rank % 2 == 0 then Colors.SurfaceLight else Colors.SurfaceCream
	row.BackgroundTransparency = if entry.IsAlive then 0 else 0.4
	row.BorderSizePixel = 0
	row.Parent = parent

	if isLocal then
		local marker = Instance.new("Frame")
		marker.Size = UDim2.new(0, 4, 1, 0)
		marker.BackgroundColor3 = Colors.AccentOrange
		marker.BorderSizePixel = 0
		marker.Parent = row
	end

	local textColor = if isLocal then Colors.AccentOrangeDark elseif entry.IsAlive then Colors.Ink else Colors.InkSoft
	local rankLbl = FlockoTheme.MakeLabel(row, "#" .. tostring(rank), Fonts.Display, 16, if rank == 1 then Colors.AccentOrangeDark else Colors.InkMuted)
	rankLbl.Position = UDim2.fromOffset(14, 0)
	rankLbl.Size = UDim2.fromOffset(44, 30)

	local suffix = if entry.IsBot then " [BOT]" else ""
	local nameLbl = FlockoTheme.MakeLabel(row, string.format("[%d] %s%s", entry.Level or 1, entry.Name, suffix), Fonts.Bold, 13, textColor)
	nameLbl.Position = UDim2.fromOffset(70, 0)
	nameLbl.Size = UDim2.fromOffset(360, 30)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local kd = if entry.Deaths > 0 then (entry.Kills / entry.Deaths) else entry.Kills
	local streakColor = if entry.Streak >= 3 then Colors.AccentOrangeDark else textColor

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
		lbl.Size = UDim2.fromOffset(v.W, 30)
	end
end

local function updatePingReadout(): ()
	local pingMs = math.max(0, math.round(localPlayer:GetNetworkPing() * 1000))
	sbPingLabel.Text = string.format("%d MS", pingMs)
	sbPingPill.BackgroundColor3 = if pingMs >= 140 then Colors.Danger elseif pingMs >= 80 then Colors.AccentOrange else Colors.PlayGreen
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
-- 7. BANNIÈRE FIN DE PARTIE (SOUS TOPBAR ROBLOX)
-- ============================================================
local matchEndBanner = Instance.new("Frame")
matchEndBanner.Name = "MatchEndBanner"
matchEndBanner.AnchorPoint = Vector2.new(0.5, 0)
matchEndBanner.Position = UDim2.new(0.5, 0, 0, safeTopY)
matchEndBanner.Size = UDim2.fromOffset(620, 84)
matchEndBanner.Visible = false
matchEndBanner.ZIndex = 16
matchEndBanner.Parent = screenGui
local matchEndCard = FlockoTheme.StyleCard(matchEndBanner, Colors.SurfaceLight, Colors.AccentDark, 16, 3, 5)
FlockoTheme.AttachResponsiveScale(matchEndBanner)

local matchEndTitle = FlockoTheme.MakeOutlinedLabel(matchEndCard.Face, "VICTOIRE", Fonts.Display, 40, Colors.PlayGreen, Enum.TextXAlignment.Center, 2.8)
matchEndTitle.Position = UDim2.fromOffset(0, 4)
matchEndTitle.Size = UDim2.new(1, 0, 0, 44)

local matchEndMvp = FlockoTheme.MakeLabel(matchEndCard.Face, "", Fonts.Bold, 13, Colors.InkMuted, Enum.TextXAlignment.Center)
matchEndMvp.Position = UDim2.fromOffset(12, 52)
matchEndMvp.Size = UDim2.new(1, -24, 0, 20)

-- ============================================================
-- 7B. SÉLECTION D'ÉQUIPE EN LOSANGES (FAÇON ARSENAL IMAGE 11, TOUCHE T)
-- ============================================================
local teamSwitchOverlay = Instance.new("Frame")
teamSwitchOverlay.Name = "TeamSwitchOverlay"
teamSwitchOverlay.Size = UDim2.fromScale(1, 1)
teamSwitchOverlay.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
teamSwitchOverlay.BackgroundTransparency = 0.52
teamSwitchOverlay.BorderSizePixel = 0
teamSwitchOverlay.Visible = false
teamSwitchOverlay.ZIndex = 22
teamSwitchOverlay.Parent = screenGui

local teamSwitchCenter = Instance.new("Frame")
teamSwitchCenter.AnchorPoint = Vector2.new(0.5, 0.5)
teamSwitchCenter.Position = UDim2.fromScale(0.5, 0.5)
teamSwitchCenter.Size = UDim2.fromOffset(580, 380)
teamSwitchCenter.BackgroundTransparency = 1
teamSwitchCenter.Parent = teamSwitchOverlay
FlockoTheme.AttachResponsiveScale(teamSwitchCenter)

local tsHeaderTitle = FlockoTheme.MakeOutlinedLabel(
	teamSwitchCenter,
	"SÉLECTION DE L'ÉQUIPE",
	Fonts.Display,
	36,
	Colors.TextOnDark,
	Enum.TextXAlignment.Center,
	3
)
tsHeaderTitle.Position = UDim2.fromOffset(0, 0)
tsHeaderTitle.Size = UDim2.new(1, 0, 0, 44)

type TeamDiamondUI = {
	Btn: TextButton,
	OuterDiamond: Frame,
	InnerDiamond: Frame,
	CountNumLbl: TextLabel,
	SubCountLbl: TextLabel,
	StatusLbl: TextLabel,
}
local teamSwitchCards: { [string]: TeamDiamondUI } = {}

local function buildTeamDiamond(
	teamId: TeamId,
	centerX: number,
	fillColor: Color3,
	darkColor: Color3,
	displayName: string
): TeamDiamondUI
	local holder = Instance.new("TextButton")
	holder.Name = "Diamond_" .. teamId
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromOffset(centerX, 178)
	holder.Size = UDim2.fromOffset(216, 216)
	holder.BackgroundTransparency = 1
	holder.AutoButtonColor = false
	holder.Text = ""
	holder.Parent = teamSwitchCenter

	local outer = Instance.new("Frame")
	outer.AnchorPoint = Vector2.new(0.5, 0.5)
	outer.Position = UDim2.fromScale(0.5, 0.5)
	outer.Size = UDim2.fromOffset(162, 162)
	outer.Rotation = 45
	outer.BackgroundColor3 = fillColor
	outer.BorderSizePixel = 0
	outer.Parent = holder
	FlockoTheme.AddCorner(outer, 20)
	FlockoTheme.AddStroke(outer, 4, Colors.Ink, 0)

	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.fromOffset(132, 132)
	inner.BackgroundColor3 = darkColor
	inner.BorderSizePixel = 0
	inner.Parent = outer
	FlockoTheme.AddCorner(inner, 14)

	-- Contenu droit par-dessus le losange tourné
	local content = Instance.new("Frame")
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.ZIndex = outer.ZIndex + 3
	content.Parent = holder

	local nameLbl = FlockoTheme.MakeOutlinedLabel(content, displayName, Fonts.Display, 19, Colors.TextOnDark, Enum.TextXAlignment.Center, 2.2)
	nameLbl.Position = UDim2.fromOffset(18, 48)
	nameLbl.Size = UDim2.new(1, -36, 0, 22)

	local countNumLbl = FlockoTheme.MakeOutlinedLabel(content, "0", Fonts.Display, 56, Colors.TextOnDark, Enum.TextXAlignment.Center, 3)
	countNumLbl.Position = UDim2.fromOffset(0, 72)
	countNumLbl.Size = UDim2.new(1, 0, 0, 56)

	local subCountLbl = FlockoTheme.MakeLabel(content, "0 BOTS", Fonts.Bold, 11, Color3.fromRGB(236, 244, 255), Enum.TextXAlignment.Center)
	subCountLbl.Position = UDim2.fromOffset(20, 128)
	subCountLbl.Size = UDim2.new(1, -40, 0, 16)

	local statusLbl = FlockoTheme.MakeOutlinedLabel(content, "REJOINDRE", Fonts.Bold, 12, Colors.AccentBright, Enum.TextXAlignment.Center, 2)
	statusLbl.Position = UDim2.fromOffset(20, 148)
	statusLbl.Size = UDim2.new(1, -40, 0, 18)

	local hoverInfo = TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	holder.MouseEnter:Connect(function()
		TweenService:Create(outer, hoverInfo, { Size = UDim2.fromOffset(174, 174) }):Play()
	end)
	holder.MouseLeave:Connect(function()
		TweenService:Create(outer, hoverInfo, { Size = UDim2.fromOffset(162, 162) }):Play()
	end)

	holder.MouseButton1Click:Connect(function()
		if getLocalTeam() == teamId then
			return
		end
		AudioManager.Play2D("Equip")
		selectTeamRemote:FireServer(teamId)
	end)

	return {
		Btn = holder,
		OuterDiamond = outer,
		InnerDiamond = inner,
		CountNumLbl = countNumLbl,
		SubCountLbl = subCountLbl,
		StatusLbl = statusLbl,
	}
end

teamSwitchCards["TaskForce"] = buildTeamDiamond("TaskForce", 155, Colors.TeamTaskForce, Colors.TeamTaskForceDark, "TF141")
teamSwitchCards["OpFor"] = buildTeamDiamond("OpFor", 425, Colors.TeamOpFor, Colors.TeamOpForDark, "OPFOR")

local tsFeedbackLbl = FlockoTheme.MakeOutlinedLabel(
	teamSwitchCenter,
	"Respawn immédiat — aucune mort comptabilisée",
	Fonts.Bold,
	13,
	Colors.TextOnDarkMuted,
	Enum.TextXAlignment.Center,
	2
)
tsFeedbackLbl.Position = UDim2.fromOffset(20, 302)
tsFeedbackLbl.Size = UDim2.new(1, -40, 0, 22)

local tsCloseBtn = Instance.new("TextButton")
tsCloseBtn.Name = "CloseTeamSwitch"
tsCloseBtn.AnchorPoint = Vector2.new(0.5, 0)
tsCloseBtn.Position = UDim2.new(0.5, 0, 0, 334)
tsCloseBtn.Size = UDim2.fromOffset(164, 40)
tsCloseBtn.Font = Fonts.Display
tsCloseBtn.TextSize = 17
tsCloseBtn.TextColor3 = Colors.Ink
tsCloseBtn.Text = "[T] FERMER"
tsCloseBtn.Parent = teamSwitchCenter
FlockoTheme.StyleButton(tsCloseBtn, "Neutral", 11, 4)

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

			card.CountNumLbl.Text = tostring(hCount)
			card.SubCountLbl.Text = string.format("MAX %d  •  %d BOTS", maxHumansPerTeam, bCount)

			local st = card.OuterDiamond:FindFirstChildOfClass("UIStroke")
			if st ~= nil then
				st.Color = if isMine then Colors.Accent else Colors.Ink
				st.Thickness = if isMine then 5 else 4
			end

			if isMine then
				card.StatusLbl.Text = "CAMP ACTUEL"
				card.StatusLbl.TextColor3 = Colors.AccentBright
			elseif isFull then
				card.StatusLbl.Text = "COMPLET"
				card.StatusLbl.TextColor3 = Colors.DangerBright
			else
				card.StatusLbl.Text = "REJOINDRE"
				card.StatusLbl.TextColor3 = Colors.TextOnDark
			end
		end
	end
end

setTeamSelectOpen = function(open: boolean): ()
	if open and isArsenalOpen then
		setArsenalOpen(false)
	end
	isTeamSelectOpen = open
	teamSwitchOverlay.Visible = open
	if open then
		tsFeedbackLbl.Text = "Respawn immédiat — aucune mort comptabilisée"
		tsFeedbackLbl.TextColor3 = Colors.TextOnDarkMuted
		refreshTeamSwitchPanel()
		FlockoTheme.PopScale(teamSwitchCenter, 1.06, 0.16)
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
	lvlBadgeText.Text = "NIV. " .. tostring(currentProfile.Level)
	rankTitleLbl.Text = upperFR(currentProfile.RankTitle)
	coinValueLbl.Text = tostring(currentProfile.FlokoCoins)
	xpHeaderLbl.Text = string.format("%s  •  Niveau %d (%s)", localPlayer.DisplayName, currentProfile.Level, currentProfile.RankTitle)
	xpRightLbl.Text = string.format("%d / %d XP", math.floor(currentProfile.CurrentLevelXp), math.max(1, currentProfile.NextLevelXp))

	local progress = math.clamp(currentProfile.ProgressRatio, 0, 1)
	for i = 1, XP_SEG_COUNT do
		local segStart = (i - 1) / XP_SEG_COUNT
		local segRatio = math.clamp((progress - segStart) * XP_SEG_COUNT, 0, 1)
		xpSegFills[i].Size = UDim2.fromScale(segRatio, 1)
	end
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
		getEquippedSkinForWeapon(selectedLoadout.PrimaryId),
		getEquippedAttachmentsForWeapon(selectedLoadout.PrimaryId)
	)

	if inLobby then
		lobbyLeftCol.Visible = not isArsenalOpen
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
		scoreboardRoot.Position = UDim2.new(0.5, 0, 0.56, 16)
		shouldShowScoreboard = true
	else
		scoreboardRoot.Position = UDim2.fromScale(0.5, 0.52)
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
			FlockoTheme.PopScale(countdownNumberLabel, 1.24, 0.18)
			AudioManager.Play2D("CountdownTick")
		end
	elseif showIntermission then
		countdownTag.Text = string.format("VAGUE %d TERMINÉE  •  +%d$", state.ZombieWave, GameConfig.Zombies.WaveClearBonus)
		countdownModeLabel.Text = "PROCHAINE VAGUE"
		countdownNumberLabel.Text = tostring(state.WaveIntermission)
	elseif phase == "InProgress" and lastCountdownSeen ~= -1 then
		lastCountdownSeen = -1
		AudioManager.Play2D("MatchStart")
	end

	local modeDef = GameConfig.Modes[state.Mode]
	topRowMode.Text = upperFR(modeDef.ShortName)

	if state.Mode == "ZOMBIES" then
		local waveNum = math.max(1, state.ZombieWave)
		local waveTotal = GameConfig.Zombies.BaseCount + (waveNum - 1) * GameConfig.Zombies.CountPerWave
		timerLabel.Text = tostring(state.ZombiesRemaining) .. " FLK"
		timerLabel.TextColor3 = Colors.Ink

		leftScoreCard.Face.BackgroundColor3 = Colors.PlayGreen
		leftScoreBox.BackgroundColor3 = Colors.PlayGreenDark
		allyRowLabel.Text = "VAGUE"
		allyScoreLabel.Text = tostring(waveNum)
		allyBarFill.Size = UDim2.fromScale(math.clamp(state.ZombiesRemaining / math.max(1, waveTotal), 0, 1), 1)

		rightScoreCard.Face.BackgroundColor3 = Colors.CoinGold
		rightScoreBox.BackgroundColor3 = Colors.AccentDark
		enemyRowLabel.Text = "CASH"
		enemyScoreLabel.Text = tostring(zombiePoints) .. "$"
		enemyBarFill.Size = UDim2.fromScale(math.clamp(zombiePoints / 2200, 0.08, 1), 1)
	elseif state.Mode == "TDM" then
		timerLabel.Text = formatClock(state.TimeRemaining)
		timerLabel.TextColor3 = if state.TimeRemaining <= 30 then Colors.Danger else Colors.Ink

		local myTeam = getLocalTeam()
		local allyScore = if myTeam == "OpFor" then state.TeamScores.OpFor else state.TeamScores.TaskForce
		local enemyScore = if myTeam == "OpFor" then state.TeamScores.TaskForce else state.TeamScores.OpFor

		local allyFace = if myTeam == "OpFor" then Colors.TeamOpFor else Colors.TeamTaskForce
		local allyDepth = if myTeam == "OpFor" then Colors.TeamOpForDark else Colors.TeamTaskForceDark
		local enemyFace = if myTeam == "OpFor" then Colors.TeamTaskForce else Colors.TeamOpFor
		local enemyDepth = if myTeam == "OpFor" then Colors.TeamTaskForceDark else Colors.TeamOpForDark

		leftScoreCard.Face.BackgroundColor3 = allyFace
		leftScoreBox.BackgroundColor3 = allyDepth
		allyRowLabel.Text = if myTeam == "OpFor" then "OPFOR" else "TF141"
		allyScoreLabel.Text = tostring(allyScore)
		allyBarFill.Size = UDim2.fromScale(math.clamp(allyScore / math.max(1, state.ScoreLimit), 0, 1), 1)

		rightScoreCard.Face.BackgroundColor3 = enemyFace
		rightScoreBox.BackgroundColor3 = enemyDepth
		enemyRowLabel.Text = if myTeam == "OpFor" then "TF141" else "OPFOR"
		enemyScoreLabel.Text = tostring(enemyScore)
		enemyBarFill.Size = UDim2.fromScale(math.clamp(enemyScore / math.max(1, state.ScoreLimit), 0, 1), 1)
	else
		timerLabel.Text = formatClock(state.TimeRemaining)
		timerLabel.TextColor3 = if state.TimeRemaining <= 30 then Colors.Danger else Colors.Ink

		local myKills = 0
		local myId = "player_" .. tostring(localPlayer.UserId)
		for _, entry in latestScoreboard do
			if entry.Id == myId then
				myKills = entry.Kills
				break
			end
		end

		leftScoreCard.Face.BackgroundColor3 = Colors.AccentOrange
		leftScoreBox.BackgroundColor3 = Colors.AccentOrangeDark
		allyRowLabel.Text = "VOUS"
		allyScoreLabel.Text = tostring(myKills)
		allyBarFill.Size = UDim2.fromScale(math.clamp(myKills / math.max(1, state.ScoreLimit), 0, 1), 1)

		rightScoreCard.Face.BackgroundColor3 = Colors.TeamOpFor
		rightScoreBox.BackgroundColor3 = Colors.TeamOpForDark
		enemyRowLabel.Text = "1ER"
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
			matchEndTitle.TextColor3 = if won then Colors.PlayGreen else Colors.Danger
			matchEndBanner.BackgroundColor3 = if won then Colors.PlayGreenDark else Colors.DangerDark
		else
			matchEndTitle.TextColor3 = Colors.AccentOrange
			matchEndBanner.BackgroundColor3 = Colors.AccentDark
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
	table.clear(snap.EquippedAttachments)
	if currentProfile.EquippedAttachments ~= nil then
		for wId, slots in currentProfile.EquippedAttachments do
			snap.EquippedAttachments[wId] = table.clone(slots)
		end
	end
	FPSState.Notify()

	refreshProfilePill()
	LobbyScene.SetEquippedWeapon(
		selectedLoadout.PrimaryId,
		getEquippedSkinForWeapon(selectedLoadout.PrimaryId),
		getEquippedAttachmentsForWeapon(selectedLoadout.PrimaryId)
	)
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
		local color = if payload.Delta > 0 then Colors.CoinGold else Colors.PlayGreen
		local deltaLbl = FlockoTheme.MakeOutlinedLabel(scoreBar, string.format("%s%d$", sign, payload.Delta), Fonts.Display, 20, color, Enum.TextXAlignment.Right, 2.2)
		deltaLbl.AnchorPoint = Vector2.new(1, 0)
		deltaLbl.Position = UDim2.new(1, -4, 0, 62)
		deltaLbl.Size = UDim2.fromOffset(110, 24)
		FlockoTheme.PopScale(deltaLbl, 1.18, 0.16)
		task.delay(0.95, function()
			if deltaLbl.Parent == nil then
				return
			end
			local tw = TweenService:Create(deltaLbl, TweenInfo.new(0.24), { TextTransparency = 1 })
			local st = deltaLbl:FindFirstChildOfClass("UIStroke")
			if st ~= nil then
				TweenService:Create(st, TweenInfo.new(0.24), { Transparency = 1 }):Play()
			end
			tw:Play()
			tw.Completed:Once(function()
				if deltaLbl.Parent ~= nil then
					deltaLbl:Destroy()
				end
			end)
		end)
	elseif payload.Reason == "POINTS INSUFFISANTS" then
		local warnLbl = FlockoTheme.MakeOutlinedLabel(scoreBar, "CASH INSUFFISANT", Fonts.Bold, 13, Colors.Danger, Enum.TextXAlignment.Right, 2)
		warnLbl.AnchorPoint = Vector2.new(1, 0)
		warnLbl.Position = UDim2.new(1, -4, 0, 62)
		warnLbl.Size = UDim2.fromOffset(160, 22)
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

lobbyTeamsRemote.OnClientEvent:Connect(function(_rawPayload: unknown)
	-- Les équipes et bots s'équilibrent automatiquement en 5v5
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
		tsFeedbackLbl.TextColor3 = Colors.DangerBright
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
