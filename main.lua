--[[
    ========================================================
    🛠️ DEVELOPER TEST TOOL (Roblox Studio LocalScript)
    ========================================================
    - ESP hộp chuẩn (8 góc OBB từ GetBoundingBox)
    - Skeleton ESP (R6 / R15)
    - Hiển thị Level (leaderstats.Level) + Đảo (Workspace.Islands)
    - Lọc Level 650 - 750
    - Aimbot 360° test camera (phím Q)
    - Menu Redz kéo thả, hỗ trợ mobile
    ========================================================
]]

local Players          = game:GetService("Players")
local Workspace        = game:GetService("Workspace")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Camera      = Workspace.CurrentCamera

-- ========================================================
-- CONFIG
-- ========================================================
local Config = {
    ESPEnabled      = true,
    BoxEnabled      = true,
    SkeletonEnabled = true,
    ShowLevel       = true,
    ShowIsland      = true,
    LevelFilter     = true,
    MinLevel        = 650,
    MaxLevel        = 750,

    ColorBox        = Color3.fromRGB(255, 60, 60),
    ColorAlly       = Color3.fromRGB(70, 255, 160),
    ColorSkeleton   = Color3.fromRGB(255, 255, 255),
    ColorText       = Color3.fromRGB(255, 255, 255),

    AimbotEnabled   = false,
    AimbotRange     = 2500,
    AimbotSmooth    = 0.2, -- 0 = snap, 1 = chậm
    AimbotKey       = Enum.KeyCode.Q,

    IslandsFolder   = "Islands",
}

-- ========================================================
-- OVERLAY
-- ========================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "DeveloperTestOverlay"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local ESPContainer = Instance.new("Frame")
ESPContainer.Size = UDim2.new(1, 0, 1, 0)
ESPContainer.BackgroundTransparency = 1
ESPContainer.Parent = ScreenGui

-- ========================================================
-- HELPERS
-- ========================================================
local function getChar(player)
    return player.Character
end

local function getRoot(player)
    local char = getChar(player)
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("UpperTorso")
        or char:FindFirstChild("Torso")
end

local function getLevel(player)
    local ls = player:FindFirstChild("leaderstats")
    if ls then
        local lvl = ls:FindFirstChild("Level") or ls:FindFirstChild("Levels")
        if lvl then return tonumber(lvl.Value) or 0 end
    end
    return 0
end

local function getIslandName(player)
    if not Config.ShowIsland then return "" end
    local root = getRoot(player)
    if not root then return "" end

    local folder = Workspace:FindFirstChild(Config.IslandsFolder)
    if not folder then return "" end

    for _, island in ipairs(folder:GetChildren()) do
        if island:IsA("BasePart") then
            local lp = island.CFrame:PointToObjectSpace(root.Position)
            local half = island.Size / 2
            if math.abs(lp.X) <= half.X + 20
            and math.abs(lp.Y) <= half.Y + 30
            and math.abs(lp.Z) <= half.Z + 20 then
                return island.Name
            end
        elseif island:IsA("Model") then
            local cf, size = island:GetBoundingBox()
            local lp = cf:PointToObjectSpace(root.Position)
            local half = size / 2
            if math.abs(lp.X) <= half.X + 20
            and math.abs(lp.Y) <= half.Y + 30
            and math.abs(lp.Z) <= half.Z + 20 then
                return island.Name
            end
        end
    end
    return ""
end

-- 8 góc OBB
local function projectBoundingBox(model)
    local cf, size = model:GetBoundingBox()
    local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2

    local corners = {
        cf * Vector3.new(-hx, -hy, -hz),
        cf * Vector3.new( hx, -hy, -hz),
        cf * Vector3.new(-hx,  hy, -hz),
        cf * Vector3.new( hx,  hy, -hz),
        cf * Vector3.new(-hx, -hy,  hz),
        cf * Vector3.new( hx, -hy,  hz),
        cf * Vector3.new(-hx,  hy,  hz),
        cf * Vector3.new( hx,  hy,  hz),
    }

    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    local anyOn = false

    for _, c in ipairs(corners) do
        local sp, on = Camera:WorldToViewportPoint(c)
        if on then
            anyOn = true
            if sp.X < minX then minX = sp.X end
            if sp.Y < minY then minY = sp.Y end
            if sp.X > maxX then maxX = sp.X end
            if sp.Y > maxY then maxY = sp.Y end
        end
    end

    if not anyOn then return nil end
    return minX, minY, maxX, maxY
end

-- Skeleton joints
local function getSkeletonPairs(char)
    local bonePairs = {}
    local function add(a, b)
        local pa = char:FindFirstChild(a)
        local pb = char:FindFirstChild(b)
        if pa and pb and pa:IsA("BasePart") and pb:IsA("BasePart") then
            table.insert(bonePairs, { pa, pb })
        end
    end

    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum.RigType == Enum.HumanoidRigType.R6 then
        add("Head", "Torso")
        add("Torso", "Left Arm")
        add("Torso", "Right Arm")
        add("Torso", "Left Leg")
        add("Torso", "Right Leg")
        add("Left Arm", "Left Leg")
        add("Right Arm", "Right Leg")
    else
        add("Head", "UpperTorso")
        add("UpperTorso", "LowerTorso")
        add("UpperTorso", "LeftUpperArm")
        add("LeftUpperArm", "LeftLowerArm")
        add("LeftLowerArm", "LeftHand")
        add("UpperTorso", "RightUpperArm")
        add("RightUpperArm", "RightLowerArm")
        add("RightLowerArm", "RightHand")
        add("LowerTorso", "LeftUpperLeg")
        add("LeftUpperLeg", "LeftLowerLeg")
        add("LeftLowerLeg", "LeftFoot")
        add("LowerTorso", "RightUpperLeg")
        add("RightUpperLeg", "RightLowerLeg")
        add("RightLowerLeg", "RightFoot")
    end

    return bonePairs
end

local function drawLine(parent, p1, p2, color)
    local dir = p2 - p1
    local len = dir.Magnitude
    if len < 1 then return end
    local angle = math.deg(math.atan2(dir.Y, dir.X))

    local line = Instance.new("Frame")
    line.AnchorPoint = Vector2.new(0, 0.5)
    line.Size = UDim2.new(0, len, 0, 1.5)
    line.Position = UDim2.new(0, p1.X, 0, p1.Y)
    line.BackgroundColor3 = color
    line.BorderSizePixel = 0
    line.Rotation = angle
    line.ZIndex = 4
    line.Parent = parent
end

-- ========================================================
-- ESP OBJECTS
-- ========================================================
local ESPObjects = {}

local function createESP(player)
    local box = Instance.new("Frame")
    box.Name = "Box"
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.ZIndex = 5
    box.Parent = ESPContainer

    local stroke = Instance.new("UIStroke", box)
    stroke.Color = Config.ColorBox
    stroke.Thickness = 1.5
    stroke.Transparency = 0.15

    local nameLbl = Instance.new("TextLabel")
    nameLbl.BackgroundTransparency = 1
    nameLbl.TextColor3 = Config.ColorText
    nameLbl.TextSize = 13
    nameLbl.Font = Enum.Font.GothamBold
    nameLbl.TextXAlignment = Enum.TextXAlignment.Center
    nameLbl.ZIndex = 6
    nameLbl.Parent = box

    local infoLbl = Instance.new("TextLabel")
    infoLbl.BackgroundTransparency = 1
    infoLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
    infoLbl.TextSize = 11
    infoLbl.Font = Enum.Font.Gotham
    infoLbl.TextXAlignment = Enum.TextXAlignment.Center
    infoLbl.ZIndex = 6
    infoLbl.Parent = box

    local healthBg = Instance.new("Frame")
    healthBg.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    healthBg.BorderSizePixel = 0
    healthBg.ZIndex = 5
    healthBg.Parent = box

    local healthBar = Instance.new("Frame")
    healthBar.BackgroundColor3 = Config.ColorAlly
    healthBar.BorderSizePixel = 0
    healthBar.ZIndex = 6
    healthBar.Parent = box

    local skeleton = Instance.new("Frame")
    skeleton.Size = UDim2.new(1, 0, 1, 0)
    skeleton.BackgroundTransparency = 1
    skeleton.ZIndex = 4
    skeleton.Parent = ESPContainer

    ESPObjects[player] = {
        box = box,
        stroke = stroke,
        nameLbl = nameLbl,
        infoLbl = infoLbl,
        healthBg = healthBg,
        healthBar = healthBar,
        skeleton = skeleton,
    }
end

local function removeESP(player)
    local obj = ESPObjects[player]
    if obj then
        obj.box:Destroy()
        obj.skeleton:Destroy()
    end
    ESPObjects[player] = nil
end

-- ========================================================
-- RENDER ESP
-- ========================================================
RunService.RenderStepped:Connect(function()
    for _, player in ipairs(Players:GetPlayers()) do
        local obj = ESPObjects[player]

        if player == LocalPlayer or not Config.ESPEnabled then
            if obj then
                obj.box.Visible = false
                obj.skeleton.Visible = false
            end
            continue
        end

        local char = player.Character
        local hum  = char and char:FindFirstChildOfClass("Humanoid")

        local visible = char ~= nil and hum ~= nil and hum.Health > 0
        if visible and Config.LevelFilter then
            local lvl = getLevel(player)
            if lvl < Config.MinLevel or lvl > Config.MaxLevel then
                visible = false
            end
        end

        if not visible then
            if obj then
                obj.box.Visible = false
                obj.skeleton.Visible = false
            end
            continue
        end

        if not obj then
            createESP(player)
            obj = ESPObjects[player]
        end

        -- Box
        local minX, minY, maxX, maxY = projectBoundingBox(char)
        if minX and Config.BoxEnabled then
            local w, h = maxX - minX, maxY - minY
            obj.box.Visible = true
            obj.box.Position = UDim2.new(0, minX, 0, minY)
            obj.box.Size = UDim2.new(0, w, 0, h)

            obj.nameLbl.Position = UDim2.new(0, -40, 0, -20)
            obj.nameLbl.Size = UDim2.new(0, w + 80, 0, 16)
            obj.nameLbl.Text = player.Name

            local lvlText = Config.ShowLevel and ("Lv." .. getLevel(player)) or ""
            local islandText = Config.ShowIsland and getIslandName(player) or ""
            obj.infoLbl.Position = UDim2.new(0, -60, 0, h + 2)
            obj.infoLbl.Size = UDim2.new(0, w + 120, 0, 14)
            obj.infoLbl.Text = lvlText ~= "" and (lvlText .. (islandText ~= "" and (" | " .. islandText) or ""))
                                   or islandText

            local hp = hum.Health / math.max(hum.MaxHealth, 1)
            obj.healthBg.Visible = true
            obj.healthBg.Position = UDim2.new(0, 0, 1, 2)
            obj.healthBg.Size = UDim2.new(1, 0, 0, 4)
            obj.healthBar.Visible = true
            obj.healthBar.Position = UDim2.new(0, 0, 1, 2)
            obj.healthBar.Size = UDim2.new(hp, 0, 0, 4)
            obj.healthBar.BackgroundColor3 = hp > 0.5 and Config.ColorAlly or Config.ColorBox
        else
            obj.box.Visible = false
        end

        -- Skeleton
        for _, c in ipairs(obj.skeleton:GetChildren()) do
            if c:IsA("Frame") then c:Destroy() end
        end

        if Config.SkeletonEnabled then
            obj.skeleton.Visible = true
            local bonePairs = getSkeletonPairs(char)
            for _, pair in ipairs(bonePairs) do
                local p1, on1 = Camera:WorldToViewportPoint(pair[1].Position)
                local p2, on2 = Camera:WorldToViewportPoint(pair[2].Position)
                if on1 and on2 then
                    drawLine(obj.skeleton, Vector2.new(p1.X, p1.Y), Vector2.new(p2.X, p2.Y), Config.ColorSkeleton)
                end
            end
        else
            obj.skeleton.Visible = false
        end
    end
end)

Players.PlayerRemoving:Connect(removeESP)

-- ========================================================
-- AIMBOT TEST (Camera)
-- ========================================================
local function findBestTarget()
    local best, bestDist = nil, math.huge
    local myRoot = getRoot(LocalPlayer)
    if not myRoot then return nil end

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            local root = getRoot(p)
            if hum and hum.Health > 0 and root then
                local dist = (root.Position - myRoot.Position).Magnitude
                if dist <= Config.AimbotRange then
                    if Config.LevelFilter then
                        local lvl = getLevel(p)
                        if lvl < Config.MinLevel or lvl > Config.MaxLevel then
                            continue
                        end
                    end
                    if dist < bestDist then
                        best, bestDist = p, dist
                    end
                end
            end
        end
    end
    return best
end

RunService.RenderStepped:Connect(function()
    if not Config.AimbotEnabled then return end
    local target = findBestTarget()
    if not target then return end

    local char = target.Character
    local targetPart = char and (char:FindFirstChild("Head") or getRoot(target))
    if not targetPart then return end

    local camCF = Camera.CFrame
    local desired = CFrame.lookAt(camCF.Position, targetPart.Position)
    Camera.CFrame = Config.AimbotSmooth <= 0
        and desired
        or camCF:Lerp(desired, 1 - Config.AimbotSmooth)
end)

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Config.AimbotKey then
        Config.AimbotEnabled = not Config.AimbotEnabled
    end
end)

-- ========================================================
-- MENU REDZ
-- ========================================================
local MenuGui = Instance.new("ScreenGui")
MenuGui.Name = "RedzDevMenu"
MenuGui.ResetOnSpawn = false
MenuGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local OpenBtn = Instance.new("TextButton")
OpenBtn.Size = UDim2.new(0, 52, 0, 52)
OpenBtn.Position = UDim2.new(0, 16, 0, 160)
OpenBtn.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
OpenBtn.Text = "🛠️"
OpenBtn.TextColor3 = Color3.fromRGB(255, 70, 70)
OpenBtn.TextSize = 22
OpenBtn.Font = Enum.Font.GothamBold
OpenBtn.AutoButtonColor = false
OpenBtn.Parent = MenuGui
Instance.new("UICorner", OpenBtn).CornerRadius = UDim.new(1, 0)
local OpenStroke = Instance.new("UIStroke", OpenBtn)
OpenStroke.Color = Color3.fromRGB(255, 50, 50)
OpenStroke.Thickness = 2
OpenStroke.Transparency = 0.2

local Menu = Instance.new("Frame")
Menu.Size = UDim2.new(0, 280, 0, 390)
Menu.Position = UDim2.new(0, 16, 0, 220)
Menu.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
Menu.BorderSizePixel = 0
Menu.Visible = false
Menu.Active = true
Menu.Parent = MenuGui
Instance.new("UICorner", Menu).CornerRadius = UDim.new(0, 12)
local MenuStroke = Instance.new("UIStroke", Menu)
MenuStroke.Color = Color3.fromRGB(255, 45, 45)
MenuStroke.Thickness = 1.5
MenuStroke.Transparency = 0.3

local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 42)
Header.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
Header.BorderSizePixel = 0
Header.Parent = Menu
Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 12)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -50, 1, 0)
Title.Position = UDim2.new(0, 14, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "REDZ • DEV TOOL"
Title.TextColor3 = Color3.fromRGB(255, 80, 80)
Title.TextSize = 14
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 28, 0, 28)
MinBtn.Position = UDim2.new(1, -34, 0, 7)
MinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
MinBtn.Text = "—"
MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.TextSize = 16
MinBtn.Font = Enum.Font.GothamBold
MinBtn.AutoButtonColor = false
MinBtn.Parent = Header
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

local function makeToggle(y, label, default, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -24, 0, 36)
    btn.Position = UDim2.new(0, 12, 0, y)
    btn.BackgroundColor3 = default and Color3.fromRGB(0, 170, 100) or Color3.fromRGB(60, 60, 70)
    btn.Text = label .. (default and ": BẬT" or ": TẮT")
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamBold
    btn.AutoButtonColor = false
    btn.Parent = Menu
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

    local state = default
    btn.MouseButton1Click:Connect(function()
        state = not state
        btn.Text = label .. (state and ": BẬT" or ": TẮT")
        btn.BackgroundColor3 = state and Color3.fromRGB(0, 170, 100) or Color3.fromRGB(60, 60, 70)
        if callback then callback(state) end
    end)
end

makeToggle(52,  "📦 ESP",             Config.ESPEnabled,      function(v) Config.ESPEnabled = v end)
makeToggle(96,  "🧊 Box ESP",         Config.BoxEnabled,      function(v) Config.BoxEnabled = v end)
makeToggle(140, "🦴 Skeleton",        Config.SkeletonEnabled, function(v) Config.SkeletonEnabled = v end)
makeToggle(184, "🏷️ Level",           Config.ShowLevel,       function(v) Config.ShowLevel = v end)
makeToggle(228, "🏝️ Đảo",             Config.ShowIsland,      function(v) Config.ShowIsland = v end)
makeToggle(272, "🔢 Lọc 650-750",     Config.LevelFilter,     function(v) Config.LevelFilter = v end)
makeToggle(316, "🎯 Aimbot 360° (Q)", Config.AimbotEnabled,   function(v) Config.AimbotEnabled = v end)

-- Kéo menu
local dragMenu, startPos, startTarget = false, nil, nil
Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragMenu = true
        startPos = input.Position
        startTarget = Menu.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragMenu and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - startPos
        Menu.Position = UDim2.new(
            startTarget.X.Scale, startTarget.X.Offset + d.X,
            startTarget.Y.Scale, startTarget.Y.Offset + d.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragMenu = false
    end
end)

-- Kéo nút mở
local dragBtn, startPos2, startTarget2 = false, nil, nil
OpenBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragBtn = true
        startPos2 = input.Position
        startTarget2 = OpenBtn.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragBtn and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - startPos2
        OpenBtn.Position = UDim2.new(
            startTarget2.X.Scale, startTarget2.X.Offset + d.X,
            startTarget2.Y.Scale, startTarget2.Y.Offset + d.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragBtn = false
    end
end)

local openStart = nil
OpenBtn.MouseButton1Down:Connect(function()
    openStart = OpenBtn.Position
end)

OpenBtn.MouseButton1Click:Connect(function()
    if openStart then
        local moved = math.abs(OpenBtn.Position.X.Offset - openStart.X.Offset) > 10
            or math.abs(OpenBtn.Position.Y.Offset - openStart.Y.Offset) > 10
        if not moved then
            Menu.Visible = not Menu.Visible
            if Menu.Visible then
                Menu.Position = UDim2.new(0, OpenBtn.Position.X.Offset + 65, 0, OpenBtn.Position.Y.Offset)
            end
        end
        openStart = nil
    end
end)

MinBtn.MouseButton1Click:Connect(function()
    Menu.Visible = false
end)
