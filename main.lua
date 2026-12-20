--[[
    ========================================================
    🛠️ NGPHU HUB - FULL V6 (ESP ∞, CAMERA LOCK, AUTO ACCES + ENHANCE)
    ========================================================
    - FIX: Menu Teleport hiện ngay giữa màn hình khi bấm nút
    - FIX: Mobile Aim hoạt động qua Touch + __namecall + Tool.Activate
    - Nút nổi 🎯 AIM BẮN kéo được trên màn hình mobile
    - ESP to vô hạn (BoxScale 2x, không clamp kích thước)
    - CAMERA LOCK: tự khóa camera vào địch gần nhất (Lv 650-750)
    - AUTO EQUIP ACCES + AUTO ENHANCE khi bật script
    - Sea 1 đúng 15 đảo (Pirate Starter Island ... Middle Town)
    - No Cooldown tất cả vũ khí + trái
    ========================================================
]]

local Players          = game:GetService("Players")
local Workspace        = game:GetService("Workspace")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage= game:GetService("ReplicatedStorage")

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

    -- Bỏ lọc level: hiện tất cả player
    LevelFilter     = false,
    MinLevel        = 1,
    MaxLevel        = 9999,

    SilentAimEnabled = true,
    AutoAim360       = true,
    AimbotFOV        = 360,
    AimbotRange      = 2500,

    -- 🔥 CAMERA LOCK: lock vào player gần nhất đủ cấp 650-750
    CameraLockEnabled = true,
    CameraLockMinLvl  = 650,
    CameraLockMaxLvl  = 750,
    CameraLockRange   = 3000,

    -- 🔥 AUTO EQUIP + ENHANCE
    AutoEquipAccessories = true,
    AutoEnhance          = true,

    NoCooldownEnabled = false,

    -- 🔥 ESP vô hạn: scale box
    ESP_BoxScale = 2.0,

    ColorBox      = Color3.fromRGB(255, 60, 60),
    ColorAlly     = Color3.fromRGB(70, 255, 160),
    ColorSkeleton = Color3.fromRGB(255, 255, 255),
    ColorLine     = Color3.fromRGB(255, 255, 0),
    ColorText     = Color3.fromRGB(255, 255, 255),
    ColorFOV      = Color3.fromRGB(255, 60, 60),

    IslandsFolder = "Islands",
}

-- ========================================================
-- OVERLAY ESP
-- ========================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "NGPHUHUB_Overlay"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local ESPContainer = Instance.new("Frame")
ESPContainer.Size = UDim2.new(1, 0, 1, 0)
ESPContainer.BackgroundTransparency = 1
ESPContainer.Parent = ScreenGui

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
local function getRoot(player)
    local char = player.Character
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("UpperTorso")
        or char:FindFirstChild("Torso")
end

local function getAimPoint(player)
    local char = player.Character
    if not char then return nil end
    local parts = { "UpperTorso", "Torso", "HumanoidRootPart", "LowerTorso", "Head" }
    for _, n in ipairs(parts) do
        local p = char:FindFirstChild(n)
        if p and p:IsA("BasePart") then return p.Position end
    end
    return nil
end

local function parseLevelNumber(val)
    if type(val) == "number" then
        if val > 0 then return val end
        return nil
    end
    if type(val) == "string" then
        local digits = val:match("%d+")
        if digits then
            local n = tonumber(digits)
            if n and n > 0 then return n end
        end
    end
    return nil
end

local function isLevelName(name)
    local n = tostring(name):lower()
    return n:find("level") or n:find("lvl") or n:find("nivel")
        or n:find("nível") or n:find("cấp") or n:find("lv")
end

local function getLevel(player)
    for _, child in ipairs(player:GetChildren()) do
        if child:IsA("Folder") then
            for _, v in ipairs(child:GetChildren()) do
                if v:IsA("ValueBase") and isLevelName(v.Name) then
                    local num = parseLevelNumber(v.Value)
                    if num then return num end
                end
            end
        elseif child:IsA("ValueBase") and isLevelName(child.Name) then
            local num = parseLevelNumber(child.Value)
            if num then return num end
        end
    end
    for _, d in ipairs(player:GetDescendants()) do
        if d:IsA("ValueBase") and isLevelName(d.Name) then
            local num = parseLevelNumber(d.Value)
            if num then return num end
        end
    end
    for _, attr in ipairs({"Level","level","Lv","lvl","Nivel","Nível","nivel","NIVEL"}) do
        local num = parseLevelNumber(player:GetAttribute(attr))
        if num then return num end
    end
    local char = player.Character
    if char then
        for _, attr in ipairs({"Level","level","Lv","lvl","Nivel","Nível"}) do
            local num = parseLevelNumber(char:GetAttribute(attr))
            if num then return num end
        end
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("ValueBase") and isLevelName(d.Name) then
                local num = parseLevelNumber(d.Value)
                if num then return num end
            elseif d:IsA("TextLabel") then
                local txt = tostring(d.Text)
                if isLevelName(txt) or txt:lower():find("lv") then
                    local num = parseLevelNumber(txt)
                    if num then return num end
                end
            end
        end
    end
    local pg = player:FindFirstChildOfClass("PlayerGui")
    if pg then
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("TextLabel") then
                local txt = tostring(d.Text)
                if txt:lower():find("lv") or isLevelName(txt) then
                    local num = parseLevelNumber(txt)
                    if num then return num end
                end
            end
        end
    end
    return 0
end

-- ========================================================
-- ESP BOX (TO VÔ HẠN - KHÔNG CLAMP)
-- ========================================================
local BODY_PARTS = {
    "Head", "Torso", "UpperTorso", "LowerTorso",
    "Left Arm", "Right Arm", "Left Leg", "Right Leg",
    "LeftUpperArm", "LeftLowerArm", "LeftHand",
    "RightUpperArm", "RightLowerArm", "RightHand",
    "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
    "RightUpperLeg", "RightLowerLeg", "RightFoot",
}

local function getBodyCorners(char)
    local parts = {}
    for _, n in ipairs(BODY_PARTS) do
        local p = char:FindFirstChild(n)
        if p and p:IsA("BasePart") then table.insert(parts, p) end
    end
    if #parts == 0 then
        local root = char:FindFirstChild("HumanoidRootPart")
        if root then
            return {
                root.Position + Vector3.new(-1, 3, -1),
                root.Position + Vector3.new( 1, 3, -1),
                root.Position + Vector3.new(-1, 3,  1),
                root.Position + Vector3.new( 1, 3,  1),
                root.Position + Vector3.new(-1,-3, -1),
                root.Position + Vector3.new( 1,-3, -1),
                root.Position + Vector3.new(-1,-3,  1),
                root.Position + Vector3.new( 1,-3,  1),
            }
        end
        return nil
    end

    local minV = Vector3.new(math.huge, math.huge, math.huge)
    local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)

    for _, p in ipairs(parts) do
        local cf, sz = p.CFrame, p.Size
        local h = sz / 2
        for _, sx in ipairs({-1, 1}) do
            for _, sy in ipairs({-1, 1}) do
                for _, sz2 in ipairs({-1, 1}) do
                    local corner = cf * Vector3.new(sx * h.X, sy * h.Y, sz2 * h.Z)
                    minV = Vector3.new(math.min(minV.X, corner.X), math.min(minV.Y, corner.Y), math.min(minV.Z, corner.Z))
                    maxV = Vector3.new(math.max(maxV.X, corner.X), math.max(maxV.Y, corner.Y), math.max(maxV.Z, corner.Z))
                end
            end
        end
    end

    return {
        Vector3.new(minV.X, minV.Y, minV.Z),
        Vector3.new(maxV.X, minV.Y, minV.Z),
        Vector3.new(minV.X, maxV.Y, minV.Z),
        Vector3.new(maxV.X, maxV.Y, minV.Z),
        Vector3.new(minV.X, minV.Y, maxV.Z),
        Vector3.new(maxV.X, minV.Y, maxV.Z),
        Vector3.new(minV.X, maxV.Y, maxV.Z),
        Vector3.new(maxV.X, maxV.Y, maxV.Z),
    }
end

local function projectBodyBox(char)
    local corners = getBodyCorners(char)
    if not corners then return nil end

    local vp = Camera.ViewportSize
    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    local anyFront = false

    for _, c in ipairs(corners) do
        local sp, on = Camera:WorldToViewportPoint(c)
        if sp.Z > 0 then
            anyFront = true
            if sp.X < minX then minX = sp.X end
            if sp.Y < minY then minY = sp.Y end
            if sp.X > maxX then maxX = sp.X end
            if sp.Y > maxY then maxY = sp.Y end
        end
    end

    if not anyFront then return nil end

    -- 🔥 ESP TO VÔ HẠN: scale box lên 2x, KHÔNG clamp
    local rawW = maxX - minX
    local rawH = maxY - minY
    local cx = (minX + maxX) / 2
    local cy = (minY + maxY) / 2

    local newW = rawW * Config.ESP_BoxScale
    local newH = rawH * Config.ESP_BoxScale
    minX = cx - newW / 2
    maxX = cx + newW / 2
    minY = cy - newH / 2
    maxY = cy + newH / 2

    -- KHÔNG clamp vào vp -> box có thể tràn màn hình
    if maxX - minX < 2 or maxY - minY < 2 then return nil end
    return minX, minY, maxX, maxY
end

-- ========================================================
-- SKELETON + DRAW LINE
-- ========================================================
local function getSkeletonPairs(char)
    local list = {}
    local function add(a, b)
        local pa = char:FindFirstChild(a)
        local pb = char:FindFirstChild(b)
        if pa and pb and pa:IsA("BasePart") and pb:IsA("BasePart") then
            table.insert(list, { pa, pb })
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
    return list
end

local function drawLine(parent, p1, p2, color, thickness)
    local dir = p2 - p1
    local len = dir.Magnitude
    if len < 1 then return end
    local angle = math.deg(math.atan2(dir.Y, dir.X))
    local mid = (p1 + p2) / 2
    local line = Instance.new("Frame")
    line.AnchorPoint = Vector2.new(0.5, 0.5)
    line.Size = UDim2.fromOffset(len, thickness or 1.5)
    line.Position = UDim2.fromOffset(mid.X, mid.Y)
    line.BackgroundColor3 = color
    line.BorderSizePixel = 0
    line.Rotation = angle
    line.ZIndex = 4
    line.Parent = parent
end

local function isInFOV(targetPos)
    if Config.AimbotFOV >= 360 then return true end
    local camCF = Camera.CFrame
    local dir = targetPos - camCF.Position
    if dir.Magnitude < 0.01 then return true end
    dir = dir.Unit
    local dot = math.clamp(camCF.LookVector:Dot(dir), -1, 1)
    local angleDeg = math.deg(math.acos(dot))
    return angleDeg <= Config.AimbotFOV / 2
end

-- ========================================================
-- ISLAND NAME
-- ========================================================
local function getIslandName(player)
    if not Config.ShowIsland then return "" end
    local root = getRoot(player)
    if not root then return "" end

    local folder = Workspace:FindFirstChild(Config.IslandsFolder)
    if folder then
        for _, island in ipairs(folder:GetChildren()) do
            local ok, name = pcall(function()
                if island:IsA("BasePart") then
                    local lp = island.CFrame:PointToObjectSpace(root.Position)
                    local half = island.Size / 2
                    if math.abs(lp.X) <= half.X + 25
                    and math.abs(lp.Y) <= half.Y + 35
                    and math.abs(lp.Z) <= half.Z + 25 then
                        return island.Name
                    end
                elseif island:IsA("Model") then
                    local cf, size = island:GetBoundingBox()
                    local lp = cf:PointToObjectSpace(root.Position)
                    local half = size / 2
                    if math.abs(lp.X) <= half.X + 25
                    and math.abs(lp.Y) <= half.Y + 35
                    and math.abs(lp.Z) <= half.Z + 25 then
                        return island.Name
                    end
                end
            end)
            if ok and name then return name end
        end
    end
    return ""
end

-- ========================================================
-- ESP OBJECTS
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
    stroke.Thickness = 1.8
    stroke.Transparency = 0.1

    local nameLbl = Instance.new("TextLabel")
    nameLbl.BackgroundTransparency = 1
    nameLbl.TextColor3 = Config.ColorText
    nameLbl.TextSize = 13
    nameLbl.Font = Enum.Font.GothamBold
    nameLbl.TextStrokeTransparency = 0.3
    nameLbl.TextXAlignment = Enum.TextXAlignment.Center
    nameLbl.ZIndex = 6
    nameLbl.Parent = box

    local infoLbl = Instance.new("TextLabel")
    infoLbl.BackgroundTransparency = 1
    infoLbl.TextColor3 = Color3.fromRGB(255, 220, 120)
    infoLbl.TextSize = 11
    infoLbl.Font = Enum.Font.GothamBold
    infoLbl.TextStrokeTransparency = 0.3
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
-- RENDER LOOP ESP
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
        local lvl  = getLevel(player)

        local visible = char ~= nil and hum ~= nil and hum.Health > 0
        if visible and Config.LevelFilter then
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

        local minX, minY, maxX, maxY = projectBodyBox(char)
        if minX and Config.BoxEnabled then
            local w, h = maxX - minX, maxY - minY
            obj.box.Visible = true
            obj.box.Position = UDim2.fromOffset(minX, minY)
            obj.box.Size = UDim2.fromOffset(w, h)

            obj.nameLbl.Position = UDim2.new(0, -40, 0, -20)
            obj.nameLbl.Size = UDim2.new(0, w + 80, 0, 16)
            obj.nameLbl.Text = player.Name

            local lvlText = Config.ShowLevel and ("Lv." .. tostring(lvl)) or ""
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
            obj.stroke.Color = Config.ColorBox
        else
            obj.box.Visible = false
        end

        for _, c in ipairs(obj.skeleton:GetChildren()) do
            if c:IsA("Frame") then c:Destroy() end
        end
        if Config.SkeletonEnabled then
            obj.skeleton.Visible = true
            for _, pair in ipairs(getSkeletonPairs(char)) do
                local p1, on1 = Camera:WorldToViewportPoint(pair[1].Position)
                local p2, on2 = Camera:WorldToViewportPoint(pair[2].Position)
                if p1.Z > 0 and p2.Z > 0 then
                    drawLine(obj.skeleton, Vector2.new(p1.X, p1.Y), Vector2.new(p2.X, p2.Y),
                        Config.ColorSkeleton, 1.5)
                end
            end
        else
            obj.skeleton.Visible = false
        end

        for _, c in ipairs(obj.lineC:GetChildren()) do
            if c:IsA("Frame") then c:Destroy() end
        end
        if Config.LineEnabled then
            local head = char:FindFirstChild("Head") or getRoot(player)
            if head then
                local sp = Camera:WorldToViewportPoint(head.Position)
                if sp.Z > 0 and isInFOV(head.Position) then
                    drawLine(obj.lineC, Vector2.new(cx, cy), Vector2.new(sp.X, sp.Y),
                        Config.ColorLine, 1.2)
                end
            end
        end
    end
end)

Players.PlayerRemoving:Connect(removeESP)

-- ========================================================
-- 🔥 AIMBOT 360° SYNC (MOBILE + PC)
-- ========================================================
local function findBestTarget360()
    local best, bestDist = nil, math.huge
    local myRoot = getRoot(LocalPlayer)
    local camPos = Camera.CFrame.Position
    local vp = Camera.ViewportSize

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            local aimPt = getAimPoint(p)
            if hum and hum.Health > 0 and aimPt then
                local lvl = getLevel(p)
                local passFilter = true
                if Config.LevelFilter then
                    passFilter = (lvl >= Config.MinLevel and lvl <= Config.MaxLevel)
                end
                if passFilter then
                    local myPos = myRoot and myRoot.Position or camPos
                    local dist = (aimPt - myPos).Magnitude
                    if dist <= Config.AimbotRange and isInFOV(aimPt) then
                        local sp = Camera:WorldToViewportPoint(aimPt)
                        local screenDist = math.sqrt(
                            (sp.X - vp.X/2)^2 + (sp.Y - vp.Y/2)^2
                        )
                        if screenDist < bestDist then
                            best, bestDist = p, screenDist
                        end
                    end
                end
            end
        end
    end
    return best
end

local function snapAimToTarget(target)
    if not target then return nil end
    local myRoot = getRoot(LocalPlayer)
    local aimPt = getAimPoint(target)
    if not myRoot or not aimPt then return nil end

    local savedCam = Camera.CFrame
    local flatPos = Vector3.new(aimPt.X, myRoot.Position.Y, aimPt.Z)
    myRoot.CFrame = CFrame.lookAt(myRoot.Position, flatPos)
    Camera.CFrame = savedCam
    return aimPt
end

local function silentAimFire()
    if not Config.SilentAimEnabled then return end
    local target = findBestTarget360()
    if not target then
        print("[NGPHU HUB] Không có target trong FOV")
        return
    end
    local aimPt = snapAimToTarget(target)
    if aimPt then
        print(string.format("[NGPHU HUB ✅ AIM] %s | Lv.%d | %.1f studs",
            target.Name, getLevel(target),
            (aimPt - getRoot(LocalPlayer).Position).Magnitude))
    end
end

RunService.Heartbeat:Connect(function()
    if Config.AutoAim360 and Config.SilentAimEnabled then
        local target = findBestTarget360()
        if target then
            snapAimToTarget(target)
        end
    end
end)

-- ========================================================
-- 🔥 CAMERA LOCK 650-750 (AIM CAMERA VÀO PLAYER GẦN NHẤT)
-- ========================================================
local function findClosestTargetForCamera()
    local best, bestDist = nil, math.huge
    local myRoot = getRoot(LocalPlayer)
    if not myRoot then return nil end

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            local aimPt = getAimPoint(p)
            if hum and hum.Health > 0 and aimPt then
                local lvl = getLevel(p)
                if lvl >= Config.CameraLockMinLvl and lvl <= Config.CameraLockMaxLvl then
                    local dist = (aimPt - myRoot.Position).Magnitude
                    if dist <= Config.CameraLockRange and dist < bestDist then
                        best, bestDist = p, dist
                    end
                end
            end
        end
    end
    return best
end

RunService.RenderStepped:Connect(function()
    if not Config.CameraLockEnabled then return end
    if not LocalPlayer.Character then return end
    local target = findClosestTargetForCamera()
    if not target then return end
    local aimPt = getAimPoint(target)
    if not aimPt then return end
    local camPos = Camera.CFrame.Position
    local lookAt = CFrame.lookAt(camPos, aimPt)
    Camera.CFrame = Camera.CFrame:Lerp(lookAt, 0.25)
end)

-- ========================================================
-- 🔥 AUTO EQUIP ACCESSORIES + AUTO ENHANCE
-- ========================================================
local function invokeCommF(cmd, ...)
    pcall(function()
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local commF = remotes and remotes:FindFirstChild("CommF_")
        if commF then commF:InvokeServer(cmd, ...) end
    end)
end

local function autoEquipAccessories()
    if not Config.AutoEquipAccessories then return end
    print("[NGPHU HUB] 🔄 Auto Equip Accessories...")
    local accesCmds = {
        "Equip Accessory","EquipAccessory","EquipAura",
        "EquipRace","EquipRaceV4","EquipFruit",
    }
    for _, cmd in ipairs(accesCmds) do
        pcall(function() invokeCommF(cmd) end)
    end
    -- Quét Backpack: tự equip các item là Accessory/trang bị
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local char = LocalPlayer.Character
    if backpack and char then
        for _, item in ipairs(backpack:GetChildren()) do
            if item:IsA("Tool") then
                local name = item.Name:lower()
                if name:find("accessor") or name:find("hat") or name:find("cape")
                or name:find("collar") or name:find("mask") or name:find("flame")
                or name:find("charm") or name:find("armor") or name:find("wing") then
                    pcall(function()
                        local hum = char:FindFirstChildOfClass("Humanoid")
                        if hum then hum:EquipTool(item) end
                    end)
                end
            end
        end
    end
end

local function autoEnhance()
    if not Config.AutoEnhance then return end
    print("[NGPHU HUB] ⚡ Auto Enhance...")
    local enhanceCmds = {
        "Enhance","EnhanceWeapon","EnhanceFruit","EnhanceAura",
        "Upgrade","UpgradeWeapon","UpgradeFruit","UpgradeAura",
        "AwakenFruit","Awaken","ActivateAura","ActivateRace",
        "ActivateRaceV4","ActivateHaki","ActivateBusoshoku","ActivateKenbunshoku",
    }
    for _, cmd in ipairs(enhanceCmds) do
        pcall(function() invokeCommF(cmd) end)
    end
end

task.spawn(function()
    task.wait(2)
    autoEquipAccessories()
    task.wait(1)
    autoEnhance()
    print("[NGPHU HUB] ✅ Auto Equip + Enhance hoàn tất")
end)

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(3)
    autoEquipAccessories()
    task.wait(1)
    autoEnhance()
end)

-- ========================================================
-- HOOK __namecall
-- ========================================================
pcall(function()
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        if Config.SilentAimEnabled then
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" or method == "Activate" then
                local ok, name = pcall(function() return self.Name end)
                if ok and name then
                    local lower = tostring(name):lower()
                    if method == "Activate"
                    or lower == "comme_"
                    or lower == "commf_"
                    or lower:find("skill")
                    or lower:find("attack")
                    or lower:find("weapon")
                    or lower:find("fruit") then
                        local target = findBestTarget360()
                        if target then snapAimToTarget(target) end
                    end
                end
            end
        end
        return oldNamecall(self, ...)
    end)
end)

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.UserInputType == Enum.UserInputType.Touch
    or input.UserInputType == Enum.UserInputType.MouseButton1 then
        if Config.SilentAimEnabled then
            local target = findBestTarget360()
            if target then snapAimToTarget(target) end
        end
    end
    if input.KeyCode == Enum.KeyCode.E
    or input.KeyCode == Enum.KeyCode.Z
    or input.KeyCode == Enum.KeyCode.X
    or input.KeyCode == Enum.KeyCode.C
    or input.KeyCode == Enum.KeyCode.V
    or input.KeyCode == Enum.KeyCode.F then
        if Config.SilentAimEnabled then silentAimFire() end
    end
end)

local function hookToolAim(tool)
    if not tool:IsA("Tool") then return end
    if not tool:GetAttribute("NGPHU_AimTool") then
        tool:SetAttribute("NGPHU_AimTool", true)
        tool.Activated:Connect(function()
            if Config.SilentAimEnabled then
                local target = findBestTarget360()
                if target then snapAimToTarget(target) end
            end
        end)
    end
end

LocalPlayer.CharacterAdded:Connect(function(char)
    task.wait(0.5)
    for _, c in ipairs(char:GetChildren()) do
        if c:IsA("Tool") then hookToolAim(c) end
    end
    char.ChildAdded:Connect(function(c)
        if c:IsA("Tool") then hookToolAim(c) end
    end)
end)

if LocalPlayer.Character then
    for _, c in ipairs(LocalPlayer.Character:GetChildren()) do
        if c:IsA("Tool") then hookToolAim(c) end
    end
    LocalPlayer.Character.ChildAdded:Connect(function(c)
        if c:IsA("Tool") then hookToolAim(c) end
    end)
end

local function hookGuiButtons()
    local function hookOne(d)
        if (d:IsA("TextButton") or d:IsA("ImageButton")) and not d:GetAttribute("NGPHU_AimHook") then
            d:SetAttribute("NGPHU_AimHook", true)
            d.Activated:Connect(function()
                if Config.SilentAimEnabled then
                    local target = findBestTarget360()
                    if target then snapAimToTarget(target) end
                end
            end)
            d.MouseButton1Click:Connect(function()
                if Config.SilentAimEnabled then
                    local target = findBestTarget360()
                    if target then snapAimToTarget(target) end
                end
            end)
        end
    end
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if pg then
        for _, d in ipairs(pg:GetDescendants()) do hookOne(d) end
        pg.DescendantAdded:Connect(hookOne)
    end
end
hookGuiButtons()

-- ========================================================
-- NO COOLDOWN
-- ========================================================
local noCooldownConns = {}
local function clearNoCooldown()
    for _, conn in ipairs(noCooldownConns) do
        pcall(function() conn:Disconnect() end)
    end
    noCooldownConns = {}
end

local function applyNoCooldownToTool(tool)
    if not tool:IsA("Tool") then return end
    pcall(function()
        local cd = tool:FindFirstChild("Cooldown")
        if cd and cd:IsA("NumberValue") then cd.Value = 0 end
    end)
    if not tool:GetAttribute("NGPHU_NoCD") then
        tool:SetAttribute("NGPHU_NoCD", true)
        local conn = tool.Activated:Connect(function()
            if not Config.NoCooldownEnabled then return end
            local char = LocalPlayer.Character
            if not char then return end
            for _, d in ipairs(char:GetDescendants()) do
                if d:IsA("ValueBase") and (d.Name:lower():find("cooldown") or d.Name:lower():find("cd")) then
                    pcall(function() d.Value = 0 end)
                end
            end
            local cd = tool:FindFirstChild("Cooldown")
            if cd and cd:IsA("NumberValue") then
                pcall(function() cd.Value = 0 end)
            end
        end)
        table.insert(noCooldownConns, conn)
    end
end

local function hookAllTools()
    local char = LocalPlayer.Character
    if char then
        for _, tool in ipairs(char:GetChildren()) do
            applyNoCooldownToTool(tool)
            hookToolAim(tool)
        end
        local conn = char.ChildAdded:Connect(function(child)
            if child:IsA("Tool") then
                applyNoCooldownToTool(child)
                hookToolAim(child)
            end
        end)
        table.insert(noCooldownConns, conn)
    end
end

task.spawn(function()
    while true do
        task.wait(1)
        if Config.NoCooldownEnabled then
            local char = LocalPlayer.Character
            if char then
                for _, tool in ipairs(char:GetChildren()) do
                    if tool:IsA("Tool") then
                        local cd = tool:FindFirstChild("Cooldown")
                        if cd and cd:IsA("NumberValue") then
                            pcall(function() cd.Value = 0 end)
                        end
                    end
                end
                for _, d in ipairs(char:GetDescendants()) do
                    if d:IsA("ValueBase") and (d.Name:lower():find("cooldown") or d.Name:lower():find("cd")) then
                        pcall(function() d.Value = 0 end)
                    end
                end
            end
        end
    end
end)

hookAllTools()

-- ========================================================
-- TELEPORT DATA
-- ========================================================
local Sea1Islands = {
    ["Pirate Starter Island"] = CFrame.new(979.8, 16.5, 1429.0),
    ["Marine Starter Island"] = CFrame.new(-2566.4, 6.9, 2045.3),
    ["Jungle"]                = CFrame.new(-1612.8, 36.9, 149.1),
    ["Pirate Village"]        = CFrame.new(-1181.3, 4.8, 3803.5),
    ["Desert"]                = CFrame.new(-1404.4, 45.5, 4775.5),
    ["Frozen Village"]        = CFrame.new(1154.7, 76.2, -1319.9),
    ["Marine Fortress"]       = CFrame.new(-5041.9, 47.2, -8076.6),
    ["Skylands"]              = CFrame.new(-4619.5, 199.1, -1941.2),
    ["Prison"]                = CFrame.new(4899.2, 22.7, 2610.5),
    ["Colosseum"]             = CFrame.new(-1417.4, 212.4, -2885.3),
    ["Magma Village"]         = CFrame.new(-5215.6, 33.2, -4473.8),
    ["Underwater City"]       = CFrame.new(6098.2, -1439.5, -1682.5),
    ["Upper Skylands"]        = CFrame.new(-4619.5, 400.0, -1941.2),
    ["Fountain City"]         = CFrame.new(5242.0, 35.2, 4045.3),
    ["Middle Town"]           = CFrame.new(-690.3, 15.1, 1582.2),
}

local Sea2Islands = {
    ["Kingdom of Rose"]= CFrame.new(-2035.8, 51.2, -6329.1),
    ["Green Zone"]     = CFrame.new(-2441.3, 63.4, -7073.2),
    ["Graveyard"]      = CFrame.new(-3187.0, 24.9, -10062.0),
    ["Snow Mountain"]  = CFrame.new(2247.7, 62.5, -7370.4),
    ["Hot and Cold"]   = CFrame.new(2800.0, 40.0, -5900.0),
    ["Cursed Ship"]    = CFrame.new(922.5, 125.3, -14191.0),
    ["Ice Castle"]     = CFrame.new(2814.2, 80.7, -9632.7),
    ["Forgotten Island"]=CFrame.new(-3086.2, 0.5, -6800.0),
}

local Sea3Islands = {
    ["Port Town"]      = CFrame.new(-275.5, 17.3, 3403.5),
    ["Hydra Island"]   = CFrame.new(5822.0, 20.0, 3708.0),
    ["Great Tree"]     = CFrame.new(2370.0, 40.0, 2810.0),
    ["Floating Turtle"]= CFrame.new(-7998.0, 50.0, 4700.0),
    ["Castle on Sea"]  = CFrame.new(6098.0, 20.0, -2225.0),
    ["Haunted Castle"] = CFrame.new(-9512.0, 60.0, 6100.0),
    ["Sea of Treats"]  = CFrame.new(-1300.0, 20.0, -12000.0),
    ["Tiki Outpost"]   = CFrame.new(1500.0, 20.0, -12000.0),
}

local SeaRemotes = {
    ["🚢 Đi Sea 1 (Main)"]      = "TravelMain",
    ["🚢 Đi Sea 2 (Dressrosa)"] = "TravelDressrosa",
    ["🚢 Đi Sea 3 (Zou)"]       = "TravelZou",
}

local function teleportCF(cf)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if root then
        pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
        root.CFrame = cf + Vector3.new(0, 5, 0)
    end
end

local function invokeSea(remoteName)
    pcall(function()
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local commF = remotes and remotes:FindFirstChild("CommF_")
        if commF then
            commF:InvokeServer(remoteName)
        else
            ReplicatedStorage.Remotes.CommF_:InvokeServer(remoteName)
        end
    end)
end

-- ========================================================
-- GUI MENU CHÍNH
-- ========================================================
local MenuGui = Instance.new("ScreenGui")
MenuGui.Name = "NGPHU_HUB_Menu"
MenuGui.ResetOnSpawn = false
MenuGui.IgnoreGuiInset = false
MenuGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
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

local AimBtn = Instance.new("TextButton")
AimBtn.Size = UDim2.new(0, 62, 0, 62)
AimBtn.Position = UDim2.new(0, 80, 0, 160)
AimBtn.BackgroundColor3 = Color3.fromRGB(255, 90, 0)
AimBtn.Text = "🎯\nAIM"
AimBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AimBtn.TextSize = 14
AimBtn.Font = Enum.Font.GothamBold
AimBtn.AutoButtonColor = false
AimBtn.Active = true
AimBtn.Parent = MenuGui
Instance.new("UICorner", AimBtn).CornerRadius = UDim.new(1, 0)
local AimStroke = Instance.new("UIStroke", AimBtn)
AimStroke.Color = Color3.fromRGB(255, 255, 255)
AimStroke.Thickness = 2

local function mobileAimAndAttack()
    local target = findBestTarget360()
    if target then
        snapAimToTarget(target)
        print("[NGPHU HUB 🎯 MOBILE AIM] -> " .. target.Name)
    end
    local char = LocalPlayer.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    if tool then
        pcall(function() tool:Activate() end)
    end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if remotes then
        local commF = remotes:FindFirstChild("CommF_")
        if commF then pcall(function() commF:InvokeServer("Attack") end) end
        local commE = remotes:FindFirstChild("CommE_")
        if commE then pcall(function() commE:FireServer("Attack") end) end
    end
end

AimBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
    or input.UserInputType == Enum.UserInputType.MouseButton1 then
        mobileAimAndAttack()
    end
end)

local Menu = Instance.new("Frame")
Menu.Size = UDim2.new(0, 280, 0, 380)
Menu.Position = UDim2.new(0, 16, 0, 60)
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
Header.Size = UDim2.new(1, 0, 0, 40)
Header.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
Header.BorderSizePixel = 0
Header.Parent = Menu
Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 12)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -50, 1, 0)
Title.Position = UDim2.new(0, 14, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "NGPHU HUB V6"
Title.TextColor3 = Color3.fromRGB(255, 80, 80)
Title.TextSize = 15
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 28, 0, 28)
MinBtn.Position = UDim2.new(1, -34, 0, 6)
MinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
MinBtn.Text = "—"
MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.TextSize = 16
MinBtn.Font = Enum.Font.GothamBold
MinBtn.AutoButtonColor = false
MinBtn.Parent = Header
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

local Scroll = Instance.new("ScrollingFrame")
Scroll.Size = UDim2.new(1, -8, 1, -46)
Scroll.Position = UDim2.new(0, 4, 0, 42)
Scroll.BackgroundTransparency = 1
Scroll.BorderSizePixel = 0
Scroll.ScrollBarThickness = 4
Scroll.ScrollBarImageColor3 = Color3.fromRGB(255, 80, 80)
Scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
Scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
Scroll.ScrollingDirection = Enum.ScrollingDirection.Y
Scroll.Parent = Menu

local Layout = Instance.new("UIListLayout")
Layout.Padding = UDim.new(0, 6)
Layout.SortOrder = Enum.SortOrder.LayoutOrder
Layout.Parent = Scroll

local function addToggle(label, default, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -8, 0, 34)
    btn.BackgroundColor3 = default and Color3.fromRGB(0, 170, 100) or Color3.fromRGB(60, 60, 70)
    btn.Text = label .. (default and ": BẬT" or ": TẮT")
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamBold
    btn.AutoButtonColor = false
    btn.Parent = Scroll
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    local state = default
    btn.MouseButton1Click:Connect(function()
        state = not state
        btn.Text = label .. (state and ": BẬT" or ": TẮT")
        btn.BackgroundColor3 = state and Color3.fromRGB(0, 170, 100) or Color3.fromRGB(60, 60, 70)
        if callback then callback(state) end
    end)
    return btn
end

local function addButton(label, color, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -8, 0, 34)
    btn.BackgroundColor3 = color
    btn.Text = label
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamBold
    btn.AutoButtonColor = false
    btn.Parent = Scroll
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    btn.MouseButton1Click:Connect(callback)
    return btn
end

-- ========================================================
-- 🔥 TẠO TPMenu TRƯỚC KHI TẠO NÚT TELEPORT (FIX NIL)
-- ========================================================
local TPMenu = Instance.new("Frame")
TPMenu.AnchorPoint = Vector2.new(0.5, 0.5)
TPMenu.Position = UDim2.new(0.5, 0, 0.5, 0)
TPMenu.Size = UDim2.new(0, 310, 0, 330)
TPMenu.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
TPMenu.BorderSizePixel = 0
TPMenu.Visible = false
TPMenu.Active = true
TPMenu.ZIndex = 100
TPMenu.Parent = MenuGui
Instance.new("UICorner", TPMenu).CornerRadius = UDim.new(0, 12)
local TPStroke = Instance.new("UIStroke", TPMenu)
TPStroke.Color = Color3.fromRGB(70, 160, 255)
TPStroke.Thickness = 2

local TPHeader = Instance.new("TextLabel")
TPHeader.Size = UDim2.new(1, 0, 0, 36)
TPHeader.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
TPHeader.BorderSizePixel = 0
TPHeader.Text = "🏝️ DANH SÁCH ĐẢO (KÉO CUỘN)"
TPHeader.TextColor3 = Color3.fromRGB(70, 180, 255)
TPHeader.TextSize = 13
TPHeader.Font = Enum.Font.GothamBold
TPHeader.ZIndex = 101
TPHeader.Parent = TPMenu
Instance.new("UICorner", TPHeader).CornerRadius = UDim.new(0, 12)

local TPCloseBtn = Instance.new("TextButton")
TPCloseBtn.Size = UDim2.new(0, 28, 0, 28)
TPCloseBtn.Position = UDim2.new(1, -32, 0, 4)
TPCloseBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
TPCloseBtn.Text = "×"
TPCloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TPCloseBtn.TextSize = 18
TPCloseBtn.Font = Enum.Font.GothamBold
TPCloseBtn.AutoButtonColor = false
TPCloseBtn.ZIndex = 102
TPCloseBtn.Parent = TPMenu
Instance.new("UICorner", TPCloseBtn).CornerRadius = UDim.new(0, 6)

local TPScroll = Instance.new("ScrollingFrame")
TPScroll.Size = UDim2.new(1, -8, 1, -42)
TPScroll.Position = UDim2.new(0, 4, 0, 38)
TPScroll.BackgroundTransparency = 1
TPScroll.BorderSizePixel = 0
TPScroll.ScrollBarThickness = 6
TPScroll.ScrollBarImageColor3 = Color3.fromRGB(70, 160, 255)
TPScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
TPScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
TPScroll.ScrollingDirection = Enum.ScrollingDirection.Y
TPScroll.ZIndex = 101
TPScroll.Parent = TPMenu

local TPLayout = Instance.new("UIListLayout")
TPLayout.Padding = UDim.new(0, 4)
TPLayout.SortOrder = Enum.SortOrder.LayoutOrder
TPLayout.Parent = TPScroll

local function addTPItem(text, color, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -8, 0, 28)
    btn.BackgroundColor3 = color
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamBold
    btn.AutoButtonColor = false
    btn.ZIndex = 102
    btn.Parent = TPScroll
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    btn.MouseButton1Click:Connect(callback)
end

local function addSectionLabel(text, color)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -8, 0, 22)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = color or Color3.fromRGB(255, 200, 80)
    lbl.TextSize = 11
    lbl.Font = Enum.Font.GothamBold
    lbl.ZIndex = 102
    lbl.Parent = TPScroll
end

local function buildTPList()
    for _, c in ipairs(TPScroll:GetChildren()) do
        if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
    end

    addSectionLabel("── ĐI SEA NHANH ──", Color3.fromRGB(120, 255, 180))
    for label, remote in pairs(SeaRemotes) do
        addTPItem(label, Color3.fromRGB(0, 130, 170), function() invokeSea(remote) end)
    end

    addSectionLabel("── SEA 1 (KÉO CHỌN ĐẢO) ──")
    local sea1Order = {
        "Pirate Starter Island","Marine Starter Island","Jungle","Pirate Village",
        "Desert","Frozen Village","Marine Fortress","Skylands","Prison",
        "Colosseum","Magma Village","Underwater City","Upper Skylands",
        "Fountain City","Middle Town",
    }
    for _, name in ipairs(sea1Order) do
        local cf = Sea1Islands[name]
        if cf then
            addTPItem("🏝️ " .. name, Color3.fromRGB(45, 45, 55), function()
                teleportCF(cf)
                print("[NGPHU HUB TP] -> " .. name)
            end)
        end
    end

    addSectionLabel("── SEA 2 (KÉO CHỌN ĐẢO) ──")
    local sea2Names = {}
    for name, _ in pairs(Sea2Islands) do table.insert(sea2Names, name) end
    table.sort(sea2Names)
    for _, name in ipairs(sea2Names) do
        local cf = Sea2Islands[name]
        addTPItem("🏝️ " .. name, Color3.fromRGB(45, 45, 55), function() teleportCF(cf) end)
    end

    addSectionLabel("── SEA 3 (KÉO CHỌN ĐẢO) ──")
    local sea3Names = {}
    for name, _ in pairs(Sea3Islands) do table.insert(sea3Names, name) end
    table.sort(sea3Names)
    for _, name in ipairs(sea3Names) do
        local cf = Sea3Islands[name]
        addTPItem("🏝️ " .. name, Color3.fromRGB(45, 45, 55), function() teleportCF(cf) end)
    end

    local folder = Workspace:FindFirstChild(Config.IslandsFolder)
    if folder and #folder:GetChildren() > 0 then
        addSectionLabel("── WORKSPACE ISLANDS ──", Color3.fromRGB(120, 255, 180))
        for _, island in ipairs(folder:GetChildren()) do
            if island:IsA("BasePart") or island:IsA("Model") then
                addTPItem("🏝️ " .. island.Name, Color3.fromRGB(60, 60, 90), function()
                    local targetPos
                    if island:IsA("BasePart") then
                        targetPos = island.Position + Vector3.new(0, island.Size.Y/2 + 6, 0)
                    else
                        local cf, size = island:GetBoundingBox()
                        targetPos = cf.Position + Vector3.new(0, size.Y/2 + 6, 0)
                    end
                    teleportCF(CFrame.new(targetPos))
                end)
            end
        end
    end
end

TPCloseBtn.MouseButton1Click:Connect(function() TPMenu.Visible = false end)
buildTPList()

-- ========================================================
-- TOGGLES & BUTTONS
-- ========================================================
addToggle("📦 ESP",             Config.ESPEnabled,      function(v) Config.ESPEnabled = v end)
addToggle("🧊 Box ESP (∞)",     Config.BoxEnabled,      function(v) Config.BoxEnabled = v end)
addToggle("🦴 Skeleton",        Config.SkeletonEnabled, function(v) Config.SkeletonEnabled = v end)
addToggle("📏 Snapline",        Config.LineEnabled,     function(v) Config.LineEnabled = v end)
addToggle("🏷️ Level + Đảo",     Config.ShowLevel,       function(v) Config.ShowLevel = v end)
addToggle("🔢 Lọc theo Level",   Config.LevelFilter,     function(v) Config.LevelFilter = v end)
addToggle("⭕ FOV Circle",       Config.ShowFOVCircle,   function(v) Config.ShowFOVCircle = v end)
addToggle("🎯 Silent Aim (Touch/E/Z/X/C/V/F)", Config.SilentAimEnabled, function(v) Config.SilentAimEnabled = v end)
addToggle("🤖 AUTO AIM 360°",   Config.AutoAim360,      function(v) Config.AutoAim360 = v end)
addToggle("📷 CAMERA LOCK (650-750)", Config.CameraLockEnabled, function(v)
    Config.CameraLockEnabled = v
    print("[NGPHU HUB] CameraLock:", v and "BẬT" or "TẮT")
end)
addToggle("⚡ KHÔNG HỒI CHIÊU (VŨ KHÍ + TRÁI)", Config.NoCooldownEnabled, function(v)
    Config.NoCooldownEnabled = v
    if v then hookAllTools() else clearNoCooldown() end
end)
addToggle("🧢 AUTO EQUIP ACCES", Config.AutoEquipAccessories, function(v)
    Config.AutoEquipAccessories = v
    if v then autoEquipAccessories() end
end)
addToggle("🔥 AUTO ENHANCE",    Config.AutoEnhance,     function(v)
    Config.AutoEnhance = v
    if v then autoEnhance() end
end)

addButton("⚡ BẮN SILENT AIM (MOBILE)", Color3.fromRGB(255, 140, 0), function()
    silentAimFire()
end)

addButton("🏝️ TELEPORT FULL ĐẢO (MỞ LIST)", Color3.fromRGB(70, 120, 200), function()
    buildTPList()
    TPMenu.Visible = true
    print("[NGPHU HUB] Mở menu Teleport")
end)

local HintLbl = Instance.new("TextLabel")
HintLbl.Size = UDim2.new(1, -8, 0, 66)
HintLbl.BackgroundTransparency = 1
HintLbl.Text = "💡 ESP BOX ∞ (scale 2x, không clamp).\n📷 Camera Lock: tự khóa camera vào địch gần nhất Lv 650-750.\n🧢 Auto Accessories + 🔥 Auto Enhance chạy khi bật script."
HintLbl.TextColor3 = Color3.fromRGB(150, 150, 170)
HintLbl.TextSize = 11
HintLbl.Font = Enum.Font.Gotham
HintLbl.TextWrapped = true
HintLbl.TextXAlignment = Enum.TextXAlignment.Left
HintLbl.Parent = Scroll

-- ========================================================
-- DRAG HỆ THỐNG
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
                Menu.Position = UDim2.new(0, math.clamp(OpenBtn.Position.X.Offset + 65, 16, Camera.ViewportSize.X - 300), 0, 60)
            end
        end
        openStart = nil
    end
end)

local aimDrag, aimStartPos, aimStartTarget = false, nil, nil
AimBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        aimDrag = true; aimStartPos = input.Position; aimStartTarget = AimBtn.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if aimDrag and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - aimStartPos
        AimBtn.Position = UDim2.new(aimStartTarget.X.Scale, aimStartTarget.X.Offset + d.X,
            aimStartTarget.Y.Scale, aimStartTarget.Y.Offset + d.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then aimDrag = false end
end)

MinBtn.MouseButton1Click:Connect(function() Menu.Visible = false end)

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.N then
        Config.NoCooldownEnabled = not Config.NoCooldownEnabled
        if Config.NoCooldownEnabled then hookAllTools() else clearNoCooldown() end
    end
end)

print("✅ NGPHU HUB V6 đã load! ESP ∞, CameraLock, Auto Equip + Enhance")
