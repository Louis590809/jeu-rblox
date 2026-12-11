--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)
local MatchRegistry = require(script.Parent.MatchRegistry)

local WallBuyManager = {}

local wallBuysFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("WallBuys")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "WallBuys"
	created.Parent = Workspace
	return created
end)()

-- Emplacements muraux répartis sur les bâtiments de La Cité Floko (Zombies Hood)
local WallBuyPlacements: { { WeaponId: string, CFrame: CFrame } } = {
	{ WeaponId = "MAC10", CFrame = CFrame.new(-80, 5.2, -41.75) * CFrame.Angles(0, math.rad(180), 0) },
	{ WeaponId = "STERLING", CFrame = CFrame.new(41.75, 5.2, -55) * CFrame.Angles(0, math.rad(90), 0) },
	{ WeaponId = "SHOTGUN", CFrame = CFrame.new(-74, 5.2, 41.75) },
	{ WeaponId = "AK47", CFrame = CFrame.new(-42, 5.2, -41.75) * CFrame.Angles(0, math.rad(180), 0) },
	{ WeaponId = "HK33", CFrame = CFrame.new(-91.75, 5.2, -98) * CFrame.Angles(0, math.rad(-90), 0) },
	{ WeaponId = "SKS", CFrame = CFrame.new(55, 5.2, -41.75) * CFrame.Angles(0, math.rad(180), 0) },
	{ WeaponId = "HONEY_BADGER", CFrame = CFrame.new(41.75, 5.2, 59) * CFrame.Angles(0, math.rad(90), 0) },
	{ WeaponId = "BARRETT50", CFrame = CFrame.new(104.75, 12.2, 91) * CFrame.Angles(0, math.rad(90), 0) },
}

local function findWallBuySpec(weaponId: string): (number, number)
	for _, spec in GameConfig.WallBuys do
		if spec.WeaponId == weaponId then
			return spec.Cost, spec.AmmoCost
		end
	end
	return 1000, 500
end

function WallBuyManager.ClearWallBuys(): ()
	wallBuysFolder:ClearAllChildren()
end

function WallBuyManager.SpawnWallBuys(): ()
	WallBuyManager.ClearWallBuys()

	for _, placement in WallBuyPlacements do
		local stats = WeaponConfig.GetById(placement.WeaponId)
		if stats ~= nil then
			local cost, ammoCost = findWallBuySpec(stats.Id)

			local station = Instance.new("Model")
			station.Name = "WallBuy_" .. stats.Id
			station.Parent = wallBuysFolder

			-- Panneau mural sombre avec cadre ambre lumineux façon craie CoD Zombies
			local board = Instance.new("Part")
			board.Name = "Board"
			board.Size = Vector3.new(4.8, 2.5, 0.25)
			board.Color = Color3.fromRGB(20, 23, 28)
			board.Material = Enum.Material.Metal
			board.Anchored = true
			board.CanCollide = false
			board.CanQuery = false
			board.CanTouch = false
			board.CFrame = placement.CFrame
			board.Parent = station

			local trim = Instance.new("Part")
			trim.Name = "ChalkGlow"
			trim.Size = Vector3.new(5.05, 2.75, 0.14)
			trim.Color = Color3.fromRGB(240, 138, 44)
			trim.Material = Enum.Material.Neon
			trim.Anchored = true
			trim.CanCollide = false
			trim.CanQuery = false
			trim.CanTouch = false
			trim.CFrame = placement.CFrame * CFrame.new(0, 0, 0.08)
			trim.Parent = station

			-- Modèle 3D détaillé de l'arme monté sur le mur (le client remplace par le MeshPart .glb local)
			local builtWeapon = WeaponModelBuilder.Build(stats, false)
			builtWeapon.Container:SetAttribute("IsWorldWeapon", true)
			builtWeapon.Container:SetAttribute("IsWallBuyWeapon", true)
			builtWeapon.Container:SetAttribute("WeaponId", stats.Id)
			builtWeapon.Root:SetAttribute("WeaponAnchor", true)
			builtWeapon.Root:SetAttribute("WeaponId", stats.Id)
			builtWeapon.Root:SetAttribute("SkinId", "DEFAULT")
			builtWeapon.Container.Parent = station
			local weaponBoardCF = placement.CFrame * CFrame.new(0, 0.05, -0.35) * CFrame.Angles(0, math.rad(90), 0)
			WeaponModelBuilder.ApplyTransform(builtWeapon, weaponBoardCF, 0, 0)

			-- Panneau flottant unifié FLOKO WAR
			local billboard = Instance.new("BillboardGui")
			billboard.Name = "PriceTag"
			billboard.Size = UDim2.fromOffset(186, 54)
			billboard.StudsOffset = Vector3.new(0, 2.1, 0)
			billboard.AlwaysOnTop = false
			billboard.MaxDistance = 46
			billboard.Adornee = board
			billboard.Parent = station

			local bg = Instance.new("Frame")
			bg.Size = UDim2.fromScale(1, 1)
			bg.BackgroundColor3 = Color3.fromRGB(20, 23, 28)
			bg.BackgroundTransparency = 0.14
			bg.BorderSizePixel = 0
			bg.Parent = billboard

			local grad = Instance.new("UIGradient")
			grad.Rotation = 90
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(195, 202, 212)),
			})
			grad.Parent = bg

			local stroke = Instance.new("UIStroke")
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Thickness = 1
			stroke.Color = Color3.fromRGB(255, 255, 255)
			stroke.Transparency = 0.84
			stroke.Parent = bg

			local topBar = Instance.new("Frame")
			topBar.Size = UDim2.new(1, 0, 0, 3)
			topBar.BackgroundColor3 = Color3.fromRGB(240, 138, 44)
			topBar.BorderSizePixel = 0
			topBar.Parent = bg

			local titleLbl = Instance.new("TextLabel")
			titleLbl.Position = UDim2.fromOffset(6, 6)
			titleLbl.Size = UDim2.new(1, -12, 0, 20)
			titleLbl.BackgroundTransparency = 1
			titleLbl.Font = Enum.Font.Oswald
			titleLbl.TextSize = 18
			titleLbl.TextColor3 = Color3.fromRGB(246, 246, 244)
			titleLbl.Text = string.upper(stats.DisplayName)
			titleLbl.Parent = bg

			local priceLbl = Instance.new("TextLabel")
			priceLbl.Position = UDim2.fromOffset(6, 28)
			priceLbl.Size = UDim2.new(1, -12, 0, 20)
			priceLbl.BackgroundTransparency = 1
			priceLbl.Font = Enum.Font.BuilderSansBold
			priceLbl.TextSize = 13
			priceLbl.TextColor3 = Color3.fromRGB(250, 204, 72)
			priceLbl.Text = string.format("%d $  •  MUN %d $", cost, ammoCost)
			priceLbl.Parent = bg

			-- Interaction [E] native via ProximityPrompt
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "BuyPrompt"
			prompt.ActionText = string.upper(stats.DisplayName)
			prompt.ObjectText = string.format("%d $  (MUN %d $)", cost, ammoCost)
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.Parent = board

			prompt.Triggered:Connect(function(player: Player)
				if MatchRegistry.Mode ~= "ZOMBIES" or MatchRegistry.Phase ~= "InProgress" then
					return
				end
				MatchRegistry.RequestWallBuy(player, stats.Id, cost, ammoCost)
			end)
		end
	end
end

return WallBuyManager
