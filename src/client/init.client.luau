local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

print(string.format("[%s v%s] Client initialisé !", Config.GameName, Config.Version))
