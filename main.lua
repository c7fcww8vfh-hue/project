--[[
    ========================================================
    🛠️ NGHU HUB - PROJETO REMASTERIZADO v3
    ========================================================
    - Menu NGHU HUB hình chữ nhật ~ màn hình iPhone 12 (bé hơn)
    - ESP All (Box + Skeleton + Snapline) chuẩn tọa độ
    - ESP Trái Ác Quỷ (Devil Fruit) toàn bản đồ
    - Sửa Lv.0 (hỗ trợ Nivel / Nível / "750 (MAX)")
    - Teleport 15 đảo Sea 1 + Workspace.Islands (vị trí đứng được)
    - FOV Circle + Silent Aim không xoay Camera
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
    ESPEnabled        = true,
    BoxEnabled        = true,
    SkeletonEnabled   = true,
    LineEnabled       = true,
    ShowLevel         = true,
    ShowIsland        = true,
    ShowFOVCircle     = true,
    FruitESPEnabled   = true,
    LevelFilter       = true, -- lọc 650-750
    MinLevel          = 650,
    MaxLevel          = 750,

    SilentAimEnabled  = true,
    AimbotFOV         = 360,
    AimbotRange       = 10000, -- tầm aim rộng

    ColorBox          = Color3.fromRGB(255, 60, 60),
    ColorAlly         = Color3.fromRGB(70, 255, 160),
    ColorSkeleton     = Color3.fromRGB(255, 255, 255),
    ColorLine         = Color3.fromRGB(255, 255, 0),
    ColorText         = Color3.fromRGB(255, 255, 255),
    ColorFOV          = Color3.fromRGB(255, 60, 60),
    ColorFruit        = Color3.fromRGB(255, 180, 0),
}

-- ========================================================
-- OVERLAY
-- ========================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "NGPHUHUB_Overlay"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = false -- khớp WorldToViewportPoint
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local ESPContainer = Instance.new("Frame")
ESPContainer.Size = UDim2.new(1, 0, 1, 0)
ESPContainer.BackgroundTransparency = 1
ESPContainer.Parent = ScreenGui

-- FOV Circle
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
    local radius = (Config.AimbotFOV / 360) * (minDim * 0.72)
    fovCircle.Size = UDim2.fromOffset(radius * 2, radius * 2)
    fovCircle.Visible = true
end

-- ========================================================
-- HELPERS
-- ========================================================
local function getRoot(plr)
    local char = plr.Character
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("UpperTorso")
        or char:FindFirstChild("Torso")
end

local function parseNum(v)
    if type(v) == "number" then
        if v > 0 then return v end
        return nil
    end
    if type(v) == "string" then
        local d = v:match("%d+")
        if d then
            local n = tonumber(d)
            if n and n > 0 then return n end
        end
    end
    return nil
end

local function isLevelKey(k)
    local s = tostring(k):lower()
    return s:find("level") or s:find("lvl") or s:find("nivel")
        or s:find("nível") or s:find("cấp") or s:find("lv")
end

-- Lấy Level cực kỳ chuẩn (xử lý cả "750 (MAX)" / Nivel / Nível)
local function getLevel(plr)
    -- 1. Descendants ValueBase trong Player (leaderstats, Nivel, Level...)
    for _, d in ipairs(plr:GetDescendants()) do
        if d:IsA("ValueBase") and isLevelKey(d.Name) then
            local n = parseNum(d.Value)
            if n then return n end
        end
    end

    -- 2. Attributes của Player
    for k, v in pairs(plr:GetAttributes()) do
        if isLevelKey(k) then
            local n = parseNum(v)
            if n then return n end
        end
    end

    -- 3. Character: attributes + ValueBase + TextLabel / BillboardGui trên đầu
    local char = plr.Character
    if char then
        for k, v in pairs(char:GetAttributes()) do
            if isLevelKey(k) then
                local n = parseNum(v)
                if n then return n end
            end
        end
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("ValueBase") and isLevelKey(d.Name) then
                local n = parseNum(d.Value)
                if n then return n end
            elseif d:IsA("TextLabel") then
                local txt = tostring(d.Text)
                if txt:lower():find("lv") or txt:lower():find("nivel") or txt:lower():find("nível") then
                    local n = parseNum(txt)
                    if n then return n end
                end
            end
        end
    end

    -- 4. PlayerGui (HUD hiển thị "Lv. 750 (MAX)")
    local pg = plr:FindFirstChildOfClass("PlayerGui")
    if pg then
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("TextLabel") then
                local txt = tostring(d.Text)
                if txt:lower():find("lv") or txt:lower():find("nivel") or txt:lower():find("nível") then
                    local n = parseNum(txt)
                    if n then return n end
                end
            end
        end
    end

    return 0
end

-- ========================================================
-- ESP BOX CHUẨN (từ toàn bộ bộ phận cơ thể)
-- ========================================================
local function getBodyCorners(char)
    local corners = {}
    local bodyNames = {
        "Head","Torso","UpperTorso","LowerTorso",
        "Left Arm","Right Arm","Left Leg","Right Leg",
        "LeftUpperArm","LeftLowerArm","LeftHand",
        "RightUpperArm","RightLowerArm","RightHand",
        "LeftUpperLeg","LeftLowerLeg","LeftFoot",
        "RightUpperLeg","RightLowerLeg","RightFoot",
    }
    for _, n in ipairs(bodyNames) do
        local p = char:FindFirstChild(n)
        if p and p:IsA("BasePart") then
            local cf, sz = p.CFrame, p.Size
            local h = sz / 2
            for _, sx in ipairs({-1, 1}) do
                for _, sy in ipairs({-1, 1}) do
                    for _, sz2 in ipairs({-1, 1}) do
                        table.insert(corners, cf * Vector3.new(sx*h.X, sy*h.Y, sz2*h.Z))
                    end
                end
            end
        end
    end
    if #corners == 0 then
        local root = getRoot(char)
        if root then
            local p, s = root.Position, Vector3.new(2, 5, 2)
            for _, o in ipairs({
                Vector3.new(-1,-0.5,-1), Vector3.new(1,-0.5,-1),
                Vector3.new(-1, 0.5,-1), Vector3.new(1, 0.5,-1),
                Vector3.new(-1,-0.5, 1), Vector3.new(1,-0.5, 1),
                Vector3.new(-1, 0.5, 1), Vector3.new(1, 0.5, 1),
            }) do
                table.insert(corners, p + o * s)
            end
        end
    end
    return corners
end

local function projectBoxFromCorners(corners)
    if not corners or #corners == 0 then return nil end
    local vp = Camera.ViewportSize
    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    local any = false

    for _, c in ipairs(corners) do
        local sp = Camera:WorldToViewportPoint(c)
        if sp.Z > 0 then
            any = true
            if sp.X < minX then minX = sp.X end
            if sp.Y < minY then minY = sp.Y end
            if sp.X > maxX then maxX = sp.X end
            if sp.Y > maxY then maxY = sp.Y end
        end
    end

    if not any then return nil end

    minX = math.clamp(minX, 0, vp.X)
    minY = math.clamp(minY, 0, vp.Y)
    maxX = math.clamp(maxX, 0, vp.X)
    maxY = math.clamp(maxY, 0, vp.Y)
    if maxX - minX < 2 or maxY - minY < 2 then return nil end
    return minX, minY, maxX, maxY
end

-- ========================================================
-- SKELETON & LINE CHUẨN
-- ========================================================
local function getSkeletonPairs(char)
    local list = {}
    local function add(a, b)
        local pa, pb = char:FindFirstChild(a), char:FindFirstChild(b)
        if pa and pb and pa:IsA("BasePart") and pb:IsA("BasePart") then
            table.insert(list, { pa, pb })
        end
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum.RigType == Enum.HumanoidRigType.R6 then
        add("Head","Torso")
        add("Torso","Left Arm"); add("Torso","Right Arm")
        add("Torso","Left Leg"); add("Torso","Right Leg")
    else
        add("Head","UpperTorso"); add("UpperTorso","LowerTorso")
        add("UpperTorso","LeftUpperArm"); add("LeftUpperArm","LeftLowerArm"); add("LeftLowerArm","LeftHand")
        add("UpperTorso","RightUpperArm"); add("RightUpperArm","RightLowerArm"); add("RightLowerArm","RightHand")
        add("LowerTorso","LeftUpperLeg"); add("LeftUpperLeg","LeftLowerLeg"); add("LeftLowerLeg","LeftFoot")
        add("LowerTorso","RightUpperLeg"); add("RightUpperLeg","RightLowerLeg"); add("RightLowerLeg","RightFoot")
    end
    return list
end

-- Vẽ line bằng trung điểm + AnchorPoint(0.5,0.5) -> không bao giờ lệch
local function drawLine(parent, p1, p2, color, thickness)
    local dir = p2 - p1
    local len = dir.Magnitude
    if len < 1 then return end
    local mid = (p1 + p2) / 2
    local line = Instance.new("Frame")
    line.AnchorPoint = Vector2.new(0.5, 0.5)
    line.Size = UDim2.fromOffset(len, thickness or 1.5)
    line.Position = UDim2.fromOffset(mid.X, mid.Y)
    line.BackgroundColor3 = color
    line.BorderSizePixel = 0
    line.Rotation = math.deg(math.atan2(dir.Y, dir.X))
    line.ZIndex = 4
    line.Parent = parent
end

local function isInFOV(pos)
    if Config.AimbotFOV >= 360 then return true end
    local camPos = Camera.CFrame.Position
    local dir = pos - camPos
    if dir.Magnitude < 0.01 then return true end
    local dot = math.clamp(Camera.CFrame.LookVector:Dot(dir.Unit), -1, 1)
    return math.deg(math.acos(dot)) <= Config.AimbotFOV / 2
end

-- ========================================================
-- ISLAND NAME
-- ========================================================
local function getIslandName(plr)
    if not Config.ShowIsland then return "" end
    local root = getRoot(plr)
    if not root then return "" end
    -- Tìm trong biển đảo (nếu game có folder)
    for _, obj in ipairs(Workspace:GetChildren()) do
        if obj:IsA("Model") or obj:IsA("BasePart") then
            local n = obj.Name:lower()
            if n:find("island") or n:find("village") or n:find("town")
            or n:find("jungle") or n:find("desert") or n:find("skyland") then
                local ok, inside = pcall(function()
                    if obj:IsA("BasePart") then
                        local lp = obj.CFrame:PointToObjectSpace(root.Position)
                        local h = obj.Size / 2
                        return math.abs(lp.X) <= h.X+30 and math.abs(lp.Z) <= h.Z+30
                    else
                        local cf, sz = obj:GetBoundingBox()
                        local lp = cf:PointToObjectSpace(root.Position)
                        local h = sz / 2
                        return math.abs(lp.X) <= h.X+30 and math.abs(lp.Z) <= h.Z+30
                    end
                end)
                if ok and inside then return obj.Name end
            end
        end
    end
    return ""
end

-- ========================================================
-- ESP PLAYER OBJECTS
-- ========================================================
local ESPObjects = {}

local function createESP(plr)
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
    skeleton.Size = UDim2.new(1,0,1,0)
    skeleton.BackgroundTransparency = 1
    skeleton.ZIndex = 4
    skeleton.Parent = ESPContainer

    local lineC = Instance.new("Frame")
    lineC.Size = UDim2.new(1,0,1,0)
    lineC.BackgroundTransparency = 1
    lineC.ZIndex = 3
    lineC.Parent = ESPContainer

    ESPObjects[plr] = {
        box = box, stroke = stroke,
        nameLbl = nameLbl, infoLbl = infoLbl,
        healthBg = healthBg, healthBar = healthBar,
        skeleton = skeleton, lineC = lineC,
    }
end

local function removeESP(plr)
    local o = ESPObjects[plr]
    if o then
        o.box:Destroy(); o.skeleton:Destroy(); o.lineC:Destroy()
    end
    ESPObjects[plr] = nil
end

-- ========================================================
-- ESP TRÁI ÁC QUỶ (DEVIL FRUIT)
-- ========================================================
local FruitESPObjects = {}

local FRUIT_KEYWORDS = {
    "fruit","fruta","diabo","akuma","blox fruit","devil fruit",
    "gomu","mera","hie","suna","pika","goro","ito","zushi","magu","gura",
    "hito","suke","mochi","ope","kage","yomi","horo","tori","kilo","bomb",
    "smoke","flame","ice","sand","light","dark","quake","rubber","portal",
    "dragon","spirit","shadow","control","venom","blade","gas","sound",
    "spider","love","magnet","bird","revive","barrier","diamond","spring",
    "chop","spike","eagle","mammoth","leopard","phoenix","pain","dough",
    "rumble","paw","string","door","buddha","gravity","no mi","fruto",
}

local function isFruitObject(obj)
    local n = obj.Name:lower()
    for _, kw in ipairs(FRUIT_KEYWORDS) do
        if n:find(kw, 1, true) then return true end
    end
    -- Kiểm tra ProximityPrompt text
    local pp = obj:FindFirstChildOfClass("ProximityPrompt")
    if pp then
        local act = (pp.ActionText or ""):lower()
        local objTxt = (pp.ObjectText or ""):lower()
        if act:find("pegar") or act:find("pick") or act:find("collect")
        or objTxt:find("fruta") or objTxt:find("fruit") then
            return true
        end
    end
    return false
end

local function createFruitESP(obj, pos)
    local box = Instance.new("Frame")
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.ZIndex = 7
    box.Parent = ESPContainer
    local stroke = Instance.new("UIStroke", box)
    stroke.Color = Config.ColorFruit
    stroke.Thickness = 2

    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = Config.ColorFruit
    lbl.TextSize = 12
    lbl.Font = Enum.Font.GothamBold
    lbl.TextStrokeTransparency = 0.2
    lbl.TextXAlignment = Enum.TextXAlignment.Center
    lbl.ZIndex = 8
    lbl.Parent = box

    FruitESPObjects[obj] = { box = box, stroke = stroke, lbl = lbl }
end

local function removeFruitESP(obj)
    local o = FruitESPObjects[obj]
    if o and o.box then o.box:Destroy() end
    FruitESPObjects[obj] = nil
end

local function updateFruitESP()
    if not Config.FruitESPEnabled then
        for _, o in pairs(FruitESPObjects) do
            if o.box then o.box.Visible = false end
        end
        return
    end

    -- Quét tất cả vật thể trong Workspace (không giới hạn khoảng cách)
    local activeSet = {}
    local localPos = (getRoot(LocalPlayer) and getRoot(LocalPlayer).Position) or Camera.CFrame.Position

    for _, obj in ipairs(Workspace:GetDescendants()) do
        if (obj:IsA("Model") or obj:IsA("Tool") or obj:IsA("BasePart")) and isFruitObject(obj) then
            local pos
            if obj:IsA("Model") then
                pos = obj:GetPivot().Position
            elseif obj:IsA("BasePart") then
                pos = obj.Position
            elseif obj:IsA("Tool") then
                local handle = obj:FindFirstChild("Handle")
                pos = handle and handle.Position or nil
            end
            if pos then
                activeSet[obj] = true
                if not FruitESPObjects[obj] then
                    createFruitESP(obj, pos)
                end
                local data = FruitESPObjects[obj]
                local sp = Camera:WorldToViewportPoint(pos)
                if sp.Z > 0 then
                    local dist = (pos - localPos).Magnitude
                    -- Hộp nhỏ quanh quả
                    local boxSize = 44
                    data.box.Visible = true
                    data.box.Size = UDim2.fromOffset(boxSize, boxSize)
                    data.box.Position = UDim2.fromOffset(sp.X - boxSize/2, sp.Y - boxSize/2)
                    data.lbl.Size = UDim2.new(1, 100, 0, 16)
                    data.lbl.Position = UDim2.new(0, -50, 0, -18)
                    data.lbl.Text = string.format("🥭 %s [%.0fm]", obj.Name, dist)
                else
                    data.box.Visible = false
                end
            end
        end
    end

    -- Dọn object đã bị xóa
    for obj, _ in pairs(FruitESPObjects) do
        if not activeSet[obj] or not obj.Parent then
            removeFruitESP(obj)
        end
    end
end

-- ========================================================
-- RENDER LOOP (ESP)
-- ========================================================
RunService.RenderStepped:Connect(function()
    updateFOVCircle()
    updateFruitESP()

    local vp = Camera.ViewportSize
    local cx, cy = vp.X / 2, vp.Y / 2

    for _, plr in ipairs(Players:GetPlayers()) do
        local obj = ESPObjects[plr]
        if plr == LocalPlayer or not Config.ESPEnabled then
            if obj then
                obj.box.Visible = false
                obj.skeleton.Visible = false
                for _, c in ipairs(obj.lineC:GetChildren()) do
                    if c:IsA("Frame") then c:Destroy() end
                end
            end
            continue
        end

        local char = plr.Character
        local hum  = char and char:FindFirstChildOfClass("Humanoid")
        local lvl  = getLevel(plr)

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
            createESP(plr)
            obj = ESPObjects[plr]
        end

        -- BOX CHUẨN
        local corners = getBodyCorners(char)
        local minX, minY, maxX, maxY = projectBoxFromCorners(corners)
        if minX and Config.BoxEnabled then
            local w, h = maxX - minX, maxY - minY
            obj.box.Visible = true
            obj.box.Position = UDim2.fromOffset(minX, minY)
            obj.box.Size = UDim2.fromOffset(w, h)

            obj.nameLbl.Position = UDim2.new(0, -40, 0, -20)
            obj.nameLbl.Size = UDim2.new(0, w + 80, 0, 16)
            obj.nameLbl.Text = plr.Name

            local lvlText = Config.ShowLevel and ("Lv." .. tostring(lvl)) or ""
            local islandText = Config.ShowIsland and getIslandName(plr) or ""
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

        -- SKELETON
        for _, c in ipairs(obj.skeleton:GetChildren()) do
            if c:IsA("Frame") then c:Destroy() end
        end
        if Config.SkeletonEnabled then
            obj.skeleton.Visible = true
            for _, pair in ipairs(getSkeletonPairs(char)) do
                local p1 = Camera:WorldToViewportPoint(pair[1].Position)
                local p2 = Camera:WorldToViewportPoint(pair[2].Position)
                if p1.Z > 0 and p2.Z > 0 then
                    drawLine(obj.skeleton, Vector2.new(p1.X, p1.Y), Vector2.new(p2.X, p2.Y),
                        Config.ColorSkeleton, 1.5)
                end
            end
        else
            obj.skeleton.Visible = false
        end

        -- SNAPLINE (tâm màn hình -> đầu)
        for _, c in ipairs(obj.lineC:GetChildren()) do
            if c:IsA("Frame") then c:Destroy() end
        end
        if Config.LineEnabled then
            local head = char:FindFirstChild("Head") or getRoot(plr)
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

Players.PlayerRemoving:Connect(function(plr)
    removeESP(plr)
end)

-- ========================================================
-- SILENT AIM 360° (KHÔNG XOAY CAMERA)
-- ========================================================
local function findBestTarget()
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
                local dist = (targetPos - (myRoot and myRoot.Position or camPos)).Magnitude
                if dist <= Config.AimbotRange and isInFOV(targetPos) then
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

local function silentAimFire()
    if not Config.SilentAimEnabled then return end
    local target = findBestTarget()
    if not target then
        print("[NGPHU HUB] Không có target trong FOV " .. Config.AimbotFOV .. "°")
        return
    end

    local myChar = LocalPlayer.Character
    local myRoot = getRoot(LocalPlayer)
    local tChar = target.Character
    local tHead = tChar and (tChar:FindFirstChild("Head") or getRoot(target))
    if not myRoot or not tHead then return end

    local savedCamCF = Camera.CFrame

    -- Quay hướng nhân vật về target, không xoay camera
    myRoot.CFrame = CFrame.lookAt(myRoot.Position, Vector3.new(
        tHead.Position.X, myRoot.Position.Y, tHead.Position.Z
    ))

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { myChar }
    local dir = (tHead.Position - myRoot.Position).Unit
    local hit = Workspace:Raycast(myRoot.Position, dir * Config.AimbotRange, params)

    if hit and hit.Instance and hit.Instance:IsDescendantOf(tChar) then
        print(string.format("[NGPHU HUB ✅ HIT] %s | Lv.%d | %.0f studs | FOV %d°",
            target.Name, getLevel(target), (tHead.Position - myRoot.Position).Magnitude, Config.AimbotFOV))
    else
        print(string.format("[NGPHU HUB ⚠️ MISS] %s", target.Name))
    end

    task.wait()
    Camera.CFrame = savedCamCF
end

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.E
    or input.KeyCode == Enum.KeyCode.Z
    or input.KeyCode == Enum.KeyCode.X
    or input.KeyCode == Enum.KeyCode.C
    or input.KeyCode == Enum.KeyCode.V
    or input.KeyCode == Enum.KeyCode.F then
        if Config.SilentAimEnabled then
            silentAimFire()
        end
    end
end)

-- ========================================================
-- TELEPORT 15 ĐẢO SEA 1 (VỊ TRÍ ĐỨNG ĐƯỢC)
-- ========================================================
local SEA1_LIST = {
    { name = "Pirate Starter Island", pos = Vector3.new(979.8,   16.5,   1429.0) },
    { name = "Marine Starter Island", pos = Vector3.new(-2566.4,  6.9,   2045.3) },
    { name = "Jungle",                pos = Vector3.new(-1612.8, 36.9,    149.1) },
    { name = "Pirate Village",        pos = Vector3.new(-1181.3,  4.8,   3803.5) },
    { name = "Desert",                pos = Vector3.new(-1404.4, 45.5,   4775.5) },
    { name = "Frozen Village",        pos = Vector3.new(1154.7,  76.2,  -1319.9) },
    { name = "Marine Fortress",       pos = Vector3.new(-5041.9, 47.2,  -8076.6) },
    { name = "Skylands",              pos = Vector3.new(-4619.5,199.1,  -1941.2) },
    { name = "Prison",                pos = Vector3.new(4899.2,  22.7,   2610.5) },
    { name = "Colosseum",             pos = Vector3.new(-1417.4,212.4,  -2885.3) },
    { name = "Magma Village",         pos = Vector3.new(-5215.6, 33.2,  -4473.8) },
    { name = "Underwater City",       pos = Vector3.new(6098.2,-1439.5, -1682.5) },
    { name = "Upper Skylands",        pos = Vector3.new(-7860.0,553.5,  -5580.0) },
    { name = "Fountain City",         pos = Vector3.new(5242.0,  35.2,   4045.3) },
    { name = "Middle Town",           pos = Vector3.new(-690.3,  15.1,   1582.2) },
}

local function teleportTo(pos)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    root.AssemblyLinearVelocity = Vector3.zero
    root.CFrame = CFrame.new(pos + Vector3.new(0, 5, 0))
end

-- ========================================================
-- MENU NGHU HUB (HÌNH CHỮ NHẬT ~ IPHONE 12 NHƯNG BÉ HƠN)
-- ========================================================
local MenuGui = Instance.new("ScreenGui")
MenuGui.Name = "NGPHU_HUB_Menu"
MenuGui.ResetOnSpawn = false
MenuGui.IgnoreGuiInset = false
MenuGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local OpenBtn = Instance.new("TextButton")
OpenBtn.Size = UDim2.fromOffset(52, 52)
OpenBtn.Position = UDim2.fromOffset(16, 160)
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

-- Kích thước menu gần bằng iPhone 12 (390x844) nhưng bé hơn (~340x670)
local function getMenuSize()
    local vp = Camera.ViewportSize
    local w = math.min(345, vp.X * 0.88)
    local h = math.min(690, vp.Y * 0.80)
    return UDim2.fromOffset(w, h)
end

local Menu = Instance.new("Frame")
Menu.Size = getMenuSize()
Menu.AnchorPoint = Vector2.new(0.5, 0.5)
Menu.Position = UDim2.new(0.5, 0, 0.5, 0)
Menu.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
Menu.BorderSizePixel = 0
Menu.Visible = false
Menu.Active = true
Menu.Parent = MenuGui
Instance.new("UICorner", Menu).CornerRadius = UDim.new(0, 14)
local MenuStroke = Instance.new("UIStroke", Menu)
MenuStroke.Color = Color3.fromRGB(255, 45, 45)
MenuStroke.Thickness = 1.5
MenuStroke.Transparency = 0.3

local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 42)
Header.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
Header.BorderSizePixel = 0
Header.Parent = Menu
Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 14)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -50, 1, 0)
Title.Position = UDim2.new(0, 14, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "NGPHU HUB"
Title.TextColor3 = Color3.fromRGB(255, 80, 80)
Title.TextSize = 15
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.fromOffset(28, 28)
MinBtn.Position = UDim2.new(1, -34, 0, 7)
MinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
MinBtn.Text = "—"
MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.TextSize = 16
MinBtn.Font = Enum.Font.GothamBold
MinBtn.AutoButtonColor = false
MinBtn.Parent = Header
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

-- ScrollingFrame để cuộn lên/xuống
local Scroll = Instance.new("ScrollingFrame")
Scroll.Size = UDim2.new(1, -8, 1, -46)
Scroll.Position = UDim2.fromOffset(4, 44)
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

local function addToggle(label, default, cb)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -8, 0, 36)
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
        if cb then cb(state) end
    end)
end

local function addButton(label, color, cb)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -8, 0, 36)
    btn.BackgroundColor3 = color
    btn.Text = label
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamBold
    btn.AutoButtonColor = false
    btn.Parent = Scroll
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    btn.MouseButton1Click:Connect(cb)
end

addToggle("📦 ESP Người Chơi (ALL)", Config.ESPEnabled, function(v) Config.ESPEnabled = v end)
addToggle("🧊 Box ESP",              Config.BoxEnabled, function(v) Config.BoxEnabled = v end)
addToggle("🦴 Skeleton",             Config.SkeletonEnabled, function(v) Config.SkeletonEnabled = v end)
addToggle("📏 Snapline",             Config.LineEnabled, function(v) Config.LineEnabled = v end)
addToggle("🥭 ESP Trái Ác Quỷ (ALL)",Config.FruitESPEnabled, function(v) Config.FruitESPEnabled = v end)
addToggle("🏷️ Level + Đảo",          Config.ShowLevel, function(v) Config.ShowLevel = v end)
addToggle("🔢 Lọc Level 650-750",    Config.LevelFilter, function(v) Config.LevelFilter = v end)
addToggle("⭕ FOV Circle",            Config.ShowFOVCircle, function(v) Config.ShowFOVCircle = v end)
addToggle("🎯 Silent Aim (E/Z/X/C/V/F)", Config.SilentAimEnabled, function(v) Config.SilentAimEnabled = v end)

addButton("⚡ BẮN SILENT AIM (MOBILE)", Color3.fromRGB(255, 140, 0), function()
    silentAimFire()
end)

-- FOV label + adjust
local FOVLabel = Instance.new("TextLabel")
FOVLabel.Size = UDim2.new(1, -8, 0, 22)
FOVLabel.BackgroundTransparency = 1
FOVLabel.Text = "FOV: " .. Config.AimbotFOV .. "°"
FOVLabel.TextColor3 = Color3.fromRGB(255, 200, 80)
FOVLabel.TextSize = 12
FOVLabel.Font = Enum.Font.GothamBold
FOVLabel.Parent = Scroll

local function updateFOVLabel()
    FOVLabel.Text = "FOV: " .. Config.AimbotFOV .. "°"
end

local FOVRow = Instance.new("Frame")
FOVRow.Size = UDim2.new(1, -8, 0, 32)
FOVRow.BackgroundTransparency = 1
FOVRow.Parent = Scroll

local FOVMinus = Instance.new("TextButton")
FOVMinus.Size = UDim2.new(0.5, -4, 1, 0)
FOVMinus.BackgroundColor3 = Color3.fromRGB(180, 60, 60)
FOVMinus.Text = "−30°"
FOVMinus.TextColor3 = Color3.fromRGB(255, 255, 255)
FOVMinus.TextSize = 13
FOVMinus.Font = Enum.Font.GothamBold
FOVMinus.AutoButtonColor = false
FOVMinus.Parent = FOVRow
Instance.new("UICorner", FOVMinus).CornerRadius = UDim.new(0, 8)

local FOVPlus = Instance.new("TextButton")
FOVPlus.Size = UDim2.new(0.5, -4, 1, 0)
FOVPlus.Position = UDim2.new(0.5, 4, 0, 0)
FOVPlus.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
FOVPlus.Text = "+30°"
FOVPlus.TextColor3 = Color3.fromRGB(255, 255, 255)
FOVPlus.TextSize = 13
FOVPlus.Font = Enum.Font.GothamBold
FOVPlus.AutoButtonColor = false
FOVPlus.Parent = FOVRow
Instance.new("UICorner", FOVPlus).CornerRadius = UDim.new(0, 8)

FOVMinus.MouseButton1Click:Connect(function()
    Config.AimbotFOV = math.clamp(Config.AimbotFOV - 30, 10, 360)
    updateFOVLabel()
end)
FOVPlus.MouseButton1Click:Connect(function()
    Config.AimbotFOV = math.clamp(Config.AimbotFOV + 30, 10, 360)
    updateFOVLabel()
end)

-- Nút mở list Teleport
local TPOpenBtn = Instance.new("TextButton")
TPOpenBtn.Size = UDim2.new(1, -8, 0, 38)
TPOpenBtn.BackgroundColor3 = Color3.fromRGB(70, 120, 200)
TPOpenBtn.Text = "🏝️ TELEPORT ĐẢO (SEA 1)"
TPOpenBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TPOpenBtn.TextSize = 13
TPOpenBtn.Font = Enum.Font.GothamBold
TPOpenBtn.AutoButtonColor = false
TPOpenBtn.Parent = Scroll
Instance.new("UICorner", TPOpenBtn).CornerRadius = UDim.new(0, 8)

local HintLbl = Instance.new("TextLabel")
HintLbl.Size = UDim2.new(1, -8, 0, 56)
HintLbl.BackgroundTransparency = 1
HintLbl.Text = "💡 ESP phạm vi ALL. Fruit ESP quét toàn map.\nSilent Aim không xoay Camera.\nKéo danh sách lên/xuống để xem thêm."
HintLbl.TextColor3 = Color3.fromRGB(150, 150, 170)
HintLbl.TextSize = 11
HintLbl.Font = Enum.Font.Gotham
HintLbl.TextWrapped = true
HintLbl.TextXAlignment = Enum.TextXAlignment.Left
HintLbl.Parent = Scroll

-- ========================================================
-- SUB-MENU TELEPORT (DANH SÁCH 15 ĐẢO)
-- ========================================================
local TPMenu = Instance.new("Frame")
TPMenu.Size = UDim2.fromOffset(230, 460)
TPMenu.AnchorPoint = Vector2.new(0.5, 0.5)
TPMenu.Position = UDim2.new(0.5, 0, 0.5, 0)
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
TPHeader.Text = "🏝️ DANH SÁCH ĐẢO SEA 1"
TPHeader.TextColor3 = Color3.fromRGB(70, 160, 255)
TPHeader.TextSize = 13
TPHeader.Font = Enum.Font.GothamBold
TPHeader.Parent = TPMenu
Instance.new("UICorner", TPHeader).CornerRadius = UDim.new(0, 12)

local TPCloseBtn = Instance.new("TextButton")
TPCloseBtn.Size = UDim2.fromOffset(26, 26)
TPCloseBtn.Position = UDim2.new(1, -32, 0, 5)
TPCloseBtn.BackgroundColor3 = Color3.fromRGB(180, 60, 60)
TPCloseBtn.Text = "×"
TPCloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TPCloseBtn.TextSize = 16
TPCloseBtn.Font = Enum.Font.GothamBold
TPCloseBtn.AutoButtonColor = false
TPCloseBtn.Parent = TPMenu
Instance.new("UICorner", TPCloseBtn).CornerRadius = UDim.new(0, 6)

local TPScroll = Instance.new("ScrollingFrame")
TPScroll.Size = UDim2.new(1, -8, 1, -44)
TPScroll.Position = UDim2.fromOffset(4, 40)
TPScroll.BackgroundTransparency = 1
TPScroll.BorderSizePixel = 0
TPScroll.ScrollBarThickness = 4
TPScroll.ScrollBarImageColor3 = Color3.fromRGB(70, 160, 255)
TPScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
TPScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
TPScroll.Parent = TPMenu

local TPLayout = Instance.new("UIListLayout")
TPLayout.Padding = UDim.new(0, 4)
TPLayout.SortOrder = Enum.SortOrder.LayoutOrder
TPLayout.Parent = TPScroll

local function addTPItem(text, color, cb)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -8, 0, 30)
    btn.BackgroundColor3 = color
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 12
    btn.Font = Enum.Font.Gotham
    btn.AutoButtonColor = false
    btn.Parent = TPScroll
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    btn.MouseButton1Click:Connect(cb)
end

local function buildTPList()
    for _, c in ipairs(TPScroll:GetChildren()) do
        if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
    end

    -- 15 đảo Sea 1 theo yêu cầu
    for _, entry in ipairs(SEA1_LIST) do
        addTPItem(entry.name, Color3.fromRGB(45, 45, 55), function()
            teleportTo(entry.pos)
        end)
    end

    -- Bonus: Workspace.Islands nếu game có folder
    local folder = Workspace:FindFirstChild("Islands")
    if folder and #folder:GetChildren() > 0 then
        local lblW = Instance.new("TextLabel")
        lblW.Size = UDim2.new(1, -8, 0, 22)
        lblW.BackgroundTransparency = 1
        lblW.Text = "── WORKSPACE ISLANDS ──"
        lblW.TextColor3 = Color3.fromRGB(120, 255, 180)
        lblW.TextSize = 11
        lblW.Font = Enum.Font.GothamBold
        lblW.Parent = TPScroll

        for _, island in ipairs(folder:GetChildren()) do
            if island:IsA("BasePart") or island:IsA("Model") then
                addTPItem("🏝️ " .. island.Name, Color3.fromRGB(60, 60, 90), function()
                    local pos
                    if island:IsA("BasePart") then
                        pos = island.Position + Vector3.new(0, island.Size.Y / 2, 0)
                    else
                        local cf, sz = island:GetBoundingBox()
                        pos = cf.Position + Vector3.new(0, sz.Y / 2, 0)
                    end
                    teleportTo(pos)
                end)
            end
        end
    end
end

TPCloseBtn.MouseButton1Click:Connect(function() TPMenu.Visible = false end)

-- ========================================================
-- DRAG
-- ========================================================
local function makeDrag(handle, target)
    local dragging, startPos, startTarget = false, nil, nil
    handle.InputBegan:Connect(function(input)
        if input.UserType == Enum.UserInputType.MouseButton1
        or input.UserType == Enum.UserInputType.Touch then
            dragging = true
            startPos = input.Position
            startTarget = target.Position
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
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

makeDrag(Header, Menu)
makeDrag(TPHeader, TPMenu)

local dragBtn, startPosB, startTargetB = false, nil, nil
OpenBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragBtn = true
        startPosB = input.Position
        startTargetB = OpenBtn.Position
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
    or input.UserInputType == Enum.UserInputType.Touch then
        dragBtn = false
    end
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
                Menu.Size = getMenuSize()
                buildTPList()
            end
        end
        openStart = nil
    end
end)

TPOpenBtn.MouseButton1Click:Connect(function()
    buildTPList()
    TPMenu.Visible = not TPMenu.Visible
end)

MinBtn.MouseButton1Click:Connect(function()
    Menu.Visible = false
end)

print("✅ NGHU HUB v3 đã load!")
print("   - Menu hình chữ nhật ~ iPhone 12 (bé hơn), có cuộn")
print("   - ESP chuẩn toàn bản đồ + ESP Trái Ác Quỷ")
print("   - Teleport 15 đảo Sea 1 + Workspace.Islands")
