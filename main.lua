--[[
    ========================================================
    ♟️ ROCHESS AUTO-HINT + ANTI-BAN (Tự động - Không menu)
    ========================================================
    - Tự chạy khi load
    - Tự vẽ mũi tên hướng dẫn nước đi tốt nhất
    - Chỉ vẽ cho quân của bạn
    - Chỉ vẽ khi trận đấu đã bắt đầu
    - 🛡️ Anti-Ban: ẩn khi có dấu hiệu kiểm tra, jitter, auto-clear
    ========================================================
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ========================================================
-- ⚙️ CẤU HÌNH
-- ========================================================
local Config = {
    -- Vẽ mũi tên
    ArrowColor = Color3.fromRGB(80, 255, 170),
    ArrowTransparency = 0.35,
    ArrowThickness = 0.045,

    -- Quét
    RequirePiecesToDraw = true,
    ScanInterval = 0.6,   -- giây, mỗi vòng có jitter ±0.2

    -- Anti-Ban
    AntiBan = true,
    Debug = false,        -- tắt log để tránh ghi dấu vết

    -- Từ khoá cảnh báo (nếu game hiện các chữ này -> ẩn overlay)
    SuspiciousKeywords = {
        "anticheat", "anti-cheat", "report", "suspicious",
        "violation", "ban", "kick", "cheat", "detect",
        "flagged", "moderator", "quản trị",
    },
}

-- ========================================================
-- 🎨 OVERLAY (khởi tạo ẩn)
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("RoChessHintOverlay")
    if old then old:Destroy() end
end)

local OverlayGui = Instance.new("ScreenGui")
OverlayGui.Name = "RoChessHintOverlay"
OverlayGui.ResetOnSpawn = false
OverlayGui.IgnoreGuiInset = true
OverlayGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
OverlayGui.Enabled = false   -- 🛡️ Ẩn ban đầu, chỉ bật khi an toàn

local parentOk = pcall(function() OverlayGui.Parent = CoreGui end)
if not parentOk or not OverlayGui.Parent then
    pcall(function() OverlayGui.Parent = PlayerGui end)
end

local ArrowContainer = Instance.new("Frame")
ArrowContainer.Name = "AC"
ArrowContainer.Size = UDim2.new(1, 0, 1, 0)
ArrowContainer.BackgroundTransparency = 1
ArrowContainer.Parent = OverlayGui

-- ========================================================
-- 🧰 UTILITIES
-- ========================================================
local function log(txt)
    if Config.Debug then
        print("[RCH] " .. tostring(txt))
    end
end

local function getScreenSize()
    local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize
    if vp then return vp.X, vp.Y end
    return 1920, 1080
end

local function worldToScreen(worldPos)
    local cam = Workspace.CurrentCamera
    if not cam then return nil end
    local screenPos, onScreen = cam:WorldToViewportPoint(worldPos)
    if not onScreen then return nil end
    return Vector2.new(screenPos.X, screenPos.Y)
end

-- ========================================================
-- 🛡️ ANTI-BAN: PHÁT HIỆN KIỂM TRA
-- ========================================================
local suspiciousDetected = false

local function checkSuspiciousUI()
    local found = false
    local keywords = Config.SuspiciousKeywords

    local function scan(parent)
        if not parent or found then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj:IsA("TextLabel") or obj:IsA("TextButton") then
                local txt = obj.Text
                if txt and #txt > 0 then
                    local lower = txt:lower()
                    for _, kw in ipairs(keywords) do
                        if lower:find(kw, 1, true) then
                            found = true
                            return
                        end
                    end
                end
            end
        end
    end

    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)
    return found
end

-- ========================================================
-- ✏️ VẼ MŨI TÊN
-- ========================================================
local function createArrow(fromPos, toPos)
    local dir = (toPos - fromPos)
    local length = dir.Magnitude
    if length < 4 then return nil end
    local angle = math.atan2(dir.Y, dir.X)

    local thickness = math.max(4, length * Config.ArrowThickness)
    local arrow = Instance.new("Frame")
    arrow.Name = "A"
    arrow.AnchorPoint = Vector2.new(0, 0.5)
    arrow.Size = UDim2.new(0, length, 0, thickness)
    arrow.Position = UDim2.new(0, fromPos.X, 0, fromPos.Y)
    arrow.BackgroundColor3 = Config.ArrowColor
    arrow.BackgroundTransparency = Config.ArrowTransparency
    arrow.BorderSizePixel = 0
    arrow.Rotation = math.deg(angle)
    arrow.ZIndex = 10
    arrow.Parent = ArrowContainer

    local headSize = thickness * 3
    local head = Instance.new("Frame")
    head.Name = "H"
    head.AnchorPoint = Vector2.new(0, 0.5)
    head.Size = UDim2.new(0, headSize, 0, headSize)
    head.Position = UDim2.new(1, -headSize * 0.3, 0.5, 0)
    head.BackgroundColor3 = Config.ArrowColor
    head.BackgroundTransparency = Config.ArrowTransparency
    head.BorderSizePixel = 0
    head.Rotation = 45
    head.ZIndex = 10
    head.Parent = arrow
    return arrow
end

local function clearArrows()
    for _, child in ipairs(ArrowContainer:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
end

-- ========================================================
-- ♟️ NHẬN DIỆN QUÂN CỜ
-- ========================================================
local PieceNames = {
    "Pawn", "Rook", "Knight", "Bishop", "Queen", "King",
    "pawn", "rook", "knight", "bishop", "queen", "king",
}

local function isPiece(obj)
    local n = obj.Name
    for _, p in ipairs(PieceNames) do
        if n:find(p) then return true end
    end
    if n:lower():find("piece") then return true end
    return false
end

local function detectPieces()
    local pieces = {}
    local function scan(root)
        if not root then return end
        for _, obj in ipairs(root:GetDescendants()) do
            if obj:IsA("BasePart") or obj:IsA("Model") then
                if isPiece(obj) then
                    local pos = obj:IsA("Model") and obj:GetPivot().Position or obj.Position
                    table.insert(pieces, {
                        obj = obj,
                        name = obj.Name,
                        pos = pos,
                        isWhite = obj.Name:lower():find("white") ~= nil,
                    })
                end
            end
        end
    end
    pcall(function() scan(Workspace) end)
    return pieces
end

local function getMyColor()
    local ok, val = pcall(function()
        local rs = game:GetService("ReplicatedStorage")
        for _, obj in ipairs(rs:GetDescendants()) do
            if obj:IsA("StringValue") and obj.Name:lower():find("color") then
                local v = obj.Value:lower()
                if v:find("black") then return "black" end
                if v:find("white") then return "white" end
            end
        end
        return nil
    end)
    return ok and val or "white"
end

-- ========================================================
-- 🧠 NƯỚC ĐI TỐT NHẤT (placeholder - cắm engine vào đây)
-- ========================================================
local function getBestMove(pieces, myColor)
    local myPieces = {}
    for _, p in ipairs(pieces) do
        local isMine = (myColor == "white" and p.isWhite)
                    or (myColor == "black" and not p.isWhite)
        if isMine then table.insert(myPieces, p) end
    end
    if #myPieces == 0 then return nil end

    -- Demo: chọn pawn đầu tiên và đi 2 ô về phía trước
    for _, p in ipairs(myPieces) do
        if p.name:lower():find("pawn") then
            local forward = (myColor == "white") and Vector3.new(0, 0, -2) or Vector3.new(0, 0, 2)
            return { from = p.pos, to = p.pos + forward }
        end
    end
    return nil
end

-- ========================================================
-- 🚀 VÒNG LẶP CHÍNH
-- ========================================================
local lastDrawTime = 0
local lastMoveKey = ""

local function updateLoop()
    local now = tick()
    -- Jitter thời gian quét để tránh pattern
    local jitterInterval = Config.ScanInterval + (math.random() * 0.4 - 0.2)
    if now - lastDrawTime < jitterInterval then return end
    lastDrawTime = now

    -- 1. Kiểm tra dấu hiệu bị kiểm tra (Anti-Ban)
    if Config.AntiBan then
        local sus = checkSuspiciousUI()
        suspiciousDetected = sus
        if sus then
            clearArrows()
            OverlayGui.Enabled = false
            log("⚠️ Phát hiện dấu hiệu kiểm tra -> ẩn overlay")
            return
        end
    end

    -- 2. Nếu cửa sổ không được focus -> ẩn
    if Config.AntiBan then
        local focused = UserInputService.WindowFocused
        if not focused then
            clearArrows()
            OverlayGui.Enabled = false
            return
        end
    end

    -- 3. Quét quân cờ
    local pieces = detectPieces()

    -- 4. Trận đã bắt đầu chưa
    local matchActive = true
    if Config.RequirePiecesToDraw then
        matchActive = #pieces >= 4
    end

    if not matchActive then
        clearArrows()
        OverlayGui.Enabled = false
        return
    end

    -- 5. Lấy nước đi tốt nhất
    local myColor = getMyColor()
    local bestMove = getBestMove(pieces, myColor)
    if not bestMove then
        clearArrows()
        OverlayGui.Enabled = false
        return
    end

    -- 6. Chỉ vẽ lại khi nước đi thay đổi
    local moveKey = tostring(bestMove.from) .. "->" .. tostring(bestMove.to)
    if moveKey == lastMoveKey and OverlayGui.Enabled then
        return
    end
    lastMoveKey = moveKey

    -- 7. Vẽ mũi tên
    clearArrows()
    local from2D = worldToScreen(bestMove.from)
    local to2D = worldToScreen(bestMove.to)
    if from2D and to2D then
        OverlayGui.Enabled = true
        createArrow(from2D, to2D)
    else
        OverlayGui.Enabled = false
    end
end

RunService.RenderStepped:Connect(function()
    pcall(updateLoop)
end)

-- ========================================================
-- 🧹 DỌN DẸP KHI SCRIPT / GAME THAY ĐỔI
-- ========================================================
pcall(function()
    LocalPlayer.AncestryChanged:Connect(function()
        if not LocalPlayer:IsDescendantOf(game) then
            clearArrows()
            OverlayGui:Destroy()
        end
    end)
end)

pcall(function()
    game:GetService("ScriptContext").Error:Connect(function()
        -- Nếu script bị lỗi (bị flag), ẩn nhanh để tránh bị chụp ảnh
        clearArrows()
        OverlayGui.Enabled = false
    end)
end)

log("✅ RoChess Auto-Hint + Anti-Ban đã tự kích hoạt!")
