--[[
    ========================================================
    🛠️ DEVELOPER TEST TOOL v2 (Roblox Studio LocalScript)
    ========================================================
    - ESP Box chuẩn (8 góc OBB)
    - Skeleton ESP (R6/R15)
    - Snapline từ tâm màn hình tới target
    - FOV Circle động (10°–360°)
    - Silent Aim 360° (không xoay camera, phím E)
    - Hiển thị Level chính xác (đa nguồn)
    - Teleport tới bất kỳ Island trong Workspace.Islands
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
    LineEnabled     = true,
    ShowLevel       = true,
    ShowIsland      = true,
    ShowFOVCircle   = true,
    LevelFilter     = true,
    MinLevel        = 650,
    MaxLevel        = 750,

    SilentAimEnabled = true,
    SilentAimKey     = Enum.KeyCode.E,
    AimbotFOV        = 360,     -- độ (10 - 360)
    AimbotRange      = 2500,

    ColorBox      = Color3.fromRGB(255, 60, 60),
    ColorAlly     = Color3.fromRGB(70, 255, 160),
    ColorSkeleton = Color3.fromRGB(255, 255, 255),
    ColorLine     = Color3.fromRGB(255, 255, 0),
    ColorText     = Color3.fromRGB(255, 255, 255),
    ColorFOV      = Color3.fromRGB(255, 60, 60),

    IslandsFolder = "Islands",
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

-- FOV circle
local fovCircle = Instance.new("Frame")
fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
fovCircle.Position = UDim2.new(0.5, 0, 0.5, 0)
fovCircle.BackgroundTransparency = 1
fovCircle.ZIndex = 1
fovCircle.Parent = ESPContainer
Instance.new("UICorner", fovCircle).CornerRadius = UDim.new(0.5, 0)
local fovStroke = Instance.new("UIStroke", fovCircle)
fovStroke.Color = Config.ColorFOV
fovStroke.Thickness = 2
fovStroke.Transparency = 0.25

local function updateFOVCircle()
    if not Config.ShowFOVCircle then
        fovCircle.Visible = false
        return
    end
    local vp = Camera.ViewportSize
    local minDim = math.min(vp.X, vp.Y)
    local radius = (Config.AimbotFOV / 360) * (minDim * 0.75)
    fovCircle.Size = UDim2.new(0, radius * 2, 0, radius * 2)
    fovCircle.Visible = true
end

-- ========================================================
-- HELPERS
-- ========================================================
local function getChar(player) return player.Character end

local function getRoot(player)
    local char = getChar(player)
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("UpperTorso")
        or char:FindFirstChild("Torso")
end

-- Tìm Level từ nhiều nguồn
local function getLevel(player)
    -- 1) leaderstats
    local ls = player:FindFirstChild("leaderstats")
    if ls then
        for _, v in ipairs(ls:GetChildren()) do
            if v:IsA("ValueBase") then
                local n = v.Name:lower()
                if n:find("level") or n:find("lvl") or n:find("cấp") then
                    local num = tonumber(v.Value)
                    if num and num > 0 then return num end
                end
            end
        end
    end
    -- 2) Attributes player
    for _, attr in ipairs({"Level", "level", "Lv", "lvl", "LEVEL"}) do
        local v = player:GetAttribute(attr)
        if type(v) == "number" and v > 0 then return v end
    end
    -- 3) Attributes character
    local char = getChar(player)
    if char then
        for _, attr in ipairs({"Level", "level", "Lv", "lvl"}) do
            local v = char:GetAttribute(attr)
            if type(v) == "number" and v > 0 then return v end
        end
        -- ValueBase trong Character
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("ValueBase") and d.Name:lower():find("level") then
                local num = tonumber(d.Value)
                if num and num > 0 then return num end
            end
        end
    end
    -- 4) PlayerGui labels
    local pg = player:FindFirstChildOfClass("PlayerGui")
    if pg then
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("TextLabel") and d.Name:lower():find("level") then
                local num = tonumber(d.Text:match("%d+"))
                if num and num > 0 then return num end
            end
        end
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
        local ok, name = pcall(function()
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
        end)
        if ok and name then return name end
    end
    return ""
end

local function projectBoundingBox(model)
    local cf, size = model:GetBoundingBox()
    local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
    local corners = {
        cf * Vector3.new(-hx, -hy, -hz), cf * Vector3.new( hx, -hy, -hz),
        cf * Vector3.new(-hx,  hy, -hz), cf * Vector3.new( hx,  hy, -hz),
        cf * Vector3.new(-hx, -hy,  hz), cf * Vector3.new( hx, -hy,  hz),
        cf * Vector3.new(-hx,  hy,  hz), cf * Vector3.new( hx,  hy,  hz),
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
        add("Torso", "Left Arm"); add("Torso", "Right Arm")
        add("Torso", "Left Leg"); add("Torso", "Right Leg")
        add("Left Arm", "Left Leg"); add("Right Arm", "Right Leg")
    else
        add("Head", "UpperTorso"); add("UpperTorso", "LowerTorso")
        add("UpperTorso", "LeftUpperArm"); add("LeftUpperArm", "LeftLowerArm"); add("LeftLowerArm", "LeftHand")
        add("UpperTorso", "RightUpperArm"); add("RightUpperArm", "RightLowerArm"); add("RightLowerArm", "RightHand")
        add("LowerTorso", "LeftUpperLeg"); add("LeftUpperLeg", "LeftLowerLeg"); add("LeftLowerLeg", "LeftFoot")
        add("LowerTorso", "RightUpperLeg"); add("RightUpperLeg", "RightLowerLeg"); add("RightLowerLeg", "RightFoot")
    end
    return bonePairs
end

local function drawLine(parent, p1, p2, color, thickness)
    local dir = p2 - p1
    local len = dir.Magnitude
    if len < 1 then return end
    local angle = math.deg(math.atan2(dir.Y, dir.X))
    local line = Instance.new("Frame")
    line.AnchorPoint = Vector2.new(0, 0.5)
    line.Size = UDim2.new(0, len, 0, thickness or 1.5)
    line.Position = UDim2.new(0, p1.X, 0, p1.Y)
    line.BackgroundColor3 = color
    line.BorderSizePixel = 0
    line.Rotation = angle
    line.ZIndex = 4
    line.Parent = parent
end

-- FOV check
local function isInFOV(targetPos)
    if Config.AimbotFOV >= 360 then return true end
    local camCF = Camera.CFrame
    local dir = (targetPos - camCF.Position)
    if dir.Magnitude < 0.01 then return true end
    dir = dir.Unit
    local look = camCF.LookVector
    local dot = math.clamp(look:Dot(dir), -1, 1)
    local angleDeg = math.deg(math.acos(dot))
    return angleDeg <= Config.AimbotFOV / 2
end

-- ========================================================
-- ESP
-- ========================================================
local ESPObjects = {}

local function createESP(player)
    local box = Instance.new("Frame")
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

    local lineC = Instance.new("Frame")
    lineC.Size = UDim2.new(1, 0, 1, 0)
    lineC.BackgroundTransparency = 1
    lineC.ZIndex = 3
    lineC.Parent = ESPContainer

    ESPObjects[player] = {
        box = box, stroke = stroke, nameLbl = nameLbl, infoLbl = infoLbl,
        healthBg = healthBg, healthBar = healthBar,
        skeleton = skeleton, lineC = lineC,
    }
end

local function removeESP(player)
    local o = ESPObjects[player]
    if o then
        o.box:Destroy(); o.skeleton:Destroy(); o.lineC:Destroy()
    end
    ESPObjects[player] = nil
end

-- ========================================================
-- RENDER LOOP
-- ========================================================
RunService.RenderStepped:Connect(function()
    updateFOVCircle()

    local vp = Camera.ViewportSize
    local cx, cy = vp.X / 2, vp.Y / 2

    for _, player in ipairs(Players:GetPlayers()) do
        local obj = ESPObjects[player]
        if player == LocalPlayer or not Config.ESPEnabled then
            if obj then
                obj.box.Visible = false
                obj.skeleton.Visible = false
                for _, c in ipairs(obj.lineC:GetChildren()) do
                    if c:IsA("Frame") then c:Destroy() end
                end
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
                for _, c in ipairs(obj.lineC:GetChildren()) do
                    if c:IsA("Frame") then c:Destroy() end
                end
            end
            continue
        end

        if not obj then
            createESP(player)
            obj = ESPObjects[player]
        end

        -- BOX
        local minX, minY, maxX, maxY = projectBoundingBox(char)
        if minX and Config.BoxEnabled then
            local w, h = maxX - minX, maxY - minY
            obj.box.Visible = true
            obj.box.Position = UDim2.new(0, minX, 0, minY)
            obj.box.Size = UDim2.new(0, w, 0, h)

            obj.nameLbl.Position = UDim2.new(0, -40, 0, -20)
            obj.nameLbl.Size = UDim2.new(0, w + 80, 0, 16)
            obj.nameLbl.Text = player.Name

            local lvl = getLevel(player)
            local lvlText = Config.ShowLevel and ("Lv." .. lvl) or ""
            local islandText = Config.ShowIsland and getIslandName(player) or ""
            local info = lvlText
            if islandText ~= "" then
                info = info ~= "" and (info .. " | " .. islandText) or islandText
            end
            obj.infoLbl.Position = UDim2.new(0, -60, 0, h + 2)
            obj.infoLbl.Size = UDim2.new(0, w + 120, 0, 14)
            obj.infoLbl.Text = info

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

        -- SKELETON
        for _, c in ipairs(obj.skeleton:GetChildren()) do
            if c:IsA("Frame") then c:Destroy() end
        end
        if Config.SkeletonEnabled then
            obj.skeleton.Visible = true
            for _, pair in ipairs(getSkeletonPairs(char)) do
                local p1, on1 = Camera:WorldToViewportPoint(pair[1].Position)
                local p2, on2 = Camera:WorldToViewportPoint(pair[2].Position)
                if on1 and on2 then
                    drawLine(obj.skeleton, Vector2.new(p1.X, p1.Y), Vector2.new(p2.X, p2.Y),
                        Config.ColorSkeleton, 1.5)
                end
            end
        else
            obj.skeleton.Visible = false
        end

        -- SNAPLINE từ tâm màn hình tới đầu player (chỉ khi trong FOV)
        for _, c in ipairs(obj.lineC:GetChildren()) do
            if c:IsA("Frame") then c:Destroy() end
        end
        if Config.LineEnabled then
            local head = char:FindFirstChild("Head") or getRoot(player)
            if head then
                local sp, on = Camera:WorldToViewportPoint(head.Position)
                if on and isInFOV(head.Position) then
                    drawLine(obj.lineC, Vector2.new(cx, cy), Vector2.new(sp.X, sp.Y),
                        Config.ColorLine, 1.2)
                end
            end
        end
    end
end)

Players.PlayerRemoving:Connect(removeESP)

-- ========================================================
-- SILENT AIM 360° (KHÔNG XOAY CAMERA)
-- ========================================================
local function findBestTargetInFOV()
    local best, bestDist = nil, math.huge
    local myRoot = getRoot(LocalPlayer)
    local camPos = Camera.CFrame.Position

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            local head = p.Character:FindFirstChild("Head")
            local root = getRoot(p)
            if hum and hum.Health > 0 and root then
                local targetPos = head and head.Position or root.Position
                local dist = (targetPos - camPos).Magnitude
                if dist <= Config.AimbotRange then
                    if Config.LevelFilter then
                        local lvl = getLevel(p)
                        if lvl < Config.MinLevel or lvl > Config.MaxLevel then
                            continue
                        end
                    end
                    if isInFOV(targetPos) then
                        if dist < bestDist then
                            best, bestDist = p, dist
                        end
                    end
                end
            end
        end
    end
    return best
end

local function silentAimFire()
    if not Config.SilentAimEnabled then return end
    local target = findBestTargetInFOV()
    if not target then
        print("[SilentAim] Không có target trong FOV " .. Config.AimbotFOV .. "°")
        return
    end

    local camPos = Camera.CFrame.Position
    local char = target.Character
    local head = char and char:FindFirstChild("Head")
    if not head then return end

    -- Hướng bắn (không xoay camera)
    local direction = (head.Position - camPos).Unit

    -- Raycast test
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LocalPlayer.Character }
    local hit = Workspace:Raycast(camPos, direction * Config.AimbotRange, params)

    if hit and hit.Instance and hit.Instance:IsDescendantOf(char) then
        local dist = (head.Position - camPos).Magnitude
        print(string.format("[SilentAim ✅ HIT] %s | Lv.%d | Đảo: %s | Khoảng cách: %.1f studs | Góc FOV: %d°",
            target.Name, getLevel(target), getIslandName(target), dist, Config.AimbotFOV))
    else
        print(string.format("[SilentAim ❌ MISS] %s bị vật cản chắn", target.Name))
    end
    -- Camera KHÔNG thay đổi
end

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Config.SilentAimKey then
        silentAimFire()
    end
end)

-- ========================================================
-- TELEPORT ĐẢO
-- ========================================================
local function getIslands()
    local folder = Workspace:FindFirstChild(Config.IslandsFolder)
    if not folder then return {} end
    local list = {}
    for _, obj in ipairs(folder:GetChildren()) do
        if obj:IsA("BasePart") or obj:IsA("Model") then
            table.insert(list, obj)
        end
    end
    return list
end

local function teleportToIsland(island)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local targetPos
    if island:IsA("BasePart") then
        targetPos = island.Position + Vector3.new(0, island.Size.Y / 2 + 6, 0)
    elseif island:IsA("Model") then
        local cf, size = island:GetBoundingBox()
        targetPos = cf.Position + Vector3.new(0, size.Y / 2 + 6, 0)
    end
    if targetPos then
        root.CFrame = CFrame.new(targetPos)
        print("[TP] Đã teleport tới:", island.Name)
    end
end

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
Menu.Size = UDim2.new(0, 280, 0, 540)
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
Title.Text = "REDZ • DEV TOOL v2"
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

local function makeToggle(y, label, default, cb)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -24, 0, 34)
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
        if cb then cb(state) end
    end)
    return btn
end

makeToggle(52,  "📦 ESP",             Config.ESPEnabled,      function(v) Config.ESPEnabled = v end)
makeToggle(92,  "🧊 Box ESP",         Config.BoxEnabled,      function(v) Config.BoxEnabled = v end)
makeToggle(132, "🦴 Skeleton",        Config.SkeletonEnabled, function(v) Config.SkeletonEnabled = v end)
makeToggle(172, "📏 Snapline",        Config.LineEnabled,     function(v) Config.LineEnabled = v end)
makeToggle(212, "🏷️ Level + Đảo",     Config.ShowLevel,       function(v) Config.ShowLevel = v end)
makeToggle(252, "🔢 Lọc 650-750",     Config.LevelFilter,     function(v) Config.LevelFilter = v end)
makeToggle(292, "🎯 Silent Aim (E)",  Config.SilentAimEnabled, function(v) Config.SilentAimEnabled = v end)
makeToggle(332, "⭕ FOV Circle",       Config.ShowFOVCircle,   function(v) Config.ShowFOVCircle = v end)

-- Hàng FOV
local FOVLabel = Instance.new("TextLabel")
FOVLabel.Size = UDim2.new(1, -24, 0, 22)
FOVLabel.Position = UDim2.new(0, 12, 0, 376)
FOVLabel.BackgroundTransparency = 1
FOVLabel.Text = "FOV: " .. Config.AimbotFOV .. "°"
FOVLabel.TextColor3 = Color3.fromRGB(255, 200, 80)
FOVLabel.TextSize = 12
FOVLabel.Font = Enum.Font.GothamBold
FOVLabel.Parent = Menu

local function updateFOVLabel()
    FOVLabel.Text = "FOV: " .. Config.AimbotFOV .. "°"
end

local FOVMinus = Instance.new("TextButton")
FOVMinus.Size = UDim2.new(0.5, -16, 0, 32)
FOVMinus.Position = UDim2.new(0, 12, 0, 402)
FOVMinus.BackgroundColor3 = Color3.fromRGB(180, 60, 60)
FOVMinus.Text = "−30°"
FOVMinus.TextColor3 = Color3.fromRGB(255, 255, 255)
FOVMinus.TextSize = 13
FOVMinus.Font = Enum.Font.GothamBold
FOVMinus.AutoButtonColor = false
FOVMinus.Parent = Menu
Instance.new("UICorner", FOVMinus).CornerRadius = UDim.new(0, 8)

local FOVPlus = Instance.new("TextButton")
FOVPlus.Size = UDim2.new(0.5, -16, 0, 32)
FOVPlus.Position = UDim2.new(0.5, 4, 0, 402)
FOVPlus.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
FOVPlus.Text = "+30°"
FOVPlus.TextColor3 = Color3.fromRGB(255, 255, 255)
FOVPlus.TextSize = 13
FOVPlus.Font = Enum.Font.GothamBold
FOVPlus.AutoButtonColor = false
FOVPlus.Parent = Menu
Instance.new("UICorner", FOVPlus).CornerRadius = UDim.new(0, 8)

FOVMinus.MouseButton1Click:Connect(function()
    Config.AimbotFOV = math.clamp(Config.AimbotFOV - 30, 10, 360)
    updateFOVLabel()
end)
FOVPlus.MouseButton1Click:Connect(function()
    Config.AimbotFOV = math.clamp(Config.AimbotFOV + 30, 10, 360)
    updateFOVLabel()
end)

-- Nút mở TP Đảo
local TPOpenBtn = Instance.new("TextButton")
TPOpenBtn.Size = UDim2.new(1, -24, 0, 34)
TPOpenBtn.Position = UDim2.new(0, 12, 0, 442)
TPOpenBtn.BackgroundColor3 = Color3.fromRGB(70, 120, 200)
TPOpenBtn.Text = "🏝️ TELEPORT ĐẢO"
TPOpenBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TPOpenBtn.TextSize = 13
TPOpenBtn.Font = Enum.Font.GothamBold
TPOpenBtn.AutoButtonColor = false
TPOpenBtn.Parent = Menu
Instance.new("UICorner", TPOpenBtn).CornerRadius = UDim.new(0, 8)

local HintLbl = Instance.new("TextLabel")
HintLbl.Size = UDim2.new(1, -24, 0, 40)
HintLbl.Position = UDim2.new(0, 12, 0, 482)
HintLbl.BackgroundTransparency = 1
HintLbl.Text = "💡 Phím E = Silent Aim (không xoay camera)\nFOV 360° = aim mọi hướng về địch gần nhất"
HintLbl.TextColor3 = Color3.fromRGB(130, 130, 150)
HintLbl.TextSize = 11
HintLbl.Font = Enum.Font.Gotham
HintLbl.TextWrapped = true
HintLbl.TextXAlignment = Enum.TextXAlignment.Left
HintLbl.Parent = Menu

-- ========================================================
-- TP SUB-MENU
-- ========================================================
local TPMenu = Instance.new("Frame")
TPMenu.Size = UDim2.new(0, 220, 0, 400)
TPMenu.Position = UDim2.new(0, 300, 0, 220)
TPMenu.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
TPMenu.BorderSizePixel = 0
TPMenu.Visible = false
TPMenu.Active = true
TPMenu.Parent = MenuGui
Instance.new("UICorner", TPMenu).CornerRadius = UDim.new(0, 12)
local TPStroke = Instance.new("UIStroke", TPMenu)
TPStroke.Color = Color3.fromRGB(70, 120, 200)
TPStroke.Thickness = 1.5

local TPHeader = Instance.new("TextLabel")
TPHeader.Size = UDim2.new(1, 0, 0, 36)
TPHeader.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
TPHeader.BorderSizePixel = 0
TPHeader.Text = "🏝️ CHỌN ĐẢO"
TPHeader.TextColor3 = Color3.fromRGB(70, 160, 255)
TPHeader.TextSize = 13
TPHeader.Font = Enum.Font.GothamBold
TPHeader.Parent = TPMenu
Instance.new("UICorner", TPHeader).CornerRadius = UDim.new(0, 12)

local TPCloseBtn = Instance.new("TextButton")
TPCloseBtn.Size = UDim2.new(0, 26, 0, 26)
TPCloseBtn.Position = UDim2.new(1, -32, 0, 5)
TPCloseBtn.BackgroundColor3 = Color3.fromRGB(180, 60, 60)
TPCloseBtn.Text = "×"
TPCloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TPCloseBtn.TextSize = 16
TPCloseBtn.Font = Enum.Font.GothamBold
TPCloseBtn.AutoButtonColor = false
TPCloseBtn.Parent = TPMenu
Instance.new("UICorner", TPCloseBtn).CornerRadius = UDim.new(0, 6)

local TPList = Instance.new("Frame")
TPList.Size = UDim2.new(1, -16, 1, -46)
TPList.Position = UDim2.new(0, 8, 0, 42)
TPList.BackgroundTransparency = 1
TPList.Parent = TPMenu
local TPListLayout = Instance.new("UIListLayout", TPList)
TPListLayout.Padding = UDim.new(0, 4)
TPListLayout.SortOrder = Enum.SortOrder.Name

local function refreshTPList()
    for _, c in ipairs(TPList:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    local islands = getIslands()
    if #islands == 0 then
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, 0, 0, 40)
        lbl.BackgroundTransparency = 1
        lbl.Text = "Chưa có folder 'Islands'\ntrong Workspace"
        lbl.TextColor3 = Color3.fromRGB(200, 100, 100)
        lbl.TextSize = 11
        lbl.TextWrapped = true
        lbl.Parent = TPList
        return
    end
    for _, island in ipairs(islands) do
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 0, 28)
        btn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
        btn.Text = island.Name
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.TextSize = 12
        btn.Font = Enum.Font.Gotham
        btn.AutoButtonColor = false
        btn.Parent = TPList
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
        btn.MouseButton1Click:Connect(function()
            teleportToIsland(island)
        end)
    end
end

TPOpenBtn.MouseButton1Click:Connect(function()
    refreshTPList()
    TPMenu.Visible = not TPMenu.Visible
end)
TPCloseBtn.MouseButton1Click:Connect(function()
    TPMenu.Visible = false
end)

-- ========================================================
-- DRAG
-- ========================================================
local function makeDrag(handle, target)
    local dragging, startPos, startTarget = false, nil, nil
    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true; startPos = input.Position; startTarget = target.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - startPos
            target.Position = UDim2.new(
                startTarget.X.Scale, startTarget.X.Offset + d.X,
                startTarget.Y.Scale, startTarget.Y.Offset + d.Y
            )
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end)
end

makeDrag(Header, Menu)
makeDrag(TPHeader, TPMenu)

local dragBtn, startPosB, startTargetB = false, nil, nil
OpenBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragBtn = true; startPosB = input.Position; startTargetB = OpenBtn.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragBtn and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - startPosB
        OpenBtn.Position = UDim2.new(startTargetB.X.Scale, startTargetB.X.Offset + d.X,
            startTargetB.Y.Scale, startTargetB.Y.Offset + d.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then dragBtn = false end
end)

local openStart = nil
OpenBtn.MouseButton1Down:Connect(function() openStart = OpenBtn.Position end)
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

MinBtn.MouseButton1Click:Connect(function() Menu.Visible = false end)

print("✅ Developer Test Tool v2 đã load!")
print("   🎯 Silent Aim (E): không xoay camera, aim target gần nhất trong FOV")
print("   ⭕ FOV Circle: điều chỉnh 10–360° trong menu")
print("   🏝️ TP Đảo: mở sub-menu, tự liệt kê Workspace.Islands")
print("   📏 Snapline: nối tâm màn hình → người chơi 650–750")
