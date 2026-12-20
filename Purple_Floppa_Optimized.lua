-- Purple Floppa UI - optimized rewrite
-- Keeps the original toggles while avoiding repeated workspace:GetDescendants() scans.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local Rayfield
local ok, result = pcall(function()
    return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
end)
if not ok or not result then
    warn("[Purple Floppa UI] Rayfield failed to load: " .. tostring(result))
    return
end
Rayfield = result

local Window = Rayfield:CreateWindow({
    Name = "Purple Floppa UI",
    Icon = "cat",
    LoadingTitle = "Purple Floppa UI",
    LoadingSubtitle = "by forsakenis4",
    ShowText = "Purple Floppa UI",
    Theme = "Amethyst",
    ToggleUIKeybind = "K",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "PurpleFloppaUI",
        FileName = "FloppaAuto",
    },
})

local MainTab = Window:CreateTab("Main", "cat")
local FeaturesTab = Window:CreateTab("Features", "zap")
local CreditsTab = Window:CreateTab("Credits", "heart-handshake")

local enabled = false
local alive = true
local workerRunning = false

local options = {
    clickFloppa = true,
    collectMoney = true,
    autoPet = true,
    clickBaby = true,
    collectBabyMoney = true,
    collectSeeds = true,
    killEnemies = true,
    collectProfits = true,
    collectCrystals = true,
    collectGems = true,
}

-- Cache relevant instances once, then maintain it incrementally.
local cache = {
    moneyParts = {},
    enemyModels = {},
    seedParts = {},
    gemObjects = {},
    prompts = {},
    clickDetectors = {},
}

local enemyNames = {
    bandit = true, ["beach bum"] = true, skeleton = true, penguin = true,
    mobster = true, bingus = true, zombie = true, ["headless horseman"] = true,
    ["killer robot"] = true, quandale = true, dragon = true, spooky = true,
    raider = true, cultist = true,
}
local ignoredEnemyParents = {
    Unlocks = true,
    ["Cursed Altar"] = true,
    ["Floppa Shirts"] = true,
}
local gemNames = {
    gem = true, ruby = true, emerald = true, diamond = true,
    sapphire = true, crystal = true, topaz = true, amethyst = true,
}

local function add(set, instance)
    set[instance] = true
end

local function remove(set, instance)
    set[instance] = nil
end

local function indexInstance(instance)
    if instance:IsA("BasePart") and (instance.Name == "Money" or instance.Name == "Coin") then
        add(cache.moneyParts, instance)
    end
    if instance:IsA("Model") and enemyNames[instance.Name:lower()]
        and not (instance.Parent and ignoredEnemyParents[instance.Parent.Name]) then
        add(cache.enemyModels, instance)
    end
    if instance:IsA("BasePart") and instance.Name == "Seed" then
        add(cache.seedParts, instance)
    end
    if (instance:IsA("BasePart") or instance:IsA("MeshPart"))
        and gemNames[instance.Name:lower()] then
        add(cache.gemObjects, instance)
    end
    if instance:IsA("ProximityPrompt") then
        add(cache.prompts, instance)
    end
    if instance:IsA("ClickDetector") then
        add(cache.clickDetectors, instance)
    end
end

local function unindexInstance(instance)
    remove(cache.moneyParts, instance)
    remove(cache.enemyModels, instance)
    remove(cache.seedParts, instance)
    remove(cache.gemObjects, instance)
    remove(cache.prompts, instance)
    remove(cache.clickDetectors, instance)
end

for _, instance in ipairs(workspace:GetDescendants()) do
    indexInstance(instance)
end
workspace.DescendantAdded:Connect(indexInstance)
workspace.DescendantRemoving:Connect(unindexInstance)

local function getRoot()
    local character = player.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function safeTouch(root, part)
    if not root or not part or not part.Parent then return end
    pcall(function()
        firetouchinterest(root, part, 0)
        firetouchinterest(root, part, 1)
    end)
end

local function safeClick(detector)
    if detector and detector.Parent then
        pcall(fireclickdetector, detector)
    end
end

local function safePrompt(prompt)
    if prompt and prompt.Parent then
        pcall(fireproximityprompt, prompt)
    end
end

local function getMoneyValue()
    local stats = player:FindFirstChild("leaderstats")
    local value = stats and stats:FindFirstChild("Money")
    if value and value:IsA("ValueBase") then return value.Value end
    local fallback = player:FindFirstChild("Money")
    if fallback and fallback:IsA("ValueBase") then return fallback.Value end
    return nil
end

local function collectMoney()
    local root = getRoot()
    if not root then return end
    for part in pairs(cache.moneyParts) do
        if part.Parent then safeTouch(root, part) else remove(cache.moneyParts, part) end
    end
end

local function clickFloppa()
    local floppa = workspace:FindFirstChild("Floppa")
    local detector = floppa and floppa:FindFirstChildOfClass("ClickDetector")
    safeClick(detector)
end

local function clickBabyFloppa()
    local unlocks = workspace:FindFirstChild("Unlocks")
    if not unlocks then return end
    for _, item in ipairs(unlocks:GetChildren()) do
        if item.Name == "Baby Floppa" then
            safeClick(item:FindFirstChildOfClass("ClickDetector"))
        end
    end
end

local function withTemporaryPosition(target, callback)
    local root = getRoot()
    if not root or not target or not target.Parent then return end
    local original = root.CFrame
    local okCall, err = pcall(function()
        root.CFrame = target.CFrame * CFrame.new(0, 0, -2)
        task.wait(0.15)
        callback()
    end)
    if root.Parent then root.CFrame = original end
    if not okCall then warn("[Purple Floppa UI] action failed: " .. tostring(err)) end
end

local busy = {
    pet = false,
    seeds = false,
    crystals = false,
    profits = false,
}

local function runExclusive(key, callback)
    if busy[key] then return end
    busy[key] = true
    task.spawn(function()
        local okCall, err = pcall(callback)
        busy[key] = false
        if not okCall then warn("[Purple Floppa UI] " .. key .. ": " .. tostring(err)) end
    end)
end

local function autoPet()
    runExclusive("pet", function()
        local root = getRoot()
        local floppa = workspace:FindFirstChild("Floppa")
        local target = floppa and floppa:FindFirstChild("HumanoidRootPart")
        local prompt = target and target:FindFirstChildOfClass("ProximityPrompt")
        if not root or not target or not prompt then return end
        withTemporaryPosition(target, function() safePrompt(prompt) end)
    end)
end

local function collectSeeds()
    runExclusive("seeds", function()
        local root = getRoot()
        if not root then return end
        local original = root.CFrame
        for part in pairs(cache.seedParts) do
            if not enabled or not options.collectSeeds then break end
            if part.Parent then
                root.CFrame = part.CFrame * CFrame.new(0, 0, -2)
                task.wait(0.08)
                local prompt = part:FindFirstChildOfClass("ProximityPrompt")
                safePrompt(prompt)
                task.wait(0.08)
            else
                remove(cache.seedParts, part)
            end
        end
        if root.Parent then root.CFrame = original end
    end)
end

local function killEnemies()
    local root = getRoot()
    if not root then return end
    for model in pairs(cache.enemyModels) do
        if not model.Parent then
            remove(cache.enemyModels, model)
        else
            local enemyRoot = model:FindFirstChild("HumanoidRootPart")
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            if enemyRoot and humanoid and humanoid.Health > 0 then
                root.CFrame = enemyRoot.CFrame * CFrame.new(0, 0, -2)
                for _, part in ipairs(model:GetDescendants()) do
                    if part:IsA("BasePart") then safeTouch(root, part) end
                end
            end
        end
    end
end

local function collectProfits()
    runExclusive("profits", function()
        local root = getRoot()
        local company = workspace:FindFirstChild("Unlocks")
        local business = company and company:FindFirstChild("Floppa Inc")
        if not root or not business then return end
        for _, prompt in ipairs(business:GetDescendants()) do
            if prompt:IsA("ProximityPrompt") and prompt.ActionText == "Collect Profits" then
                withTemporaryPosition(prompt.Parent, function() safePrompt(prompt) end)
                break
            end
        end
    end)
end

local function collectCrystals()
    runExclusive("crystals", function()
        local root = getRoot()
        if not root then return end
        local original = root.CFrame
        for prompt in pairs(cache.prompts) do
            if not enabled or not options.collectCrystals then break end
            if prompt.Parent and prompt.ActionText == "Collect" and prompt.Parent.Name == "Crystal" then
                root.CFrame = prompt.Parent.CFrame * CFrame.new(0, 0, -2)
                task.wait(0.15)
                safePrompt(prompt)
                task.wait(0.1)
            end
        end
        if root.Parent then root.CFrame = original end
    end)
end

local function collectGems()
    local root = getRoot()
    if not root then return end
    for object in pairs(cache.gemObjects) do
        if object.Parent then
            safeTouch(root, object)
            safeClick(object:FindFirstChildOfClass("ClickDetector"))
            safePrompt(object:FindFirstChildOfClass("ProximityPrompt"))
        else
            remove(cache.gemObjects, object)
        end
    end
end

local statusLabel, moneyLabel

local function scheduler()
    if workerRunning then return end
    workerRunning = true
    task.spawn(function()
        local elapsed = {
            clickFloppa = 0, money = 0, pet = 0, baby = 0,
            seeds = 0, enemies = 0, profits = 0, crystals = 0, gems = 0,
        }
        local lastUi = 0

        while enabled and alive do
            local dt = task.wait(0.1)
            for key in pairs(elapsed) do elapsed[key] += dt end

            if options.clickFloppa and elapsed.clickFloppa >= 0.1 then
                elapsed.clickFloppa = 0
                clickFloppa()
            end

            if (options.collectMoney or options.collectBabyMoney) and elapsed.money >= 0.5 then
                elapsed.money = 0
                collectMoney()
            end

            if options.autoPet and elapsed.pet >= 5 then
                elapsed.pet = 0
                autoPet()
            end

            if options.clickBaby and elapsed.baby >= 0.1 then
                elapsed.baby = 0
                clickBabyFloppa()
            end

            if options.collectSeeds and elapsed.seeds >= 3 then
                elapsed.seeds = 0
                collectSeeds()
            end

            if options.killEnemies and elapsed.enemies >= 0.75 then
                elapsed.enemies = 0
                killEnemies()
            end

            if options.collectProfits and elapsed.profits >= 5 then
                elapsed.profits = 0
                collectProfits()
            end

            if options.collectCrystals and elapsed.crystals >= 3 then
                elapsed.crystals = 0
                collectCrystals()
            end

            if options.collectGems and elapsed.gems >= 0.75 then
                elapsed.gems = 0
                collectGems()
            end

            if os.clock() - lastUi >= 1 then
                lastUi = os.clock()
                local value = getMoneyValue()
                if moneyLabel and value ~= nil then
                    moneyLabel:Set("Money: $" .. tostring(value))
                end
            end
        end
        workerRunning = false
    end)
end

MainTab:CreateSection("Status")
statusLabel = MainTab:CreateLabel("Auto: OFF")
moneyLabel = MainTab:CreateLabel("Money: $0")
MainTab:CreateDivider()
MainTab:CreateSection("Master")
MainTab:CreateToggle({
    Name = "Enable Auto Farm",
    CurrentValue = false,
    Flag = "MasterEnabled",
    Callback = function(value)
        enabled = value
        statusLabel:Set(value and "Auto: ON" or "Auto: OFF")
        if value then scheduler() end
    end,
})

local function addToggle(tab, label, key)
    tab:CreateToggle({
        Name = label,
        CurrentValue = options[key],
        Flag = key,
        Callback = function(value) options[key] = value end,
    })
end

FeaturesTab:CreateSection("Basic")
addToggle(FeaturesTab, "Auto Click Floppa", "clickFloppa")
addToggle(FeaturesTab, "Auto Collect Money", "collectMoney")
addToggle(FeaturesTab, "Auto Pet Floppa", "autoPet")
FeaturesTab:CreateDivider()
FeaturesTab:CreateSection("Normal")
addToggle(FeaturesTab, "Auto Click Baby Floppa", "clickBaby")
addToggle(FeaturesTab, "Auto Collect Baby Money", "collectBabyMoney")
addToggle(FeaturesTab, "Auto Collect Seeds", "collectSeeds")
addToggle(FeaturesTab, "Auto Kill Enemies", "killEnemies")
FeaturesTab:CreateDivider()
FeaturesTab:CreateSection("Advanced")
addToggle(FeaturesTab, "Auto Collect Profits", "collectProfits")
addToggle(FeaturesTab, "Auto Collect Space Crystal", "collectCrystals")
addToggle(FeaturesTab, "Auto Collect Gems", "collectGems")

CreditsTab:CreateSection("Credits")
CreditsTab:CreateParagraph({
    Title = "Purple Floppa UI",
    Content = "Made by Purple UI by forsakenis4",
})
CreditsTab:CreateDivider()
CreditsTab:CreateParagraph({
    Title = "Rayfield",
    Content = "Interface: Rayfield Interface Suite by Sirius (docs.sirius.menu/rayfield)",
})
CreditsTab:CreateLabel("Icons: Lucide (lucide.dev), compiled by Latte Softworks", "sparkles")

Rayfield:LoadConfiguration()
print("Purple Floppa UI optimized rewrite loaded!")
