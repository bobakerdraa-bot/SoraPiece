-- AutoFarmTemplate.lua
-- Stronger generic auto-farm template.
-- This script uses safer movement, randomized timing, and detection caching.
-- It still cannot guarantee perfect anti-ban or support for every Roblox game.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local rootPart = character:WaitForChild("HumanoidRootPart")
local humanoid = character:FindFirstChildOfClass("Humanoid")

local settings = {
    autoFarm = true,
    autoBoss = true,
    autoGems = true,
    autoChests = true,
    autoBounty = true,
    scanInterval = 2.5,
    minActionDelay = 0.35,
    maxActionDelay = 0.55,
    antiBanMode = true,
    useMovement = true,
    maxScanResults = 20,
}

local cache = {
    lastScan = 0,
    objects = {},
    remotes = {},
}

local function safeCall(fn, ...)
    local ok, res = pcall(fn, ...)
    return ok, res
end

local function refreshCharacter()
    character = player.Character or player.CharacterAdded:Wait()
    rootPart = character:FindFirstChild("HumanoidRootPart")
    humanoid = character:FindFirstChildOfClass("Humanoid")
end

local function normalizeName(value)
    return string.lower(tostring(value or ""))
end

local function containsKeyword(value, keywords)
    local text = normalizeName(value)
    for _, keyword in ipairs(keywords) do
        if string.find(text, normalizeName(keyword), 1, true) then
            return true
        end
    end
    return false
end

local function getPrimaryPart(object)
    if object:IsA("BasePart") then
        return object
    end
    if object:IsA("Model") then
        return object.PrimaryPart
            or object:FindFirstChild("HumanoidRootPart")
            or object:FindFirstChild("Torso")
            or object:FindFirstChild("UpperTorso")
            or object:FindFirstChild("LowerTorso")
            or object:FindFirstChildWhichIsA("BasePart")
    end
    return nil
end

local function findGroupByKeywords(root, keywords)
    for _, obj in ipairs(root:GetDescendants()) do
        if (obj:IsA("Folder") or obj:IsA("Model")) and containsKeyword(obj.Name, keywords) then
            if getPrimaryPart(obj) then
                return obj
            end
        end
    end
    return nil
end

local function findRemoteByKeywords(root, keywords)
    for _, obj in ipairs(root:GetDescendants()) do
        if (obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction")) and containsKeyword(obj.Name, keywords) then
            return obj
        end
    end
    return nil
end

local function isValidTarget(candidate)
    if not candidate then
        return false
    end
    if candidate:IsA("BasePart") then
        return true
    end
    if candidate:IsA("Model") then
        return getPrimaryPart(candidate) ~= nil
    end
    return false
end

local function getNearestTarget(root)
    if not root then
        return nil
    end

    local bestTarget = nil
    local bestDistance = math.huge
    local count = 0

    for _, item in ipairs(root:GetDescendants()) do
        if count >= settings.maxScanResults then
            break
        end

        if isValidTarget(item) then
            local part = getPrimaryPart(item)
            if part then
                local distance = (rootPart.Position - part.Position).Magnitude
                if distance < bestDistance then
                    bestDistance = distance
                    bestTarget = item
                end
                count = count + 1
            end
        end
    end

    return bestTarget
end

local function scanWorld()
    cache.objects.enemies = findGroupByKeywords(Workspace, {"enemy", "enemies", "monster", "monsters", "mob", "npcs", "npc"})
    cache.objects.bosses = findGroupByKeywords(Workspace, {"boss", "bosses", "raid", "elite", "champion"})
    cache.objects.gems = findGroupByKeywords(Workspace, {"gem", "gems", "crystal", "crystals", "collectible", "token", "orb"})
    cache.objects.chests = findGroupByKeywords(Workspace, {"chest", "chests", "crate", "box", "treasure", "reward"})
    cache.objects.bounty = findGroupByKeywords(Workspace, {"bounty", "quest", "mission", "task", "objective"})

    cache.remotes.attack = findRemoteByKeywords(ReplicatedStorage, {"attack", "hit", "damage", "combat", "fight"})
        or findRemoteByKeywords(Workspace, {"attack", "hit", "damage", "combat", "fight"})

    cache.remotes.interact = findRemoteByKeywords(ReplicatedStorage, {"interact", "use", "collect", "pickup", "open", "claim"})
        or findRemoteByKeywords(Workspace, {"interact", "use", "collect", "pickup", "open", "claim"})

    cache.remotes.bounty = findRemoteByKeywords(ReplicatedStorage, {"bounty", "quest", "mission", "collect", "claim"})
        or findRemoteByKeywords(Workspace, {"bounty", "quest", "mission", "collect", "claim"})
end

local function moveToPosition(position)
    if settings.useMovement and humanoid and humanoid.Health > 0 then
        safeCall(function()
            humanoid:MoveTo(position + Vector3.new(0, 3, 0))
        end)
    else
        teleportTo(position)
    end
end

local function randomDelay()
    if settings.antiBanMode then
        local jitter = math.random() * 0.15
        return settings.minActionDelay + jitter
    end
    return settings.minActionDelay
end

local function doRemoteAction(remote, target)
    if not remote then
        return false
    end
    safeCall(function()
        if remote:IsA("RemoteEvent") then
            remote:FireServer(target)
        else
            remote:InvokeServer(target)
        end
    end)
    return true
end

local function interactWith(target)
    if not isValidTarget(target) then
        return false
    end

    local part = getPrimaryPart(target)
    if part then
        moveToPosition(part.Position)
        task.wait(0.1)
    end

    if doRemoteAction(cache.remotes.interact, target) then
        return true
    end

    return part ~= nil
end

local function attackTarget(target)
    if not isValidTarget(target) then
        return false
    end

    local part = getPrimaryPart(target)
    if part then
        moveToPosition(part.Position)
        task.wait(0.1)
    end

    if doRemoteAction(cache.remotes.attack, target) then
        return true
    end

    return part ~= nil
end

local function claimBounty()
    if cache.remotes.bounty then
        doRemoteAction(cache.remotes.bounty)
        return true
    end

    local target = getNearestTarget(cache.objects.bounty)
    if target then
        return interactWith(target)
    end
    return false
end

local function collectGem()
    local target = getNearestTarget(cache.objects.gems)
    if target then
        return interactWith(target)
    end
    return false
end

local function openChest()
    local target = getNearestTarget(cache.objects.chests)
    if target then
        return interactWith(target)
    end
    return false
end

local function farmEnemy()
    local target = getNearestTarget(cache.objects.enemies)
    if target then
        return attackTarget(target)
    end
    return false
end

local function farmBoss()
    local target = getNearestTarget(cache.objects.bosses)
    if target then
        return attackTarget(target)
    end
    return false
end

math.randomseed(tick())
scanWorld()

player.CharacterAdded:Connect(function()
    refreshCharacter()
    task.wait(0.25)
    scanWorld()
end)

RunService.Heartbeat:Connect(function(step)
    if not rootPart or not rootPart.Parent then
        refreshCharacter()
    end

    local currentTime = tick()
    if currentTime - cache.lastScan > settings.scanInterval then
        scanWorld()
        cache.lastScan = currentTime
    end

    if settings.autoFarm then
        farmEnemy()
    end
    if settings.autoBoss then
        farmBoss()
    end
    if settings.autoGems then
        collectGem()
    end
    if settings.autoChests then
        openChest()
    end
    if settings.autoBounty then
        claimBounty()
    end

    task.wait(randomDelay())
end)

local function setAutoFarm(state)
    settings.autoFarm = state
    print("Auto Farm:", state)
end

local function setAutoBoss(state)
    settings.autoBoss = state
    print("Auto Boss:", state)
end

local function setAutoGems(state)
    settings.autoGems = state
    print("Auto Gems:", state)
end

local function setAutoChests(state)
    settings.autoChests = state
    print("Auto Chests:", state)
end

local function setAutoBounty(state)
    settings.autoBounty = state
    print("Auto Bounty:", state)
end

setAutoFarm(true)
setAutoBoss(true)
setAutoGems(true)
setAutoChests(true)
setAutoBounty(true)

print("AutoFarmTemplate loaded. This version uses safer movement and randomized timing. Still tune for your game.")
