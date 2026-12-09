local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

print(string.format("[%s v%s] Serveur démarré avec succès !", Config.GameName, Config.Version))

Players.PlayerAdded:Connect(function(player)
	print(string.format("[Serveur] %s a rejoint la partie.", player.Name))
end)
