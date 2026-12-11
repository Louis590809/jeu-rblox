-- Colle ce script dans la Command Bar de Roblox Studio (View > Command Bar)
-- après avoir importé les .glb de assets/weapons/ dans Workspace via "Import 3D".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WEAPON_IDS = {
	"M4A1",
	"AK47",
	"HK33",
	"HONEY_BADGER",
	"SKS",
	"MAC10",
	"STERLING",
	"BARRETT50",
	"SHOTGUN",
	"G34",
	"KARAMBIT",
}

local VALID_SLOTS = {
	Primary = true,
	Accent = true,
	Steel = true,
	Tritium = true,
	Glass = true,
}

local VALID_ROLES = {
	Body = true,
	Bolt = true,
	Magazine = true,
	IronSight = true,
	Attachment = true,
}

local function findWeaponId(modelName: string): string?
	local upper = string.upper(modelName)
	for _, id in ipairs(WEAPON_IDS) do
		if upper == id or string.find(upper, id, 1, true) ~= nil then
			return id
		end
	end
	return nil
end

local function parseTagsFromName(partName: string): (string, string)
	-- Format généré dans assets/weapons/*.glb : <PartName>_<SkinSlot>_<Role>
	local tokens = string.split(partName, "_")
	local slot = "Primary"
	local role = "Body"

	for i = #tokens, 1, -1 do
		local tok = tokens[i]
		if VALID_ROLES[tok] then
			role = tok
		elseif VALID_SLOTS[tok] then
			slot = tok
		end
	end

	-- Heuristique de secours si le nom a été tronqué par Studio
	local lower = string.lower(partName)
	if role == "Body" then
		if string.find(lower, "mag") then
			role = "Magazine"
		elseif string.find(lower, "bolt") or string.find(lower, "slide") or string.find(lower, "charging") or string.find(lower, "forend") then
			role = "Bolt"
		elseif string.find(lower, "sight") or string.find(lower, "carryhandle") then
			role = "IronSight"
		end
	end

	return slot, role
end

local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
if folder == nil then
	folder = Instance.new("Folder")
	folder.Name = "WeaponModels"
	folder.Parent = ReplicatedStorage
end

local configuredCount = 0

for _, child in ipairs(Workspace:GetChildren()) do
	if child:IsA("Model") then
		local weaponId = findWeaponId(child.Name)
		if weaponId ~= nil then
			local existing = folder:FindFirstChild(weaponId)
			if existing ~= nil then
				existing:Destroy()
			end

			-- Recentrer le pivot sur l'origine géométrique calibrée (X=0, Y=0, Z=0 par rapport au modèle)
			local minX, minY, minZ = math.huge, math.huge, math.huge
			local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
			local partCount = 0
			for _, desc in ipairs(child:GetDescendants()) do
				if desc:IsA("BasePart") then
					partCount += 1
					desc.Anchored = true
					desc.CanCollide = false
					desc.CanQuery = false
					desc.CanTouch = false
					desc.CastShadow = false
					desc.Massless = true
					if desc:IsA("MeshPart") then
						desc.DoubleSided = true
					end

					local slot, role = parseTagsFromName(desc.Name)
					desc:SetAttribute("SkinSlot", slot)
					desc:SetAttribute("Role", role)

					local p = desc.Position
					minX = math.min(minX, p.X)
					minY = math.min(minY, p.Y)
					minZ = math.min(minZ, p.Z)
					maxX = math.max(maxX, p.X)
					maxY = math.max(maxY, p.Y)
					maxZ = math.max(maxZ, p.Z)
				end
			end

			if partCount > 0 then
				-- Si le modèle a été importé loin de (0,0,0), ramener son pivot au centre du modèle
				if math.abs((minX + maxX) * 0.5) > 2 or math.abs((minZ + maxZ) * 0.5) > 2 then
					child.WorldPivot = CFrame.new((minX + maxX) * 0.5, (minY + maxY) * 0.5, (minZ + maxZ) * 0.5)
				else
					child.WorldPivot = CFrame.new(0, 0, 0)
				end
			end

			child.Name = weaponId
			child.Parent = folder
			configuredCount += 1
			print(string.format("[SetupWeaponModels] %s configuré (%d pièces) -> ReplicatedStorage.WeaponModels.%s", weaponId, partCount, weaponId))
		end
	end
end

print(string.format("[SetupWeaponModels] Terminé : %d arme(s) prête(s) dans ReplicatedStorage.WeaponModels !", configuredCount))
