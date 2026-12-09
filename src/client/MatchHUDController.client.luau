--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

-- Remplace la liste des joueurs et la barre de vie natives par le scoreboard MW2 et le HUD CoD
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local AudioManager = require(script.Parent.AudioManager)

type GameMode = GameConfig.GameMode
type BotDifficulty = GameConfig.BotDifficulty
type MatchPhase = GameConfig.MatchPhase
type TeamId = GameConfig.TeamId
type MatchStatePayload = GameConfig.MatchStatePayload
type ScoreboardEntry = GameConfig.ScoreboardEntry
type KillFeedPayload = GameConfig.KillFeedPayload

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local matchStateRemote = remotesFolder:WaitForChild("MatchStateUpdate") :: RemoteEvent
local scoreboardRemote = remotesFolder:WaitForChild("ScoreboardUpdate") :: RemoteEvent
local killFeedRemote = remotesFolder:WaitForChild("KillFeedUpdate") :: RemoteEvent
local startMatchRemote = remotesFolder:WaitForChild("StartMatchRequest") :: RemoteEvent

local existingGui = playerGui:FindFirstChild("CoD_MatchHUD")
if existingGui ~= nil then
	existingGui:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "CoD_MatchHUD"
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 10
screenGui.Parent = playerGui

local function addCorner(parent: GuiObject, radiusPx: number): ()
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, transparency: number, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency
	stroke.Parent = parent
	return stroke
end

local function makeLabel(
	parent: Instance,
	text: string,
	font: Enum.Font,
	sizePx: number,
	color: Color3,
	alignX: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.Font = font
	label.TextSize = sizePx
	label.TextColor3 = color
	label.TextXAlignment = alignX or Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

-- État local UI
local selectedMode: GameMode = "TDM"
local selectedCombatants: number = 10
local selectedDifficulty: BotDifficulty = "Regular"
local isTabHeld = false
local currentPhase: MatchPhase = "ModeSelect"
local lastCountdownSeen = -1
local latestMatchState: MatchStatePayload? = nil
local latestScoreboard: { ScoreboardEntry } = {}
local orbitAngle = 0

local function getLocalTeam(): TeamId
	local attr = localPlayer:GetAttribute("MatchTeam")
	if attr == "TaskForce" or attr == "OpFor" or attr == "FFA" then
		return attr
	end
	return "TaskForce"
end

-- ==========================================
-- 1. MENU DE SÉLECTION DE MODE (PRÉ-PARTIE)
-- ==========================================
local lobbyBackdrop = Instance.new("Frame")
lobbyBackdrop.Name = "LobbyOverlay"
lobbyBackdrop.Size = UDim2.fromScale(1, 1)
lobbyBackdrop.BackgroundColor3 = Color3.fromRGB(8, 10, 14)
lobbyBackdrop.BackgroundTransparency = 0.42
lobbyBackdrop.BorderSizePixel = 0
lobbyBackdrop.Parent = screenGui

local lobbyCard = Instance.new("Frame")
lobbyCard.Name = "LobbyCard"
lobbyCard.AnchorPoint = Vector2.new(0.5, 0.5)
lobbyCard.Position = UDim2.fromScale(0.5, 0.5)
lobbyCard.Size = UDim2.fromOffset(660, 470)
lobbyCard.BackgroundColor3 = Color3.fromRGB(16, 19, 24)
lobbyCard.BackgroundTransparency = 0.08
lobbyCard.BorderSizePixel = 0
lobbyCard.Parent = lobbyBackdrop
addCorner(lobbyCard, 10)
addStroke(lobbyCard, Color3.fromRGB(115, 130, 150), 0.55, 1.5)

local headerBar = Instance.new("Frame")
headerBar.Size = UDim2.new(1, 0, 0, 66)
headerBar.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
headerBar.BorderSizePixel = 0
headerBar.Parent = lobbyCard
addCorner(headerBar, 10)

local titleLabel = makeLabel(headerBar, "CALL OF ROBLOX // MATCH PRIVÉ", Enum.Font.GothamBlack, 22, Color3.fromRGB(245, 248, 252))
titleLabel.Position = UDim2.fromOffset(24, 12)
titleLabel.Size = UDim2.new(1, -48, 0, 26)

local subTitleLabel = makeLabel(
	headerBar,
	"CHOISISSEZ VOTRE MODE DE JEU ET CONFIGUREZ LES BOTS",
	Enum.Font.GothamMedium,
	12,
	Color3.fromRGB(152, 166, 184)
)
subTitleLabel.Position = UDim2.fromOffset(24, 38)
subTitleLabel.Size = UDim2.new(1, -48, 0, 18)

-- Choix du mode : MME vs Mêlée Générale
local modeHeader = makeLabel(lobbyCard, "MODE DE JEU", Enum.Font.GothamBold, 13, Color3.fromRGB(175, 188, 204))
modeHeader.Position = UDim2.fromOffset(24, 82)
modeHeader.Size = UDim2.fromOffset(200, 20)

local modeButtons: { [GameMode]: { Frame: TextButton, Stroke: UIStroke } } = {}

local function createModeCard(modeId: GameMode, posX: number): ()
	local def = GameConfig.Modes[modeId]
	local btn = Instance.new("TextButton")
	btn.Name = "Mode_" .. modeId
	btn.Position = UDim2.fromOffset(posX, 108)
	btn.Size = UDim2.fromOffset(298, 96)
	btn.BackgroundColor3 = Color3.fromRGB(24, 29, 36)
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.BorderSizePixel = 0
	btn.Parent = lobbyCard
	addCorner(btn, 8)
	local stroke = addStroke(btn, Color3.fromRGB(90, 105, 125), 0.5, 1.5)

	local tag = makeLabel(btn, def.ShortName, Enum.Font.GothamBlack, 12, Color3.fromRGB(255, 198, 72))
	tag.Position = UDim2.fromOffset(14, 10)
	tag.Size = UDim2.fromOffset(80, 16)

	local nameLbl = makeLabel(btn, string.upper(def.DisplayName), Enum.Font.GothamBold, 15, Color3.fromRGB(245, 248, 252))
	nameLbl.Position = UDim2.fromOffset(14, 28)
	nameLbl.Size = UDim2.new(1, -28, 0, 22)

	local descLbl = makeLabel(btn, def.Description, Enum.Font.Gotham, 12, Color3.fromRGB(168, 178, 192))
	descLbl.Position = UDim2.fromOffset(14, 54)
	descLbl.Size = UDim2.new(1, -28, 0, 34)
	descLbl.TextWrapped = true
	descLbl.TextYAlignment = Enum.TextYAlignment.Top

	modeButtons[modeId] = { Frame = btn, Stroke = stroke }

	btn.MouseButton1Click:Connect(function()
		selectedMode = modeId
		selectedCombatants = def.DefaultCombatants
		AudioManager.Play2D("Equip")
	end)
end

createModeCard("TDM", 24)
createModeCard("FFA", 338)

-- Sélecteur nombre de combattants
local countHeader = makeLabel(lobbyCard, "COMBATTANTS DANS L'ARÈNE (JOUEURS + BOTS)", Enum.Font.GothamBold, 13, Color3.fromRGB(175, 188, 204))
countHeader.Position = UDim2.fromOffset(24, 222)
countHeader.Size = UDim2.fromOffset(420, 20)

local countButtons: { [number]: { Btn: TextButton, Stroke: UIStroke } } = {}
for idx, countVal in GameConfig.CombatantOptions do
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.fromOffset(24 + (idx - 1) * 124, 248)
	btn.Size = UDim2.fromOffset(114, 40)
	btn.BackgroundColor3 = Color3.fromRGB(24, 29, 36)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 15
	btn.TextColor3 = Color3.fromRGB(240, 244, 248)
	btn.Text = tostring(countVal)
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Parent = lobbyCard
	addCorner(btn, 6)
	local stroke = addStroke(btn, Color3.fromRGB(90, 105, 125), 0.55, 1.5)
	countButtons[countVal] = { Btn = btn, Stroke = stroke }

	btn.MouseButton1Click:Connect(function()
		selectedCombatants = countVal
		AudioManager.Play2D("Equip")
	end)
end

-- Sélecteur difficulté des bots
local diffHeader = makeLabel(lobbyCard, "DIFFICULTÉ DES BOTS", Enum.Font.GothamBold, 13, Color3.fromRGB(175, 188, 204))
diffHeader.Position = UDim2.fromOffset(24, 304)
diffHeader.Size = UDim2.fromOffset(300, 20)

local diffOrder: { BotDifficulty } = { "Recruit", "Regular", "Veteran" }
local diffButtons: { [BotDifficulty]: { Btn: TextButton, Stroke: UIStroke } } = {}
for idx, diffId in diffOrder do
	local def = GameConfig.Difficulties[diffId]
	local btn = Instance.new("TextButton")
	btn.Position = UDim2.fromOffset(24 + (idx - 1) * 208, 330)
	btn.Size = UDim2.fromOffset(196, 40)
	btn.BackgroundColor3 = Color3.fromRGB(24, 29, 36)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 14
	btn.TextColor3 = Color3.fromRGB(240, 244, 248)
	btn.Text = string.upper(def.DisplayName)
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Parent = lobbyCard
	addCorner(btn, 6)
	local stroke = addStroke(btn, Color3.fromRGB(90, 105, 125), 0.55, 1.5)
	diffButtons[diffId] = { Btn = btn, Stroke = stroke }

	btn.MouseButton1Click:Connect(function()
		selectedDifficulty = diffId
		AudioManager.Play2D("Equip")
	end)
end

-- Bouton Lancer le match
local launchBtn = Instance.new("TextButton")
launchBtn.Name = "LaunchMatchButton"
launchBtn.Position = UDim2.fromOffset(24, 392)
launchBtn.Size = UDim2.new(1, -48, 0, 52)
launchBtn.BackgroundColor3 = Color3.fromRGB(58, 148, 86)
launchBtn.Font = Enum.Font.GothamBlack
launchBtn.TextSize = 18
launchBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
launchBtn.Text = "DÉPLOYER DANS L'ARÈNE"
launchBtn.AutoButtonColor = true
launchBtn.BorderSizePixel = 0
launchBtn.Parent = lobbyCard
addCorner(launchBtn, 8)
addStroke(launchBtn, Color3.fromRGB(120, 235, 155), 0.35, 1.5)

launchBtn.MouseButton1Click:Connect(function()
	AudioManager.Play2D("MatchStart")
	startMatchRemote:FireServer({
		Mode = selectedMode,
		TotalCombatants = selectedCombatants,
		Difficulty = selectedDifficulty,
	})
end)

local function refreshLobbyVisuals(): ()
	for modeId, item in modeButtons do
		local isSelected = (selectedMode == modeId)
		item.Frame.BackgroundColor3 = if isSelected then Color3.fromRGB(32, 44, 58) else Color3.fromRGB(24, 29, 36)
		item.Stroke.Color = if isSelected then Color3.fromRGB(82, 178, 255) else Color3.fromRGB(90, 105, 125)
		item.Stroke.Transparency = if isSelected then 0 else 0.55
	end

	for countVal, item in countButtons do
		local isSelected = (selectedCombatants == countVal)
		item.Btn.BackgroundColor3 = if isSelected then Color3.fromRGB(32, 44, 58) else Color3.fromRGB(24, 29, 36)
		item.Stroke.Color = if isSelected then Color3.fromRGB(82, 178, 255) else Color3.fromRGB(90, 105, 125)
		item.Stroke.Transparency = if isSelected then 0 else 0.55
	end

	for diffId, item in diffButtons do
		local isSelected = (selectedDifficulty == diffId)
		item.Btn.BackgroundColor3 = if isSelected then Color3.fromRGB(32, 44, 58) else Color3.fromRGB(24, 29, 36)
		item.Stroke.Color = if isSelected then Color3.fromRGB(255, 198, 72) else Color3.fromRGB(90, 105, 125)
		item.Stroke.Transparency = if isSelected then 0 else 0.55
	end
end

refreshLobbyVisuals()

-- ==========================================
-- 2. COMPTE À REBOURS (COUNTDOWN)
-- ==========================================
local countdownBanner = Instance.new("Frame")
countdownBanner.Name = "CountdownBanner"
countdownBanner.AnchorPoint = Vector2.new(0.5, 0.5)
countdownBanner.Position = UDim2.fromScale(0.5, 0.36)
countdownBanner.Size = UDim2.fromOffset(420, 120)
countdownBanner.BackgroundColor3 = Color3.fromRGB(12, 15, 20)
countdownBanner.BackgroundTransparency = 0.2
countdownBanner.BorderSizePixel = 0
countdownBanner.Visible = false
countdownBanner.Parent = screenGui
addCorner(countdownBanner, 8)
addStroke(countdownBanner, Color3.fromRGB(255, 205, 80), 0.3, 1.5)

local countdownModeLabel = makeLabel(
	countdownBanner,
	"MATCH À MORT PAR ÉQUIPE",
	Enum.Font.GothamBold,
	16,
	Color3.fromRGB(255, 205, 80),
	Enum.TextXAlignment.Center
)
countdownModeLabel.Position = UDim2.fromOffset(0, 16)
countdownModeLabel.Size = UDim2.new(1, 0, 0, 24)

local countdownNumberLabel = makeLabel(
	countdownBanner,
	"3",
	Enum.Font.GothamBlack,
	52,
	Color3.fromRGB(255, 255, 255),
	Enum.TextXAlignment.Center
)
countdownNumberLabel.Position = UDim2.fromOffset(0, 44)
countdownNumberLabel.Size = UDim2.new(1, 0, 0, 60)

-- ==========================================
-- 3. SCOREBAR MW2 (HAUT GAUCHE)
-- ==========================================
local scoreBar = Instance.new("Frame")
scoreBar.Name = "MW2ScoreBar"
scoreBar.Position = UDim2.fromOffset(24, 24)
scoreBar.Size = UDim2.fromOffset(290, 76)
scoreBar.BackgroundColor3 = Color3.fromRGB(14, 17, 22)
scoreBar.BackgroundTransparency = 0.25
scoreBar.BorderSizePixel = 0
scoreBar.Visible = false
scoreBar.Parent = screenGui
addCorner(scoreBar, 8)
addStroke(scoreBar, Color3.fromRGB(255, 255, 255), 0.85, 1)

local topRowMode = makeLabel(scoreBar, "MME • LIMITE 40", Enum.Font.GothamBold, 11, Color3.fromRGB(168, 180, 196))
topRowMode.Position = UDim2.fromOffset(12, 6)
topRowMode.Size = UDim2.fromOffset(180, 16)

local timerLabel = makeLabel(scoreBar, "05:00", Enum.Font.GothamBlack, 15, Color3.fromRGB(245, 248, 252), Enum.TextXAlignment.Right)
timerLabel.Position = UDim2.new(1, -92, 0, 4)
timerLabel.Size = UDim2.fromOffset(80, 20)

-- Ligne Allié / Joueur
local allyRowLabel = makeLabel(scoreBar, "TF141", Enum.Font.GothamBold, 13, Color3.fromRGB(85, 172, 255))
allyRowLabel.Position = UDim2.fromOffset(12, 26)
allyRowLabel.Size = UDim2.fromOffset(66, 20)

local allyBarBg = Instance.new("Frame")
allyBarBg.Position = UDim2.fromOffset(82, 31)
allyBarBg.Size = UDim2.fromOffset(152, 10)
allyBarBg.BackgroundColor3 = Color3.fromRGB(36, 42, 50)
allyBarBg.BorderSizePixel = 0
allyBarBg.Parent = scoreBar
addCorner(allyBarBg, 3)

local allyBarFill = Instance.new("Frame")
allyBarFill.Size = UDim2.fromScale(0, 1)
allyBarFill.BackgroundColor3 = Color3.fromRGB(68, 158, 255)
allyBarFill.BorderSizePixel = 0
allyBarFill.Parent = allyBarBg
addCorner(allyBarFill, 3)

local allyScoreLabel = makeLabel(scoreBar, "0", Enum.Font.GothamBlack, 15, Color3.fromRGB(245, 248, 252), Enum.TextXAlignment.Right)
allyScoreLabel.Position = UDim2.new(1, -50, 0, 26)
allyScoreLabel.Size = UDim2.fromOffset(38, 20)

-- Ligne Ennemi / Leader
local enemyRowLabel = makeLabel(scoreBar, "OPFOR", Enum.Font.GothamBold, 13, Color3.fromRGB(242, 96, 84))
enemyRowLabel.Position = UDim2.fromOffset(12, 49)
enemyRowLabel.Size = UDim2.fromOffset(66, 20)

local enemyBarBg = Instance.new("Frame")
enemyBarBg.Position = UDim2.fromOffset(82, 54)
enemyBarBg.Size = UDim2.fromOffset(152, 10)
enemyBarBg.BackgroundColor3 = Color3.fromRGB(36, 42, 50)
enemyBarBg.BorderSizePixel = 0
enemyBarBg.Parent = scoreBar
addCorner(enemyBarBg, 3)

local enemyBarFill = Instance.new("Frame")
enemyBarFill.Size = UDim2.fromScale(0, 1)
enemyBarFill.BackgroundColor3 = Color3.fromRGB(238, 86, 74)
enemyBarFill.BorderSizePixel = 0
enemyBarFill.Parent = enemyBarBg
addCorner(enemyBarFill, 3)

local enemyScoreLabel = makeLabel(scoreBar, "0", Enum.Font.GothamBlack, 15, Color3.fromRGB(245, 248, 252), Enum.TextXAlignment.Right)
enemyScoreLabel.Position = UDim2.new(1, -50, 0, 49)
enemyScoreLabel.Size = UDim2.fromOffset(38, 20)

-- Hint touche Tab sous la scorebar
local tabHintLabel = makeLabel(scoreBar, "[TAB] SCORES", Enum.Font.GothamMedium, 10, Color3.fromRGB(145, 155, 170))
tabHintLabel.Position = UDim2.fromOffset(12, 78)
tabHintLabel.Size = UDim2.fromOffset(140, 14)

-- ==========================================
-- 4. KILLFEED GLOBAL (HAUT DROITE)
-- ==========================================
local killFeedList = Instance.new("Frame")
killFeedList.Name = "GlobalKillFeed"
killFeedList.AnchorPoint = Vector2.new(1, 0)
killFeedList.Position = UDim2.new(1, -24, 0, 24)
killFeedList.Size = UDim2.fromOffset(380, 180)
killFeedList.BackgroundTransparency = 1
killFeedList.Parent = screenGui

local killFeedLayout = Instance.new("UIListLayout")
killFeedLayout.SortOrder = Enum.SortOrder.LayoutOrder
killFeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
killFeedLayout.Padding = UDim.new(0, 5)
killFeedLayout.Parent = killFeedList

local feedOrder = 0

local function getTeamTextColor(teamId: TeamId, name: string): Color3
	if name == localPlayer.DisplayName then
		return Color3.fromRGB(255, 214, 78)
	end
	if latestMatchState ~= nil and latestMatchState.Mode == "FFA" then
		return Color3.fromRGB(230, 234, 240)
	end
	return GameConfig.Teams[teamId].Color
end

local function pushKillFeedItem(payload: KillFeedPayload): ()
	feedOrder += 1
	local row = Instance.new("Frame")
	row.LayoutOrder = -feedOrder
	row.Size = UDim2.fromOffset(360, 28)
	row.BackgroundColor3 = Color3.fromRGB(14, 17, 22)
	row.BackgroundTransparency = 0.25
	row.BorderSizePixel = 0
	row.Parent = killFeedList
	addCorner(row, 5)

	local weaponStats = WeaponConfig.GetById(payload.WeaponId)
	local weaponShort = if weaponStats ~= nil then weaponStats.Id else payload.WeaponId
	local hsTag = if payload.IsHeadshot then " [HS]" else ""

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.Parent = row

	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = row

	local killerLbl = makeLabel(row, payload.KillerName, Enum.Font.GothamBold, 13, getTeamTextColor(payload.KillerTeam, payload.KillerName))
	killerLbl.AutomaticSize = Enum.AutomaticSize.X
	killerLbl.Size = UDim2.fromOffset(0, 24)

	local midLbl = makeLabel(
		row,
		string.format("[%s%s]", weaponShort, hsTag),
		Enum.Font.GothamMedium,
		11,
		if payload.IsHeadshot then Color3.fromRGB(255, 208, 70) else Color3.fromRGB(172, 182, 196)
	)
	midLbl.AutomaticSize = Enum.AutomaticSize.X
	midLbl.Size = UDim2.fromOffset(0, 24)

	local victimLbl = makeLabel(row, payload.VictimName, Enum.Font.GothamBold, 13, getTeamTextColor(payload.VictimTeam, payload.VictimName))
	victimLbl.AutomaticSize = Enum.AutomaticSize.X
	victimLbl.Size = UDim2.fromOffset(0, 24)

	-- Conserver au maximum 5 lignes visibles
	local rows = {}
	for _, child in killFeedList:GetChildren() do
		if child:IsA("Frame") then
			table.insert(rows, child)
		end
	end
	if #rows > 5 then
		table.sort(rows, function(a, b)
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
		local tween = TweenService:Create(row, TweenInfo.new(0.4), { BackgroundTransparency = 1 })
		tween:Play()
		for _, lbl in { killerLbl, midLbl, victimLbl } do
			TweenService:Create(lbl, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		end
		tween.Completed:Once(function()
			if row.Parent ~= nil then
				row:Destroy()
			end
		end)
	end)
end

-- ==========================================
-- 5. OVERLAY RÉAPPARITION (MORT DU JOUEUR)
-- ==========================================
local respawnBanner = Instance.new("Frame")
respawnBanner.Name = "RespawnOverlay"
respawnBanner.AnchorPoint = Vector2.new(0.5, 0.5)
respawnBanner.Position = UDim2.fromScale(0.5, 0.48)
respawnBanner.Size = UDim2.fromOffset(300, 56)
respawnBanner.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
respawnBanner.BackgroundTransparency = 0.2
respawnBanner.BorderSizePixel = 0
respawnBanner.Visible = false
respawnBanner.Parent = screenGui
addCorner(respawnBanner, 8)
addStroke(respawnBanner, Color3.fromRGB(235, 72, 72), 0.35, 1.5)

local respawnLabel = makeLabel(
	respawnBanner,
	"ÉLIMINÉ • RÉAPPARITION...",
	Enum.Font.GothamBold,
	15,
	Color3.fromRGB(248, 248, 250),
	Enum.TextXAlignment.Center
)
respawnLabel.Size = UDim2.fromScale(1, 1)

-- ==========================================
-- 6. TABLEAU DES SCORES STYLE MW2 (TOUCHE TAB)
-- ==========================================
local scoreboardRoot = Instance.new("Frame")
scoreboardRoot.Name = "MW2Scoreboard"
scoreboardRoot.AnchorPoint = Vector2.new(0.5, 0.5)
scoreboardRoot.Position = UDim2.fromScale(0.5, 0.5)
scoreboardRoot.Size = UDim2.fromOffset(740, 470)
scoreboardRoot.BackgroundColor3 = Color3.fromRGB(12, 15, 20)
scoreboardRoot.BackgroundTransparency = 0.12
scoreboardRoot.BorderSizePixel = 0
scoreboardRoot.Visible = false
scoreboardRoot.Parent = screenGui
addCorner(scoreboardRoot, 10)
addStroke(scoreboardRoot, Color3.fromRGB(130, 145, 165), 0.5, 1.5)

local sbTitleBar = Instance.new("Frame")
sbTitleBar.Size = UDim2.new(1, 0, 0, 48)
sbTitleBar.BackgroundColor3 = Color3.fromRGB(20, 25, 32)
sbTitleBar.BorderSizePixel = 0
sbTitleBar.Parent = scoreboardRoot
addCorner(sbTitleBar, 10)

local sbTitleLabel = makeLabel(sbTitleBar, "MATCH À MORT PAR ÉQUIPE", Enum.Font.GothamBlack, 17, Color3.fromRGB(245, 248, 252))
sbTitleLabel.Position = UDim2.fromOffset(18, 12)
sbTitleLabel.Size = UDim2.fromOffset(380, 24)

local sbMetaLabel = makeLabel(sbTitleBar, "LIMITE : 40", Enum.Font.GothamBold, 14, Color3.fromRGB(255, 204, 76), Enum.TextXAlignment.Right)
sbMetaLabel.Position = UDim2.new(1, -220, 0, 12)
sbMetaLabel.Size = UDim2.fromOffset(200, 24)

local sbContent = Instance.new("ScrollingFrame")
sbContent.Position = UDim2.fromOffset(14, 58)
sbContent.Size = UDim2.new(1, -28, 1, -72)
sbContent.BackgroundTransparency = 1
sbContent.BorderSizePixel = 0
sbContent.ScrollBarThickness = 4
sbContent.AutomaticCanvasSize = Enum.AutomaticSize.Y
sbContent.CanvasSize = UDim2.fromOffset(0, 0)
sbContent.Parent = scoreboardRoot

local sbLayout = Instance.new("UIListLayout")
sbLayout.SortOrder = Enum.SortOrder.LayoutOrder
sbLayout.Padding = UDim.new(0, 4)
sbLayout.Parent = sbContent

local function addScoreboardHeader(title: string, accentColor: Color3, order: number): ()
	local header = Instance.new("Frame")
	header.LayoutOrder = order
	header.Size = UDim2.new(1, 0, 0, 28)
	header.BackgroundColor3 = accentColor
	header.BackgroundTransparency = 0.72
	header.BorderSizePixel = 0
	header.Parent = sbContent
	addCorner(header, 4)

	local teamLbl = makeLabel(header, title, Enum.Font.GothamBlack, 13, Color3.fromRGB(255, 255, 255))
	teamLbl.Position = UDim2.fromOffset(12, 0)
	teamLbl.Size = UDim2.fromOffset(260, 28)

	local cols = {
		{ Text = "SCORE", X = 370, W = 72 },
		{ Text = "K", X = 460, W = 52 },
		{ Text = "D", X = 528, W = 52 },
		{ Text = "K/D", X = 596, W = 72 },
	}
	for _, col in cols do
		local cLbl = makeLabel(header, col.Text, Enum.Font.GothamBold, 12, Color3.fromRGB(220, 228, 238), Enum.TextXAlignment.Center)
		cLbl.Position = UDim2.fromOffset(col.X, 0)
		cLbl.Size = UDim2.fromOffset(col.W, 28)
	end
end

local function addScoreboardRow(entry: ScoreboardEntry, order: number): ()
	local isLocal = (entry.Id == "player_" .. tostring(localPlayer.UserId))
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 28)
	row.BackgroundColor3 = if isLocal then Color3.fromRGB(48, 56, 72) else Color3.fromRGB(20, 24, 30)
	row.BackgroundTransparency = if entry.IsAlive then 0.15 else 0.45
	row.BorderSizePixel = 0
	row.Parent = sbContent
	addCorner(row, 4)

	if isLocal then
		addStroke(row, Color3.fromRGB(255, 206, 78), 0.25, 1)
	end

	local nameSuffix = if entry.IsBot then " [BOT]" else ""
	local statusPrefix = if entry.IsAlive then "" else "✕ "
	local nameColor = if isLocal
		then Color3.fromRGB(255, 214, 86)
		elseif entry.IsAlive then Color3.fromRGB(238, 242, 248)
		else Color3.fromRGB(138, 146, 158)

	local nameLbl = makeLabel(row, statusPrefix .. entry.Name .. nameSuffix, Enum.Font.GothamBold, 13, nameColor)
	nameLbl.Position = UDim2.fromOffset(12, 0)
	nameLbl.Size = UDim2.fromOffset(340, 28)

	local kd = if entry.Deaths > 0 then (entry.Kills / entry.Deaths) else entry.Kills
	local kdText = string.format("%.2f", kd)

	local vals = {
		{ Text = tostring(entry.Score), X = 370, W = 72 },
		{ Text = tostring(entry.Kills), X = 460, W = 52 },
		{ Text = tostring(entry.Deaths), X = 528, W = 52 },
		{ Text = kdText, X = 596, W = 72 },
	}
	for _, val in vals do
		local vLbl = makeLabel(row, val.Text, Enum.Font.GothamBold, 13, nameColor, Enum.TextXAlignment.Center)
		vLbl.Position = UDim2.fromOffset(val.X, 0)
		vLbl.Size = UDim2.fromOffset(val.W, 28)
	end
end

local function renderScoreboard(): ()
	for _, child in sbContent:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local state = latestMatchState
	if state == nil then
		return
	end

	local modeDef = GameConfig.Modes[state.Mode]
	sbTitleLabel.Text = string.upper(modeDef.DisplayName)
	sbMetaLabel.Text = string.format("LIMITE : %d ELIM.", modeDef.ScoreLimit)

	local order = 0
	if state.Mode == "TDM" then
		order += 1
		addScoreboardHeader(
			string.format("TASK FORCE 141  —  %d", state.TeamScores.TaskForce),
			GameConfig.Teams.TaskForce.Color,
			order
		)
		for _, entry in latestScoreboard do
			if entry.Team == "TaskForce" then
				order += 1
				addScoreboardRow(entry, order)
			end
		end

		order += 1
		addScoreboardHeader(
			string.format("OPFOR  —  %d", state.TeamScores.OpFor),
			GameConfig.Teams.OpFor.Color,
			order
		)
		for _, entry in latestScoreboard do
			if entry.Team == "OpFor" then
				order += 1
				addScoreboardRow(entry, order)
			end
		end
	else
		order += 1
		addScoreboardHeader("CLASSEMENT MÊLÉE GÉNÉRALE", GameConfig.Teams.FFA.Color, order)
		for _, entry in latestScoreboard do
			order += 1
			addScoreboardRow(entry, order)
		end
	end
end

-- ==========================================
-- 7. ÉCRAN DE FIN DE PARTIE
-- ==========================================
local matchEndBanner = Instance.new("Frame")
matchEndBanner.Name = "MatchEndBanner"
matchEndBanner.AnchorPoint = Vector2.new(0.5, 0)
matchEndBanner.Position = UDim2.fromScale(0.5, 0.04)
matchEndBanner.Size = UDim2.fromOffset(620, 92)
matchEndBanner.BackgroundColor3 = Color3.fromRGB(14, 17, 24)
matchEndBanner.BackgroundTransparency = 0.12
matchEndBanner.BorderSizePixel = 0
matchEndBanner.Visible = false
matchEndBanner.Parent = screenGui
addCorner(matchEndBanner, 10)
local matchEndStroke = addStroke(matchEndBanner, Color3.fromRGB(255, 205, 76), 0.2, 2)

local matchEndTitle = makeLabel(
	matchEndBanner,
	"VICTOIRE",
	Enum.Font.GothamBlack,
	28,
	Color3.fromRGB(255, 212, 82),
	Enum.TextXAlignment.Center
)
matchEndTitle.Position = UDim2.fromOffset(0, 12)
matchEndTitle.Size = UDim2.new(1, 0, 0, 34)

local matchEndMvp = makeLabel(
	matchEndBanner,
	"MVP : - (0 ÉLIM.)",
	Enum.Font.GothamBold,
	14,
	Color3.fromRGB(220, 228, 240),
	Enum.TextXAlignment.Center
)
matchEndMvp.Position = UDim2.fromOffset(0, 52)
matchEndMvp.Size = UDim2.new(1, 0, 0, 24)

-- ==========================================
-- 8. SYNCHRONISATION & MISE À JOUR UI
-- ==========================================
local function formatClock(seconds: number): string
	local mins = math.floor(seconds / 60)
	local secs = seconds % 60
	return string.format("%02d:%02d", mins, secs)
end

local function updateVisibilityAndHUD(state: MatchStatePayload): ()
	local phase = state.Phase
	currentPhase = phase

	lobbyBackdrop.Visible = (phase == "ModeSelect")
	countdownBanner.Visible = (phase == "Countdown")
	scoreBar.Visible = (phase == "InProgress" or phase == "Countdown")
	matchEndBanner.Visible = (phase == "MatchEnd")

	if phase == "MatchEnd" then
		scoreboardRoot.Position = UDim2.fromScale(0.5, 0.56)
		scoreboardRoot.Visible = true
	else
		scoreboardRoot.Position = UDim2.fromScale(0.5, 0.5)
		scoreboardRoot.Visible = isTabHeld and (phase == "InProgress" or phase == "Countdown")
	end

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

	-- Scorebar MW2
	local modeDef = GameConfig.Modes[state.Mode]
	topRowMode.Text = string.format("%s • LIMITE %d", modeDef.ShortName, state.ScoreLimit)
	timerLabel.Text = formatClock(state.TimeRemaining)

	if state.Mode == "TDM" then
		local myTeam = getLocalTeam()
		local allyScore = if myTeam == "OpFor" then state.TeamScores.OpFor else state.TeamScores.TaskForce
		local enemyScore = if myTeam == "OpFor" then state.TeamScores.TaskForce else state.TeamScores.OpFor

		allyRowLabel.Text = if myTeam == "OpFor" then "OPFOR" else "TF141"
		enemyRowLabel.Text = if myTeam == "OpFor" then "TF141" else "OPFOR"
		allyRowLabel.TextColor3 = Color3.fromRGB(85, 172, 255)
		allyBarFill.BackgroundColor3 = Color3.fromRGB(68, 158, 255)
		enemyRowLabel.TextColor3 = Color3.fromRGB(242, 96, 84)
		enemyBarFill.BackgroundColor3 = Color3.fromRGB(238, 86, 74)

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

		allyRowLabel.Text = "VOUS"
		allyRowLabel.TextColor3 = Color3.fromRGB(255, 214, 78)
		allyBarFill.BackgroundColor3 = Color3.fromRGB(255, 204, 72)
		allyScoreLabel.Text = tostring(myKills)
		allyBarFill.Size = UDim2.fromScale(math.clamp(myKills / math.max(1, state.ScoreLimit), 0, 1), 1)

		enemyRowLabel.Text = "1ER"
		enemyRowLabel.TextColor3 = Color3.fromRGB(220, 226, 236)
		enemyBarFill.BackgroundColor3 = Color3.fromRGB(235, 92, 82)
		enemyScoreLabel.Text = tostring(state.LeaderScore)
		enemyBarFill.Size = UDim2.fromScale(math.clamp(state.LeaderScore / math.max(1, state.ScoreLimit), 0, 1), 1)
	end

	if phase == "MatchEnd" then
		matchEndTitle.Text = state.WinnerText
		matchEndMvp.Text = string.format("MEILLEUR JOUEUR : %s  (%d ÉLIMINATIONS)", string.upper(state.MvpName), state.MvpKills)
		if state.Mode == "TDM" then
			local myTeam = getLocalTeam()
			local won = (state.WinnerTeam == myTeam)
			matchEndTitle.TextColor3 = if won then Color3.fromRGB(92, 224, 145) else Color3.fromRGB(245, 96, 86)
			matchEndStroke.Color = matchEndTitle.TextColor3
		else
			matchEndTitle.TextColor3 = Color3.fromRGB(255, 212, 82)
			matchEndStroke.Color = matchEndTitle.TextColor3
		end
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
	renderScoreboard()
end)

scoreboardRemote.OnClientEvent:Connect(function(rawEntries: unknown)
	if typeof(rawEntries) ~= "table" then
		return
	end
	latestScoreboard = rawEntries :: { ScoreboardEntry }
	if latestMatchState ~= nil then
		updateVisibilityAndHUD(latestMatchState)
	end
	renderScoreboard()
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

-- Caméra panoramique en phase menu & indicateur de respawn
RunService.RenderStepped:Connect(function(dt: number)
	if lobbyBackdrop.Visible then
		refreshLobbyVisuals()
	end

	local char = localPlayer.Character
	local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
	local isDeadInMatch = (currentPhase == "InProgress") and (char == nil or hum == nil or hum.Health <= 0)
	respawnBanner.Visible = isDeadInMatch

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
