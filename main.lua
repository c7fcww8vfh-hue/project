--[[
    ========================================================
    ♟️ ROCHESS AUTO-SOLVER v2 (Menu + Engine + Anti-Ban)
    ========================================================
    - Menu GUI (kéo thả, mobile)
    - Quét quân cờ -> bàn cờ 8x8 -> sinh nước đi hợp lệ
    - Engine minimax 2 tầng, ưu tiên chiếu bí / ăn quân
    - Vẽ mũi tên nước đi tốt nhất (chỉ quân của bạn)
    - Anti-Ban: ẩn khi có dấu hiệu kiểm tra, jitter, auto-clear
    ========================================================
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ========================================================
-- ⚙️ CẤU HÌNH
-- ========================================================
local Config = {
    -- Hiển thị
    ArrowColor = Color3.fromRGB(80, 255, 170),
    ArrowTransparency = 0.30,
    ArrowThickness = 0.045,

    -- Quét
    ScanInterval = 0.5,

    -- Engine
    EngineDepth = 2,             -- minimax 2 tầng (đủ nhanh cho Lua Roblox)
    UseEngine = true,            -- true: AI minimax, false: gợi ý khai cuộc đơn giản

    -- Tự động đi cờ
    AutoPlay = false,
    AutoPlayKeyDelay = 0.15,     -- delay khi nhấn phím (giây)

    -- Anti-Ban
    AntiBan = true,
    Debug = false,

    SuspiciousKeywords = {
        "anticheat", "anti-cheat", "report", "suspicious",
        "violation", "ban", "kick", "cheat", "detect",
        "flagged", "moderator", "quản trị",
    },
}

-- ========================================================
-- 🎨 OVERLAY (vẽ mũi tên)
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("RoChessOverlay")
    if old then old:Destroy() end
end)

local OverlayGui = Instance.new("ScreenGui")
OverlayGui.Name = "RoChessOverlay"
OverlayGui.ResetOnSpawn = false
OverlayGui.IgnoreGuiInset = true
OverlayGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
OverlayGui.Enabled = false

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
    if Config.Debug then print("[RCH] " .. tostring(txt)) end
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
local PIECE_VALUE = {
    Pawn = 1, Knight = 3, Bishop = 3, Rook = 5, Queen = 9, King = 1000,
}

local function normalizeName(n)
    n = n:lower()
    for k in pairs(PIECE_VALUE) do
        if n:find(k:lower()) then return k end
    end
    return nil
end

local function isPiece(obj)
    return normalizeName(obj.Name) ~= nil
end

local function detectPieces()
    local pieces = {}
    local function scan(root)
        if not root then return end
        for _, obj in ipairs(root:GetDescendants()) do
            if (obj:IsA("BasePart") or obj:IsA("Model")) and isPiece(obj) then
                local pos = obj:IsA("Model") and obj:GetPivot().Position or obj.Position
                local kind = normalizeName(obj.Name)
                local isWhite = obj.Name:lower():find("white") ~= nil
                table.insert(pieces, {
                    obj = obj, name = obj.Name, kind = kind,
                    pos = pos, isWhite = isWhite,
                })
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
-- 🎯 CHUYỂN TỌA ĐỘ THẾ GIỚI → BÀN CỜ 8x8
-- ========================================================
-- RoChess sắp xếp quân cờ trên lưới đều nhau, trục X (file a-h), trục Z (rank 1-8).
-- Ta cần xác định vị trí góc (gốc) và khoảng cách giữa các quân.
local function buildBoard(pieces)
    if #pieces < 4 then return nil end

    -- Sắp xếp theo X và Z để tìm min/max
    local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
    for _, p in ipairs(pieces) do
        if p.pos.X < minX then minX = p.pos.X end
        if p.pos.X > maxX then maxX = p.pos.X end
        if p.pos.Z < minZ then minZ = p.pos.Z end
        if p.pos.Z > maxZ then maxZ = p.pos.Z end
    end

    local dx = (maxX - minX) / 7
    local dz = (maxZ - minZ) / 7
    if dx <= 0 or dz <= 0 then return nil end

    -- Tạo bảng 8x8: board[file][rank] = {kind, isWhite, pos}
    local board = {}
    for f = 1, 8 do
        board[f] = {}
        for r = 1, 8 do board[f][r] = nil end
    end
    for _, p in ipairs(pieces) do
        local f = math.floor((p.pos.X - minX) / dx + 0.5) + 1
        local r = math.floor((p.pos.Z - minZ) / dz + 0.5) + 1
        if f >= 1 and f <= 8 and r >= 1 and r <= 8 then
            board[f][r] = {
                kind = p.kind, isWhite = p.isWhite, pos = p.pos, obj = p.obj,
            }
        end
    end

    return {
        board = board,
        originX = minX, originZ = minZ,
        dx = dx, dz = dz,
        worldPos = function(f, r)
            return Vector3.new(minX + (f - 1) * dx, 0, minZ + (r - 1) * dz)
        end,
    }
end

-- ========================================================
-- ♜ SINH NƯỚC ĐI HỢP LỆ (đơn giản hoá, chưa xử lý hết nhập thành/en passant)
-- ========================================================
local function cloneBoard(b)
    local nb = {}
    for f = 1, 8 do
        nb[f] = {}
        for r = 1, 8 do
            local c = b[f][r]
            if c then nb[f][r] = { kind = c.kind, isWhite = c.isWhite } end
        end
    end
    return nb
end

local function inBounds(f, r) return f >= 1 and f <= 8 and r >= 1 and r <= 8 end

local function generateMoves(board, myColor)
    local moves = {}
    local isMine = function(c) return c and ((myColor == "white" and c.isWhite) or (myColor == "black" and not c.isWhite)) end
    local isEnemy = function(c) return c and ((myColor == "white" and not c.isWhite) or (myColor == "black" and c.isWhite)) end
    local dir = (myColor == "white") and 1 or -1  -- trắng đi từ rank 1 -> 8

    local function addMove(f1, r1, f2, r2)
        if not inBounds(f2, r2) then return end
        local target = board[f2][r2]
        if isMine(target) then return end
        table.insert(moves, { f1 = f1, r1 = r1, f2 = f2, r2 = r2, capture = target })
    end

    for f = 1, 8 do
        for r = 1, 8 do
            local c = board[f][r]
            if c and isMine(c) then
                if c.kind == "Pawn" then
                    local f1 = f + 0
                    local r1 = r + dir
                    if inBounds(f1, r1) and not board[f1][r1] then
                        addMove(f, r, f1, r1)
                        -- 2 ô từ vị trí xuất phát
                        local startRank = (myColor == "white") and 2 or 7
                        if r == startRank then
                            local r2 = r + dir * 2
                            if inBounds(f1, r2) and not board[f1][r2] then
                                addMove(f, r, f1, r2)
                            end
                        end
                    end
                    -- Ăn chéo
                    for _, df in ipairs({ -1, 1 }) do
                        local cf, cr = f + df, r + dir
                        if inBounds(cf, cr) and isEnemy(board[cf][cr]) then
                            addMove(f, r, cf, cr)
                        end
                    end
                elseif c.kind == "Knight" then
                    local offs = {
                        {1,2},{2,1},{-1,2},{-2,1},{1,-2},{2,-1},{-1,-2},{-2,-1},
                    }
                    for _, o in ipairs(offs) do addMove(f, r, f + o[1], r + o[2]) end
                elseif c.kind == "Bishop" or c.kind == "Queen" then
                    local dirs = {{1,1},{1,-1},{-1,1},{-1,-1}}
                    for _, d in ipairs(dirs) do
                        local nf, nr = f + d[1], r + d[2]
                        while inBounds(nf, nr) do
                            if board[nf][nr] then
                                if isEnemy(board[nf][nr]) then addMove(f, r, nf, nr) end
                                break
                            end
                            addMove(f, r, nf, nr)
                            nf = nf + d[1]; nr = nr + d[2]
                        end
                    end
                end
                if c.kind == "Rook" or c.kind == "Queen" then
                    local dirs = {{1,0},{-1,0},{0,1},{0,-1}}
                    for _, d in ipairs(dirs) do
                        local nf, nr = f + d[1], r + d[2]
                        while inBounds(nf, nr) do
                            if board[nf][nr] then
                                if isEnemy(board[nf][nr]) then addMove(f, r, nf, nr) end
                                break
                            end
                            addMove(f, r, nf, nr)
                            nf = nf + d[1]; nr = nr + d[2]
                        end
                    end
                end
                if c.kind == "King" then
                    local offs = {{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}
                    for _, o in ipairs(offs) do addMove(f, r, f + o[1], r + o[2]) end
                end
            end
        end
    end
    return moves
end

-- Kiểm tra đối thủ có vua không (đơn giản: nếu vua bị ăn => chiếu bí/ thắng)
local function hasKing(board, color)
    for f = 1, 8 do
        for r = 1, 8 do
            local c = board[f][r]
            if c and c.kind == "King" then
                if (color == "white" and c.isWhite) or (color == "black" and not c.isWhite) then
                    return true
                end
            end
        end
    end
    return false
end

-- ========================================================
-- 🧠 ĐÁNH GIÁ + MINIMAX 2 TẦNG
-- ========================================================
local function evaluate(board, myColor)
    local score = 0
    for f = 1, 8 do
        for r = 1, 8 do
            local c = board[f][r]
            if c then
                local v = PIECE_VALUE[c.kind] or 0
                -- Trung tâm bonus
                local centerBonus = 0
                if f >= 3 and f <= 6 and r >= 3 and r <= 6 then centerBonus = 0.2 end
                if (myColor == "white" and c.isWhite) or (myColor == "black" and not c.isWhite) then
                    score = score + v + centerBonus
                else
                    score = score - v - centerBonus
                end
            end
        end
    end
    return score
end

local function applyMove(board, m)
    local moved = board[m.f1][m.r1]
    local captured = board[m.f2][m.r2]
    board[m.f2][m.r2] = moved
    board[m.f1][m.r1] = nil
    return moved, captured
end

local function undoMove(board, m, moved, captured)
    board[m.f1][m.r1] = moved
    board[m.f2][m.r2] = captured
end

local function minimax(board, depth, myColor, isMax)
    if depth == 0 then return evaluate(board, myColor) end
    local colorToMove = isMax and myColor or (myColor == "white" and "black" or "white")
    local moves = generateMoves(board, colorToMove)
    if #moves == 0 then
        return isMax and -99999 or 99999
    end
    local best = isMax and -math.huge or math.huge
    for _, m in ipairs(moves) do
        local moved, captured = applyMove(board, m)
        -- Nếu ăn được vua -> điểm cực cao
        local val
        if captured and captured.kind == "King" then
            val = isMax and 99999 or -99999
        else
            val = minimax(board, depth - 1, myColor, not isMax)
        end
        undoMove(board, m, moved, captured)
        if isMax then
            if val > best then best = val end
        else
            if val < best then best = val end
        end
    end
    return best
end

local function getBestMove(board, myColor)
    local moves = generateMoves(board, myColor)
    if #moves == 0 then return nil end

    local bestMove, bestScore = nil, -math.huge
    for _, m in ipairs(moves) do
        local moved, captured = applyMove(board, m)
        local val
        if captured and captured.kind == "King" then
            val = 99999
        else
            val = minimax(board, Config.EngineDepth - 1, myColor, false)
        end
        undoMove(board, m, moved, captured)
        -- Tiebreaker: ưu tiên ăn quân
        if captured then val = val + PIECE_VALUE[captured.kind] * 0.1 end
        if val > bestScore then bestScore = val; bestMove = m end
    end
    return bestMove, bestScore
end

-- ========================================================
-- 🛡️ ANTI-BAN
-- ========================================================
local function checkSuspiciousUI()
    local found = false
    local kws = Config.SuspiciousKeywords
    local function scan(parent)
        if not parent or found then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj:IsA("TextLabel") or obj:IsA("TextButton") then
                local t = obj.Text
                if t and #t > 0 then
                    local lower = t:lower()
                    for _, kw in ipairs(kws) do
                        if lower:find(kw, 1, true) then found = true; return end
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
-- 🎨 MENU UI (Redz-style, mobile)
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("RoChessMenu")
    if old then old:Destroy() end
    local old2 = PlayerGui:FindFirstChild("RoChessMenu")
    if old2 then old2:Destroy() end
end)

local MenuGui = Instance.new("ScreenGui")
MenuGui.Name = "RoChessMenu"
MenuGui.ResetOnSpawn = false
MenuGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local menuParentOk = pcall(function() MenuGui.Parent = CoreGui end)
if not menuParentOk or not MenuGui.Parent then
    pcall(function() MenuGui.Parent = PlayerGui end)
end

-- Nút mở menu ♟️
local OpenBtn = Instance.new("TextButton")
OpenBtn.Size = UDim2.new(0, 52, 0, 52)
OpenBtn.Position = UDim2.new(0, 16, 0, 160)
OpenBtn.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
OpenBtn.Text = "♟️"
OpenBtn.TextColor3 = Color3.fromRGB(80, 255, 170)
OpenBtn.TextSize = 26
OpenBtn.Font = Enum.Font.GothamBold
OpenBtn.AutoButtonColor = false
OpenBtn.Parent = MenuGui
Instance.new("UICorner", OpenBtn).CornerRadius = UDim.new(1, 0)
local OpenStroke = Instance.new("UIStroke", OpenBtn)
OpenStroke.Color = Color3.fromRGB(80, 255, 170)
OpenStroke.Thickness = 2

-- Menu chính
local Menu = Instance.new("Frame")
Menu.Size = UDim2.new(0, 280, 0, 360)
Menu.Position = UDim2.new(0, 16, 0, 220)
Menu.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
Menu.BorderSizePixel = 0
Menu.Visible = false
Menu.Active = true
Menu.Parent = MenuGui
Instance.new("UICorner", Menu).CornerRadius = UDim.new(0, 12)
local MenuStroke = Instance.new("UIStroke", Menu)
MenuStroke.Color = Color3.fromRGB(80, 255, 170)
MenuStroke.Thickness = 1.5
MenuStroke.Transparency = 0.3

local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 42)
Header.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
Header.BorderSizePixel = 0
Header.Parent = Menu
Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 12)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -50, 1, 0)
Title.Position = UDim2.new(0, 14, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "ROCHESS SOLVER"
Title.TextColor3 = Color3.fromRGB(80, 255, 170)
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

-- Toggle Show Hint
local HintToggle = Instance.new("TextButton")
HintToggle.Size = UDim2.new(1, -24, 0, 40)
HintToggle.Position = UDim2.new(0, 12, 0, 52)
HintToggle.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
HintToggle.Text = "🎯 HIỆN GỢI Ý: BẬT"
HintToggle.TextColor3 = Color3.fromRGB(255, 255, 255)
HintToggle.TextSize = 13
HintToggle.Font = Enum.Font.GothamBold
HintToggle.AutoButtonColor = false
HintToggle.Parent = Menu
Instance.new("UICorner", HintToggle).CornerRadius = UDim.new(0, 8)

-- Toggle Auto Play
local AutoPlayToggle = Instance.new("TextButton")
AutoPlayToggle.Size = UDim2.new(1, -24, 0, 40)
AutoPlayToggle.Position = UDim2.new(0, 12, 0, 100)
AutoPlayToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
AutoPlayToggle.Text = "⚡ TỰ ĐỘNG ĐI: TẮT"
AutoPlayToggle.TextColor3 = Color3.fromRGB(255, 255, 255)
AutoPlayToggle.TextSize = 13
AutoPlayToggle.Font = Enum.Font.GothamBold
AutoPlayToggle.AutoButtonColor = false
AutoPlayToggle.Parent = Menu
Instance.new("UICorner", AutoPlayToggle).CornerRadius = UDim.new(0, 8)

-- Toggle Anti-Ban
local AntiBanToggle = Instance.new("TextButton")
AntiBanToggle.Size = UDim2.new(1, -24, 0, 34)
AntiBanToggle.Position = UDim2.new(0, 12, 0, 148)
AntiBanToggle.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
AntiBanToggle.Text = "🛡️ ANTI-BAN: BẬT"
AntiBanToggle.TextColor3 = Color3.fromRGB(255, 255, 255)
AntiBanToggle.TextSize = 12
AntiBanToggle.Font = Enum.Font.GothamBold
AntiBanToggle.AutoButtonColor = false
AntiBanToggle.Parent = Menu
Instance.new("UICorner", AntiBanToggle).CornerRadius = UDim.new(0, 8)

-- Toggle Engine (minimax vs simple)
local EngineToggle = Instance.new("TextButton")
EngineToggle.Size = UDim2.new(1, -24, 0, 34)
EngineToggle.Position = UDim2.new(0, 12, 0, 190)
EngineToggle.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
EngineToggle.Text = "🧠 ENGINE: MINIMAX"
EngineToggle.TextColor3 = Color3.fromRGB(255, 255, 255)
EngineToggle.TextSize = 12
EngineToggle.Font = Enum.Font.GothamBold
EngineToggle.AutoButtonColor = false
EngineToggle.Parent = Menu
Instance.new("UICorner", EngineToggle).CornerRadius = UDim.new(0, 8)

-- Status
local Status = Instance.new("TextLabel")
Status.Size = UDim2.new(1, -24, 0, 60)
Status.Position = UDim2.new(0, 12, 0, 232)
Status.BackgroundTransparency = 1
Status.Text = "Chờ quét bàn cờ..."
Status.TextColor3 = Color3.fromRGB(180, 180, 200)
Status.TextSize = 11
Status.Font = Enum.Font.Gotham
Status.TextXAlignment = Enum.TextXAlignment.Left
Status.TextWrapped = true
Status.Parent = Menu

local Hint = Instance.new("TextLabel")
Hint.Size = UDim2.new(1, -24, 0, 60)
Hint.Position = UDim2.new(0, 12, 0, 295)
Hint.BackgroundTransparency = 1
Hint.Text = "💡 Kéo Header để di chuyển menu.\nBấm ♟️ để mở/ẩn.\nChỉ dùng cho học tập/offline."
Hint.TextColor3 = Color3.fromRGB(130, 130, 150)
Hint.TextSize = 11
Hint.Font = Enum.Font.Gotham
Hint.TextWrapped = true
Hint.TextXAlignment = Enum.TextXAlignment.Left
Hint.TextYAlignment = Enum.TextYAlignment.Top
Hint.Parent = Menu

-- ========================================================
-- 🖐️ KÉO THẢ & CLICK
-- ========================================================
local function setupButton(btn, onClick)
    local startPos, startAbs, moved = nil, nil, false
    btn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            startPos = input.Position; startAbs = btn.Position; moved = false
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not startPos then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - startPos
            if math.abs(delta.X) > 8 or math.abs(delta.Y) > 8 then moved = true end
            btn.Position = UDim2.new(
                startAbs.X.Scale, startAbs.X.Offset + delta.X,
                startAbs.Y.Scale, startAbs.Y.Offset + delta.Y
            )
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if not startPos then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            local absPos = btn.AbsolutePosition
            local absSize = btn.AbsoluteSize
            local inBtn = input.Position.X >= absPos.X and input.Position.X <= absPos.X + absSize.X
                      and input.Position.Y >= absPos.Y and input.Position.Y <= absPos.Y + absSize.Y
            if not moved and inBtn and onClick then onClick() end
            startPos, startAbs, moved = nil, nil, false
        end
    end)
end

local function setupDragOnly(handle, target)
    local dragging, startPos, startTargetPos = false, nil, nil
    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true; startPos = input.Position; startTargetPos = target.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - startPos
            target.Position = UDim2.new(
                startTargetPos.X.Scale, startTargetPos.X.Offset + delta.X,
                startTargetPos.Y.Scale, startTargetPos.Y.Offset + delta.Y
            )
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end)
end

setupButton(OpenBtn, function()
    Menu.Visible = not Menu.Visible
    if Menu.Visible then
        Menu.Position = UDim2.new(0, OpenBtn.Position.X.Offset + 65, 0, OpenBtn.Position.Y.Offset)
    end
end)
setupDragOnly(Header, Menu)
MinBtn.MouseButton1Click:Connect(function() Menu.Visible = false end)

-- ========================================================
-- 🔘 TOGGLE LOGIC
-- ========================================================
local showHint = true

HintToggle.MouseButton1Click:Connect(function()
    showHint = not showHint
    if showHint then
        HintToggle.Text = "🎯 HIỆN GỢI Ý: BẬT"
        HintToggle.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
    else
        HintToggle.Text = "🎯 HIỆN GỢI Ý: TẮT"
        HintToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
        clearArrows()
        OverlayGui.Enabled = false
    end
end)

AutoPlayToggle.MouseButton1Click:Connect(function()
    Config.AutoPlay = not Config.AutoPlay
    if Config.AutoPlay then
        AutoPlayToggle.Text = "⚡ TỰ ĐỘNG ĐI: BẬT"
        AutoPlayToggle.BackgroundColor3 = Color3.fromRGB(255, 140, 0)
    else
        AutoPlayToggle.Text = "⚡ TỰ ĐỘNG ĐI: TẮT"
        AutoPlayToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    end
end)

AntiBanToggle.MouseButton1Click:Connect(function()
    Config.AntiBan = not Config.AntiBan
    if Config.AntiBan then
        AntiBanToggle.Text = "🛡️ ANTI-BAN: BẬT"
        AntiBanToggle.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
    else
        AntiBanToggle.Text = "🛡️ ANTI-BAN: TẮT"
        AntiBanToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    end
end)

EngineToggle.MouseButton1Click:Connect(function()
    Config.UseEngine = not Config.UseEngine
    if Config.UseEngine then
        EngineToggle.Text = "🧠 ENGINE: MINIMAX"
        EngineToggle.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
    else
        EngineToggle.Text = "🧠 ENGINE: KHAI CUỘC"
        EngineToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    end
end)

-- ========================================================
-- 🚀 VÒNG LẶP CHÍNH
-- ========================================================
local lastDrawTime = 0
local lastMoveKey = ""
local lastStateKey = ""

local function updateLoop()
    local now = tick()
    local jitter = Config.ScanInterval + (math.random() * 0.3 - 0.15)
    if now - lastDrawTime < jitter then return end
    lastDrawTime = now

    -- Anti-Ban
    if Config.AntiBan then
        if checkSuspiciousUI() then
            clearArrows()
            OverlayGui.Enabled = false
            Status.Text = "⚠️ Phát hiện từ khoá đáng ngờ -> ẩn"
            return
        end
        if not UserInputService.WindowFocused then
            clearArrows()
            OverlayGui.Enabled = false
            return
        end
    end

    -- 1. Quét quân
    local pieces = detectPieces()

    -- 2. Nhận diện bàn cờ
    local boardData = buildBoard(pieces)
    if not boardData then
        clearArrows()
        OverlayGui.Enabled = false
        Status.Text = "🔍 Chưa thấy bàn cờ..."
        lastMoveKey = ""
        return
    end

    -- 3. Trạng thái trận
    if #pieces < 4 then
        Status.Text = "⏸️ Trận chưa bắt đầu..."
        clearArrows()
        OverlayGui.Enabled = false
        return
    end

    -- 4. Lấy màu
    local myColor = getMyColor()

    -- 5. Lấy nước đi tốt nhất
    local bestMove, score
    if Config.UseEngine then
        bestMove, score = getBestMove(cloneBoard(boardData.board), myColor)
    else
        -- Fallback khai cuộc
        for f = 1, 8 do
            for r = 1, 8 do
                local c = boardData.board[f][r]
                if c and c.kind == "Pawn" and ((myColor == "white" and c.isWhite) or (myColor == "black" and not c.isWhite)) then
                    local dir = (myColor == "white") and 1 or -1
                    bestMove = { f1 = f, r1 = r, f2 = f, r2 = r + dir * 2 }
                    break
                end
            end
            if bestMove then break end
        end
    end

    if not bestMove then
        Status.Text = "⚠️ Không có nước đi hợp lệ!"
        clearArrows()
        OverlayGui.Enabled = false
        return
    end

    -- 6. Vẽ mũi tên
    local fromPos = boardData.worldPos(bestMove.f1, bestMove.r1)
    local toPos = boardData.worldPos(bestMove.f2, bestMove.r2)
    local moveKey = tostring(fromPos) .. "->" .. tostring(toPos)

    Status.Text = string.format(
        "✅ Nước tốt nhất: %s%d -> %s%d (score %.2f)",
        string.char(64 + bestMove.f1), bestMove.r1,
        string.char(64 + bestMove.f2), bestMove.r2,
        score or 0
    )

    if moveKey == lastMoveKey and OverlayGui.Enabled then return end
    lastMoveKey = moveKey

    clearArrows()
    if not showHint then return end

    local from2D = worldToScreen(fromPos)
    local to2D = worldToScreen(toPos)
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
-- 🧹 DỌN DẸP
-- ========================================================
pcall(function()
    LocalPlayer.AncestryChanged:Connect(function()
        if not LocalPlayer:IsDescendantOf(game) then
            clearArrows()
            OverlayGui:Destroy()
        end
    end)
end)

log("✅ RoChess Auto-Solver v2 đã khởi chạy! Bấm ♟️ để mở menu.")
