-- SoraPiece.lua
-- Abyss Shadows universal farming panel.
-- Usage:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/abyss_shadows/SoraPiece/main/SoraPiece.lua"))()
-- Replace the URL with your hosted raw file location if you publish this script.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local rootPart = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("RootPart")
local humanoid = character:FindFirstChildOfClass("Humanoid")

local settings = {
    autoFarm = true,
    autoBoss = true,
    autoGems = true,
    autoChests = true,
    autoBounty = true,
    scanInterval = 3,
    actionDelayBase = 0.45,
    actionDelayJitter = 0.22,
    useMoveTo = true,
    antiBanMode = true,
    maxCacheTargets = 160,
    debug = false,
}

local cache = {
    lastScan = 0,
    remotes = {
        attack = nil,
        interact = nil,
        bounty = nil,
    },
    targets = {
        enemies = {},
        bosses = {},
        gems = {},
        chests = {},
        bounty = {},
    },
}

local keywords = {
    attack = {"attack", "atk", "hit", "damage", "combat", "fight", "skill", "strike", "shoot", "slash", "punch"},
    interact = {"interact", "collect", "pickup", "pick", "open", "claim", "use", "activate", "touch", "press", "grab"},
    bounty = {"bounty", "quest", "mission", "task", "objective", "job", "assign", "reward"},
    enemy = {"enemy", "enemies", "monster", "monsters", "mob", "mobs", "npc", "npcs", "creep", "bandit", "guard", "soldier", "agent"},
    boss = {"boss", "bosses", "raid", "elite", "champion", "king", "queen", "guardian", "overlord", "hero", "master"},
    gem = {"gem", "gems", "crystal", "crystals", "orb", "stone", "collectible", "token", "coin", "star", "ruby", "sapphire", "emerald"},
    chest = {"chest", "chests", "crate", "box", "treasure", "cache", "locker", "gift", "reward", "vault"},
}

local function safeCall(fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok and settings.debug then
        warn("[SoraPiece] safeCall error:", result)
    end
    return ok, result
end

local function refreshCharacter()
    character = player.Character or player.CharacterAdded:Wait()
    rootPart = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("RootPart")
    humanoid = character:FindFirstChildOfClass("Humanoid")
end

refreshCharacter()
player.CharacterAdded:Connect(refreshCharacter)

local function normalize(text)
    return string.lower(tostring(text or ""))
end

local function hasKeyword(name, list)
    local text = normalize(name)
    for _, keyword in ipairs(list) do
        if string.find(text, keyword, 1, true) then
            return true
        end
    end
    return false
end

local function getPrimaryPart(obj)
    if obj:IsA("BasePart") then
        return obj
    end
    if obj:IsA("Model") then
        if obj.PrimaryPart and obj.PrimaryPart:IsA("BasePart") then
            return obj.PrimaryPart
        end
        local humanoidRoot = obj:FindFirstChild("HumanoidRootPart")
        if humanoidRoot then
            return humanoidRoot
        end
        local torso = obj:FindFirstChild("Torso") or obj:FindFirstChild("UpperTorso") or obj:FindFirstChild("LowerTorso")
        if torso then
            return torso
        end
        for _, descendant in ipairs(obj:GetDescendants()) do
            if descendant:IsA("BasePart") then
                return descendant
            end
        end
    end
    return nil
end

local function isValidTarget(obj)
    if not obj or obj:IsDescendantOf(player.Character) then
        return false
    end
    if obj:IsA("BasePart") then
        return true
    end
    if obj:IsA("Model") then
        if obj:FindFirstChildOfClass("Humanoid") then
            return true
        end
        if getPrimaryPart(obj) then
            return true
        end
    end
    return false
end

local function findRemote(root, names)
    for _, obj in ipairs(root:GetDescendants()) do
        if (obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction")) and hasKeyword(obj.Name, names) then
            return obj
        end
    end
    return nil
end

local function scanRemotes()
    cache.remotes.attack = findRemote(ReplicatedStorage, keywords.attack) or findRemote(Workspace, keywords.attack)
    cache.remotes.interact = findRemote(ReplicatedStorage, keywords.interact) or findRemote(Workspace, keywords.interact)
    cache.remotes.bounty = findRemote(ReplicatedStorage, keywords.bounty) or findRemote(Workspace, keywords.bounty)
end

local function addTarget(list, obj)
    if #list >= settings.maxCacheTargets then
        return
    end
    if isValidTarget(obj) and not table.find(list, obj) then
        list[#list + 1] = obj
    end
end

local function scanTargets()
    cache.targets.enemies = {}
    cache.targets.bosses = {}
    cache.targets.gems = {}
    cache.targets.chests = {}
    cache.targets.bounty = {}

    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsDescendantOf(player.Character) then
            continue
        end

        if isValidTarget(obj) then
            local name = normalize(obj.Name)
            if obj:IsA("Model") and obj:FindFirstChildOfClass("Humanoid") then
                if hasKeyword(name, keywords.boss) then
                    addTarget(cache.targets.bosses, obj)
                else
                    addTarget(cache.targets.enemies, obj)
                end
            elseif obj:IsA("BasePart") or obj:IsA("Model") then
                if hasKeyword(name, keywords.gem) then
                    addTarget(cache.targets.gems, obj)
                elseif hasKeyword(name, keywords.chest) then
                    addTarget(cache.targets.chests, obj)
                elseif hasKeyword(name, keywords.bounty) then
                    addTarget(cache.targets.bounty, obj)
                elseif obj:FindFirstChildOfClass("ClickDetector") or obj:FindFirstChild("TouchTransmitter") then
                    if hasKeyword(name, keywords.chest) then
                        addTarget(cache.targets.chests, obj)
                    else
                        addTarget(cache.targets.bounty, obj)
                    end
                end
            end
        end
    end

    if #cache.targets.enemies == 0 then
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("Model") and obj:FindFirstChildOfClass("Humanoid") and not obj:IsDescendantOf(player.Character) then
                addTarget(cache.targets.enemies, obj)
            end
        end
    end
end

local function scanWorld()
    scanRemotes()
    scanTargets()
    if settings.debug then
        print("[SoraPiece] attackRemote:", cache.remotes.attack)
        print("[SoraPiece] interactRemote:", cache.remotes.interact)
        print("[SoraPiece] bountyRemote:", cache.remotes.bounty)
        print("[SoraPiece] enemies cached:", #cache.targets.enemies)
        print("[SoraPiece] bosses cached:", #cache.targets.bosses)
        print("[SoraPiece] gems cached:", #cache.targets.gems)
        print("[SoraPiece] chests cached:", #cache.targets.chests)
        print("[SoraPiece] bounty cached:", #cache.targets.bounty)
    end
end

local function getNearest(list)
    if not list or #list == 0 or not rootPart then
        return nil
    end

    local bestTarget
    local bestDistance = math.huge

    for _, obj in ipairs(list) do
        local part = getPrimaryPart(obj)
        if part and part.Position then
            local distance = (rootPart.Position - part.Position).Magnitude
            if distance < bestDistance then
                bestDistance = distance
                bestTarget = obj
            end
        end
    end

    return bestTarget
end

local function moveTo(position)
    if not position or not rootPart then
        return
    end

    if settings.useMoveTo and humanoid and humanoid.Health > 0 then
        safeCall(function()
            humanoid:MoveTo(position + Vector3.new(0, 3, 0))
        end)
    else
        safeCall(function()
            rootPart.CFrame = CFrame.new(position + Vector3.new(0, 3, 0))
        end)
    end
end

local function actionDelay()
    if settings.antiBanMode then
        return settings.actionDelayBase + math.random() * settings.actionDelayJitter
    end
    return settings.actionDelayBase
end

local function fireRemote(remote, target)
    if not remote then
        return false
    end
    return safeCall(function()
        if remote:IsA("RemoteEvent") then
            remote:FireServer(target)
        else
            remote:InvokeServer(target)
        end
    end)
end

local function interact(obj)
    if not obj then
        return false
    end
    local part = getPrimaryPart(obj)
    if part then
        moveTo(part.Position)
        task.wait(0.1)
    end
    if cache.remotes.interact then
        fireRemote(cache.remotes.interact, obj)
        return true
    end
    return part ~= nil
end

local function attack(obj)
    if not obj then
        return false
    end
    local part = getPrimaryPart(obj)
    if part then
        moveTo(part.Position)
        task.wait(0.1)
    end
    if cache.remotes.attack then
        fireRemote(cache.remotes.attack, obj)
        return true
    end
    return part ~= nil
end

local function claimBounty()
    if cache.remotes.bounty then
        fireRemote(cache.remotes.bounty)
        return true
    end
    local target = getNearest(cache.targets.bounty)
    if target then
        return interact(target)
    end
    return false
end

local function collectGem()
    local target = getNearest(cache.targets.gems)
    if target then
        return interact(target)
    end
    return false
end

local function openChest()
    local target = getNearest(cache.targets.chests)
    if target then
        return interact(target)
    end
    return false
end

local function farmEnemy()
    local target = getNearest(cache.targets.enemies)
    if target then
        return attack(target)
    end
    return false
end

local function farmBoss()
    local target = getNearest(cache.targets.bosses)
    if target then
        return attack(target)
    end
    return false
end

local function createLabel(parent, text, position, size, textSize)
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Position = position
    label.Size = size
    label.Font = Enum.Font.GothamBold
    label.TextSize = textSize or 14
    label.TextColor3 = Color3.fromRGB(235, 235, 255)
    label.Text = text
    label.TextWrapped = true
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = parent
    return label
end

local function createButton(parent, text, position, callback)
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(0, 180, 0, 34)
    button.Position = position
    button.BackgroundColor3 = Color3.fromRGB(60, 70, 120)
    button.BorderSizePixel = 0
    button.TextColor3 = Color3.fromRGB(245, 245, 255)
    button.Font = Enum.Font.GothamSemibold
    button.TextSize = 14
    button.Text = text
    button.AutoButtonColor = true
    button.Parent = parent
    button.MouseButton1Click:Connect(callback)
    button.MouseEnter:Connect(function()
        button.BackgroundColor3 = Color3.fromRGB(115, 140, 255)
    end)
    button.MouseLeave:Connect(function()
        button.BackgroundColor3 = Color3.fromRGB(60, 70, 120)
    end)
    return button
end

local function buildGui()
    local playerGui = player:WaitForChild("PlayerGui")
    local existing = playerGui:FindFirstChild("SoraPieceGui")
    if existing then
        existing:Destroy()
    end

    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "SoraPieceGui"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = true
    screenGui.Parent = playerGui

    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 400, 0, 340)
    frame.Position = UDim2.new(0, 10, 0, 10)
    frame.BackgroundColor3 = Color3.fromRGB(18, 20, 34)
    frame.BorderSizePixel = 0
    frame.Parent = screenGui

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -24, 0, 38)
    title.Position = UDim2.new(0, 12, 0, 12)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 20
    title.TextColor3 = Color3.fromRGB(214, 134, 255)
    title.Text = "Sora Piece | Abyss Shadows"
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = frame

    createLabel(frame, "Universal auto-farm for NPCs, bosses, gems, chests, and bounty.", UDim2.new(0, 12, 0, 52), UDim2.new(1, -24, 0, 24), 13)

    local buttons = {}
    buttons.autoFarm = createButton(frame, "Auto Farm: ON", UDim2.new(0, 12, 0, 90), function()
        settings.autoFarm = not settings.autoFarm
        buttons.autoFarm.Text = "Auto Farm: " .. (settings.autoFarm and "ON" or "OFF")
    end)
    buttons.autoBoss = createButton(frame, "Auto Boss: ON", UDim2.new(0, 208, 0, 90), function()
        settings.autoBoss = not settings.autoBoss
        buttons.autoBoss.Text = "Auto Boss: " .. (settings.autoBoss and "ON" or "OFF")
    end)
    buttons.autoGems = createButton(frame, "Auto Gems: ON", UDim2.new(0, 12, 0, 138), function()
        settings.autoGems = not settings.autoGems
        buttons.autoGems.Text = "Auto Gems: " .. (settings.autoGems and "ON" or "OFF")
    end)
    buttons.autoChests = createButton(frame, "Auto Chests: ON", UDim2.new(0, 208, 0, 138), function()
        settings.autoChests = not settings.autoChests
        buttons.autoChests.Text = "Auto Chests: " .. (settings.autoChests and "ON" or "OFF")
    end)
    buttons.autoBounty = createButton(frame, "Auto Bounty: ON", UDim2.new(0, 12, 0, 186), function()
        settings.autoBounty = not settings.autoBounty
        buttons.autoBounty.Text = "Auto Bounty: " .. (settings.autoBounty and "ON" or "OFF")
    end)
    buttons.refresh = createButton(frame, "Refresh Scan", UDim2.new(0, 208, 0, 186), function()
        scanWorld()
        setStatus("World scan refreshed.")
    end)

    local statusLabel = createLabel(frame, "Status: ready.", UDim2.new(0, 12, 0, 248), UDim2.new(1, -24, 0, 24), 14)
    statusLabel.TextColor3 = Color3.fromRGB(180, 190, 255)

    local info = createLabel(frame, "Remotes: attack/interact/bounty detected automatically.", UDim2.new(0, 12, 0, 276), UDim2.new(1, -24, 0, 20), 12)
    info.TextColor3 = Color3.fromRGB(165, 185, 255)

    local credit = createLabel(frame, "Made by Abyss Shadows | Sora Piece", UDim2.new(0, 12, 0, 304), UDim2.new(1, -24, 0, 22), 12)
    credit.TextColor3 = Color3.fromRGB(160, 175, 255)

    return {
        screenGui = screenGui,
        statusLabel = statusLabel,
        buttons = buttons,
    }
end

local gui = buildGui()

local function setStatus(text)
    if gui and gui.statusLabel then
        gui.statusLabel.Text = text
    end
end

local function updateGui()
    if not gui or not gui.buttons then
        return
    end
    gui.buttons.autoFarm.Text = "Auto Farm: " .. (settings.autoFarm and "ON" or "OFF")
    gui.buttons.autoBoss.Text = "Auto Boss: " .. (settings.autoBoss and "ON" or "OFF")
    gui.buttons.autoGems.Text = "Auto Gems: " .. (settings.autoGems and "ON" or "OFF")
    gui.buttons.autoChests.Text = "Auto Chests: " .. (settings.autoChests and "ON" or "OFF")
    gui.buttons.autoBounty.Text = "Auto Bounty: " .. (settings.autoBounty and "ON" or "OFF")
end

math.randomseed(tick())
scanWorld()
setStatus("Sora Piece loaded.")
updateGui()

task.spawn(function()
    while true do
        if not rootPart or not rootPart.Parent then
            refreshCharacter()
        end
        if tick() - cache.lastScan > settings.scanInterval then
            scanWorld()
            cache.lastScan = tick()
            setStatus("World scan complete.")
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
        updateGui()
        task.wait(actionDelay())
    end
end)

print("[SoraPiece] Abyss Shadows universal farming panel loaded.")
