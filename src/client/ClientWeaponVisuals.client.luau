--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)

WeaponModelBuilder.PreloadAll()

local upgradedAnchors: { [BasePart]: boolean } = {}

local function upgradeWorldWeapon(anchor: BasePart): ()
	if upgradedAnchors[anchor] then
		return
	end

	local container = anchor.Parent
	if container == nil or not container:IsA("Model") then
		return
	end

	local weaponIdAttr = anchor:GetAttribute("WeaponId") or container:GetAttribute("WeaponId")
	if typeof(weaponIdAttr) ~= "string" then
		return
	end

	local stats = WeaponConfig.GetById(weaponIdAttr)
	if stats == nil then
		return
	end

	upgradedAnchors[anchor] = true

	task.spawn(function()
		WeaponModelBuilder.PreloadWeapon(stats.Id, true)
		local deadline = os.clock() + 30.0
		while os.clock() < deadline do
			if anchor.Parent == nil or container.Parent == nil then
				return
			end
			if WeaponModelBuilder.IsModelReady(stats.Id) then
				break
			end
			if WeaponModelBuilder.IsModelFailed(stats.Id) then
				return
			end
			task.wait(0.08)
		end

		if anchor.Parent == nil or container.Parent == nil then
			return
		end
		if not WeaponModelBuilder.IsModelReady(stats.Id) then
			return
		end

		local skinAttr = anchor:GetAttribute("SkinId") or container:GetAttribute("SkinId")
		local skinId = if typeof(skinAttr) == "string" then skinAttr else "DEFAULT"

		-- Masquer les pièces de repli générées par le serveur
		for _, desc in container:GetDescendants() do
			if desc:IsA("BasePart") and desc ~= anchor and desc.Name ~= "VM_Muzzle" then
				desc.LocalTransparencyModifier = 1
			end
		end

		local built = WeaponModelBuilder.Build(stats, false, skinId)
		built.Container.Name = "ClientMesh_" .. stats.Id
		local rootCF = anchor.CFrame
		local isStatic = anchor.Anchored

		for _, entry in built.Parts do
			if entry.Role ~= "Root" and entry.Role ~= "Muzzle" then
				local part = entry.Part
				part.Anchored = isStatic
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.Massless = true
				part.CFrame = rootCF * entry.LocalOffset
				if not isStatic then
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = anchor
					weld.Part1 = part
					weld.Parent = part
				end
			else
				entry.Part:Destroy()
			end
		end

		built.Container.Parent = container
	end)
end

local function scanInstance(inst: Instance): ()
	if inst:IsA("BasePart") and inst:GetAttribute("WeaponAnchor") == true then
		upgradeWorldWeapon(inst)
	end
end

local function watchFolder(folder: Instance): ()
	for _, desc in folder:GetDescendants() do
		scanInstance(desc)
	end
	folder.DescendantAdded:Connect(scanInstance)
end

local function bindWorldFolder(folderName: string): ()
	local existing = Workspace:FindFirstChild(folderName)
	if existing ~= nil then
		watchFolder(existing)
	end
	Workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == folderName then
			watchFolder(child)
		end
	end)
end

bindWorldFolder("Bots")
bindWorldFolder("WallBuys")
