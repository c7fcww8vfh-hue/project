--[[
    ========================================================
    ♟️ ROCHESS SOLVER v11 (Manual Start + 100% Board Scan)
    ========================================================
    - Nút "▶️ BẮT ĐẦU HINT" để báo trận đã bắt đầu (thủ công)
    - Quét bàn cờ 8x8 tự động từ ChessUI (không phụ thuộc tên quân)
    - 2 chế độ: Hint Trắng / Hint Đen
    - Minimax 2 tầng + Anti-Ban + Menu
    ========================================================
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ========================================================
-- ⚙️ CONFIG
-- ========================================================
local Config = {
    WhiteArrowColor = Color3.fromRGB(80, 255, 170),
    BlackArrowColor = Color3.fromRGB(255, 110, 220),
    ArrowTransparency = 0.10,
    ArrowThickness = 0.055,
    ScanInterval = 0.30,
    EngineDepth = 2,
    UseEngine = true,
    ShowHint = true,
    AntiBan = true,
    ArrowLifetime = 3.0,
    HintColor = "white",  -- "white" | "black"

    SuspiciousKeywords = {
        "anticheat", "anti-cheat", "suspicious", "violation",
        "detect", "flagged", "cheat", "moderator", "quản trị",
    },
}

-- ========================================================
-- 🎨 OVERLAY
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("RoChessOverlayV11")
    if old then old:Destroy() end
end)

local Overlay = Instance.new("ScreenGui")
Overlay.Name = "RoChessOverlayV11"
Overlay.ResetOnSpawn = false
Overlay.IgnoreGuiInset = true
Overlay.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local ok = pcall(function() Overlay.Parent = CoreGui end)
if not ok or not Overlay.Parent then pcall(function() Overlay.Parent = PlayerGui end) end

local ArrowContainer = Instance.new("Frame")
ArrowContainer.Size = UDim2.new(1, 0, 1, 0)
ArrowContainer.BackgroundTransparency = 1
ArrowContainer.Parent = Overlay

local function clearArrows()
    for _, c in ipairs(ArrowContainer:GetChildren()) do
        if c:IsA("Frame") then c:Destroy() end
    end
end

local function createArrow(from2D, to2D, color)
    local dir = to2D - from2D
    local len = dir.Magnitude
    if len < 6 then return end
    local angle = math.deg(math.atan2(dir.Y, dir.X))
    local thickness = math.max(6, len * Config.ArrowThickness)

    local body = Instance.new("Frame")
    body.AnchorPoint = Vector2.new(0, 0.5)
    body.Size = UDim2.new(0, len, 0, thickness)
    body.Position = UDim2.new(0, from2D.X, 0, from2D.Y)
    body.BackgroundColor3 = color
    body.BackgroundTransparency = Config.ArrowTransparency
    body.BorderSizePixel = 0
    body.Rotation = angle
    body.ZIndex = 20
    body.Parent = ArrowContainer

    local headSize = thickness * 2.6
    local head = Instance.new("Frame")
    head.AnchorPoint = Vector2.new(0, 0.5)
    head.Size = UDim2.new(0, headSize, 0, headSize)
    head.Position = UDim2.new(1, -headSize * 0.4, 0.5, 0)
    head.BackgroundColor3 = color
    head.BackgroundTransparency = Config.ArrowTransparency
    head.BorderSizePixel = 0
    head.Rotation = 45
    head.ZIndex = 20
    head.Parent = body
end

-- ========================================================
-- 🧰 UTILS
-- ========================================================
local function getViewport()
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(2400, 1080)
    return vp.X, vp.Y
end

-- ========================================================
-- ♟️ QUÉT BÀN CỜ 8x8 TỪ ChessUI
-- ========================================================
-- Tìm 64 ô vuông đồng nhất (kích thước ~ nhau), lọc theo vị trí
-- trả về grid[1..8][1..8] (grid[1] = hàng trên cùng)
local function findBoardGrid(vw, vh)
    local chessUI = PlayerGui:FindFirstChild("ChessUI")
    if not chessUI then return nil end

    -- Quét tất cả Frame/ImageButton/TextButton khá vuông vắn
    local cells = {}
    for _, obj in ipairs(chessUI:GetDescendants()) do
        if obj.Visible and (obj:IsA("Frame") or obj:IsA("ImageButton") or obj:IsA("TextButton")) then
            local s = obj.AbsoluteSize
            local p = obj.AbsolutePosition
            -- Ô cờ thường vuông, cạnh ~ 30..160px
            if s.X >= 30 and s.X <= 160 and math.abs(s.X - s.Y) <= 10 then
                if p.X > vw * 0.02 and p.X < vw * 0.98
                and p.Y > vh * 0.08 and p.Y < vh * 0.75 then
                    table.insert(cells, {
                        obj = obj, x = p.X, y = p.Y,
                        w = s.X, h = s.Y,
                        cx = p.X + s.X / 2,
                        cy = p.Y + s.Y / 2,
                    })
                end
            end
        end
    end

    if #cells < 60 then return nil end

    -- Sắp xếp theo Y rồi X để nhóm hàng
    table.sort(cells, function(a, b)
        if math.abs(a.y - b.y) < 15 then return a.x < b.x end
        return a.y < b.y
    end)

    -- Chia nhóm hàng
    local rows = {}
    local curRow = {}
    local lastY = cells[1].y
    for _, c in ipairs(cells) do
        if math.abs(c.y - lastY) > 15 then
            if #curRow >= 8 then
                table.sort(curRow, function(a,b) return a.x < b.x end)
                table.insert(rows, curRow)
            end
            curRow = {}
            lastY = c.y
        end
        table.insert(curRow, c)
    end
    if #curRow >= 8 then
        table.sort(curRow, function(a,b) return a.x < b.x end)
        table.insert(rows, curRow)
    end

    if #rows < 8 then return nil end

    -- Chỉ lấy 8 hàng đầu tiên, mỗi hàng 8 ô
    local grid = {}
    for r = 1, 8 do
        grid[r] = {}
        for f = 1, 8 do
            grid[r][f] = rows[r][f]
        end
    end
    return grid
end

-- Nhận diện quân trong 1 ô
local function getPieceInCell(cell)
    local obj = cell.obj
    local candidates = {}
    -- Tìm ImageLabel/ImageButton trong ô
    for _, child in ipairs(obj:GetDescendants()) do
        if (child:IsA("ImageLabel") or child:IsA("ImageButton")) and child.Visible and child.Image ~= "" then
            local s = child.AbsoluteSize
            if s.X >= 20 and s.X <= 140 then
                table.insert(candidates, child)
            end
        end
    end
    if #candidates == 0 and obj.Image and obj.Image ~= "" then
        table.insert(candidates, obj)
    end

    for _, c in ipairs(candidates) do
        local all = ((c.Name or "") .. " " .. (c.Image or "")):lower()
        local kind = nil
        if all:find("pawn") then kind = "Pawn"
        elseif all:find("knight") or all:find("horse") then kind = "Knight"
        elseif all:find("bishop") then kind = "Bishop"
        elseif all:find("rook") then kind = "Rook"
        elseif all:find("queen") then kind = "Queen"
        elseif all:find("king") then kind = "King" end
        if kind then
            local isWhite = nil
            if all:find("white") or all:find("light") then isWhite = true
            elseif all:find("black") or all:find("dark") then isWhite = false
            else
                local c3 = c.ImageColor3
                if c3 then isWhite = ((c3.R + c3.G + c3.B) / 3 > 0.55) end
            end
            if isWhite == nil then isWhite = false end
            return { kind = kind, isWhite = isWhite, obj = c }
        end
    end
    return nil
end

-- Quét bàn cờ -> board[file][rank] = { kind, isWhite, cx, cy }
local function scanBoard(vw, vh)
    local grid = findBoardGrid(vw, vh)
    if not grid then return nil, 0, false end

    local board = {}
    for f = 1, 8 do board[f] = {} end
    local count = 0
    local bottomBlack, bottomWhite = 0, 0

    for r = 1, 8 do
        for f = 1, 8 do
            local cell = grid[r][f]
            local piece = getPieceInCell(cell)
            if piece then
                local rank = 9 - r
                board[f][rank] = {
                    kind = piece.kind,
                    isWhite = piece.isWhite,
                    cx = cell.cx,
                    cy = cell.cy,
                }
                count = count + 1
                if r == 8 then
                    if piece.isWhite then bottomWhite = bottomWhite + 1
                    else bottomBlack = bottomBlack + 1 end
                end
            end
        end
    end

    local isFlipped = bottomBlack >= 4 and bottomBlack > bottomWhite
    return board, count, isFlipped
end

-- ========================================================
-- 🧠 ENGINE MINIMAX
-- ========================================================
local VALUE = { Pawn=1, Knight=3, Bishop=3, Rook=5, Queen=9, King=1000 }

local function cloneBoard(b)
    local nb = {}
    for f=1,8 do
        nb[f]={}
        for r=1,8 do
            local c=b[f][r]
            if c then nb[f][r]={ kind=c.kind, isWhite=c.isWhite } end
        end
    end
    return nb
end

local function inB(f,r) return f>=1 and f<=8 and r>=1 and r<=8 end

local function generateMoves(b, color)
    local moves={}
    local function mine(c) return c and ((color=="white" and c.isWhite) or (color=="black" and not c.isWhite)) end
    local function enemy(c) return c and not mine(c) end
    local dir = color=="white" and 1 or -1
    local function add(f1,r1,f2,r2)
        if not inB(f2,r2) then return end
        local t=b[f2][r2]
        if mine(t) then return end
        table.insert(moves,{f1=f1,r1=r1,f2=f2,r2=r2,capture=t})
    end
    for f=1,8 do for r=1,8 do
        local c=b[f][r]
        if c and mine(c) then
            if c.kind=="Pawn" then
                if inB(f,r+dir) and not b[f][r+dir] then
                    add(f,r,f,r+dir)
                    local sRank = color=="white" and 2 or 7
                    if r==sRank and inB(f,r+dir*2) and not b[f][r+dir*2] then add(f,r,f,r+dir*2) end
                end
                for _,df in ipairs({-1,1}) do
                    if inB(f+df,r+dir) and enemy(b[f+df][r+dir]) then add(f,r,f+df,r+dir) end
                end
            elseif c.kind=="Knight" then
                for _,o in ipairs({{1,2},{2,1},{-1,2},{-2,1},{1,-2},{2,-1},{-1,-2},{-2,-1}}) do
                    add(f,r,f+o[1],r+o[2])
                end
            elseif c.kind=="Bishop" or c.kind=="Queen" then
                for _,d in ipairs({{1,1},{1,-1},{-1,1},{-1,-1}}) do
                    local nf,nr=f+d[1],r+d[2]
                    while inB(nf,nr) do
                        if b[nf][nr] then
                            if enemy(b[nf][nr]) then add(f,r,nf,nr) end
                            break
                        end
                        add(f,r,nf,nr)
                        nf=nf+d[1]; nr=nr+d[2]
                    end
                end
            end
            if c.kind=="Rook" or c.kind=="Queen" then
                for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
                    local nf,nr=f+d[1],r+d[2]
                    while inB(nf,nr) do
                        if b[nf][nr] then
                            if enemy(b[nf][nr]) then add(f,r,nf,nr) end
                            break
                        end
                        add(f,r,nf,nr)
                        nf=nf+d[1]; nr=nr+d[2]
                    end
                end
            end
            if c.kind=="King" then
                for _,o in ipairs({{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}) do
                    add(f,r,f+o[1],r+o[2])
                end
            end
        end
    end end
    return moves
end

local function evaluate(b, color)
    local s=0
    for f=1,8 do for r=1,8 do
        local c=b[f][r]
        if c then
            local v=VALUE[c.kind] or 0
            local center=(f>=3 and f<=6 and r>=3 and r<=6) and 0.2 or 0
            if (color=="white" and c.isWhite) or (color=="black" and not c.isWhite) then
                s=s+v+center
            else
                s=s-v-center
            end
        end
    end end
    return s
end

local function applyMove(b,m)
    local moved=b[m.f1][m.r1]
    local cap=b[m.f2][m.r2]
    b[m.f2][m.r2]=moved
    b[m.f1][m.r1]=nil
    return moved,cap
end
local function undoMove(b,m,moved,cap)
    b[m.f1][m.r1]=moved
    b[m.f2][m.r2]=cap
end

local function minimax(b, depth, color, isMax)
    if depth==0 then return evaluate(b,color) end
    local colorToMove = isMax and color or (color=="white" and "black" or "white")
    local moves = generateMoves(b, colorToMove)
    if #moves==0 then return isMax and -99999 or 99999 end
    local best = isMax and -math.huge or math.huge
    for _,m in ipairs(moves) do
        local moved,cap = applyMove(b,m)
        local val
        if cap and cap.kind=="King" then val = isMax and 99999 or -99999
        else val = minimax(b, depth-1, color, not isMax) end
        undoMove(b,m,moved,cap)
        if isMax then best=math.max(best,val) else best=math.min(best,val) end
    end
    return best
end

local function bestMove(b, color, depth)
    local moves = generateMoves(b, color)
    if #moves==0 then return nil,0 end
    local best,bestScore=nil,-math.huge
    for _,m in ipairs(moves) do
        local moved,cap=applyMove(b,m)
        local val
        if cap and cap.kind=="King" then val=99999
        else val=minimax(b, depth-1, color, false) end
        undoMove(b,m,moved,cap)
        if cap then val=val+VALUE[cap.kind]*0.1 end
        if val>bestScore then bestScore=val; best=m end
    end
    return best,bestScore
end

-- ========================================================
-- 🎨 MENU
-- ========================================================
pcall(function()
    local old=CoreGui:FindFirstChild("RoChessMenuV11")
    if old then old:Destroy() end
    local old2=PlayerGui:FindFirstChild("RoChessMenuV11")
    if old2 then old2:Destroy() end
end)

local MenuGui=Instance.new("ScreenGui")
MenuGui.Name="RoChessMenuV11"
MenuGui.ResetOnSpawn=false
MenuGui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
local ok2=pcall(function() MenuGui.Parent=CoreGui end)
if not ok2 or not MenuGui.Parent then pcall(function() MenuGui.Parent=PlayerGui end) end

local OpenBtn=Instance.new("TextButton")
OpenBtn.Size=UDim2.new(0,52,0,52)
OpenBtn.Position=UDim2.new(0,16,0,160)
OpenBtn.BackgroundColor3=Color3.fromRGB(20,20,25)
OpenBtn.Text="♟️"
OpenBtn.TextColor3=Color3.fromRGB(80,255,170)
OpenBtn.TextSize=26
OpenBtn.Font=Enum.Font.GothamBold
OpenBtn.AutoButtonColor=false
OpenBtn.Parent=MenuGui
Instance.new("UICorner",OpenBtn).CornerRadius=UDim.new(1,0)
local OS=Instance.new("UIStroke",OpenBtn)
OS.Color=Color3.fromRGB(80,255,170); OS.Thickness=2

local Menu=Instance.new("Frame")
Menu.Size=UDim2.new(0,280,0,460)
Menu.Position=UDim2.new(0,16,0,220)
Menu.BackgroundColor3=Color3.fromRGB(15,15,18)
Menu.BorderSizePixel=0
Menu.Visible=false
Menu.Active=true
Menu.Parent=MenuGui
Instance.new("UICorner",Menu).CornerRadius=UDim.new(0,12)
local MS=Instance.new("UIStroke",Menu)
MS.Color=Color3.fromRGB(80,255,170); MS.Thickness=1.5; MS.Transparency=0.3

local Header=Instance.new("Frame")
Header.Size=UDim2.new(1,0,0,42)
Header.BackgroundColor3=Color3.fromRGB(22,22,28)
Header.BorderSizePixel=0
Header.Parent=Menu
Instance.new("UICorner",Header).CornerRadius=UDim.new(0,12)

local Title=Instance.new("TextLabel")
Title.Size=UDim2.new(1,-50,1,0)
Title.Position=UDim2.new(0,14,0,0)
Title.BackgroundTransparency=1
Title.Text="ROCHESS SOLVER v11"
Title.TextColor3=Color3.fromRGB(80,255,170)
Title.TextSize=14
Title.Font=Enum.Font.GothamBold
Title.TextXAlignment=Enum.TextXAlignment.Left
Title.Parent=Header

local MinBtn=Instance.new("TextButton")
MinBtn.Size=UDim2.new(0,28,0,28)
MinBtn.Position=UDim2.new(1,-34,0,7)
MinBtn.BackgroundColor3=Color3.fromRGB(45,45,55)
MinBtn.Text="—"
MinBtn.TextColor3=Color3.fromRGB(255,255,255)
MinBtn.TextSize=16
MinBtn.Font=Enum.Font.GothamBold
MinBtn.AutoButtonColor=false
MinBtn.Parent=Header
Instance.new("UICorner",MinBtn).CornerRadius=UDim.new(0,6)

-- NÚT BẮT ĐẦU HINT (THỦ CÔNG)
local StartHintBtn=Instance.new("TextButton")
StartHintBtn.Size=UDim2.new(1,-24,0,42)
StartHintBtn.Position=UDim2.new(0,12,0,52)
StartHintBtn.BackgroundColor3=Color3.fromRGB(255, 140, 0)
StartHintBtn.Text="▶️ BẮT ĐẦU HINT"
StartHintBtn.TextColor3=Color3.fromRGB(255,255,255)
StartHintBtn.TextSize=14
StartHintBtn.Font=Enum.Font.GothamBold
StartHintBtn.AutoButtonColor=false
StartHintBtn.Parent=Menu
Instance.new("UICorner",StartHintBtn).CornerRadius=UDim.new(0,8)

-- HINT TRẮNG
local WhiteBtn=Instance.new("TextButton")
WhiteBtn.Size=UDim2.new(0.5,-16,0,36)
WhiteBtn.Position=UDim2.new(0,12,0,102)
WhiteBtn.BackgroundColor3=Color3.fromRGB(0,170,100)
WhiteBtn.Text="⚪ TRẮNG"
WhiteBtn.TextColor3=Color3.fromRGB(255,255,255)
WhiteBtn.TextSize=12
WhiteBtn.Font=Enum.Font.GothamBold
WhiteBtn.AutoButtonColor=false
WhiteBtn.Parent=Menu
Instance.new("UICorner",WhiteBtn).CornerRadius=UDim.new(0,8)

-- HINT ĐEN
local BlackBtn=Instance.new("TextButton")
BlackBtn.Size=UDim2.new(0.5,-16,0,36)
BlackBtn.Position=UDim2.new(0.5,4,0,102)
BlackBtn.BackgroundColor3=Color3.fromRGB(60,60,70)
BlackBtn.Text="⚫ ĐEN"
BlackBtn.TextColor3=Color3.fromRGB(255,255,255)
BlackBtn.TextSize=12
BlackBtn.Font=Enum.Font.GothamBold
BlackBtn.AutoButtonColor=false
BlackBtn.Parent=Menu
Instance.new("UICorner",BlackBtn).CornerRadius=UDim.new(0,8)

-- TẮT HINT
local StopHintBtn=Instance.new("TextButton")
StopHintBtn.Size=UDim2.new(1,-24,0,34)
StopHintBtn.Position=UDim2.new(0,12,0,146)
StopHintBtn.BackgroundColor3=Color3.fromRGB(180,60,60)
StopHintBtn.Text="⏹ TẮT HINT"
StopHintBtn.TextColor3=Color3.fromRGB(255,255,255)
StopHintBtn.TextSize=12
StopHintBtn.Font=Enum.Font.GothamBold
StopHintBtn.AutoButtonColor=false
StopHintBtn.Parent=Menu
Instance.new("UICorner",StopHintBtn).CornerRadius=UDim.new(0,8)

-- Anti-Ban
local AntiBanToggle=Instance.new("TextButton")
AntiBanToggle.Size=UDim2.new(1,-24,0,34)
AntiBanToggle.Position=UDim2.new(0,12,0,188)
AntiBanToggle.BackgroundColor3=Color3.fromRGB(0,170,100)
AntiBanToggle.Text="🛡️ ANTI-BAN: BẬT"
AntiBanToggle.TextColor3=Color3.fromRGB(255,255,255)
AntiBanToggle.TextSize=12
AntiBanToggle.Font=Enum.Font.GothamBold
AntiBanToggle.AutoButtonColor=false
AntiBanToggle.Parent=Menu
Instance.new("UICorner",AntiBanToggle).CornerRadius=UDim.new(0,8)

local Status=Instance.new("TextLabel")
Status.Size=UDim2.new(1,-24,0,200)
Status.Position=UDim2.new(0,12,0,230)
Status.BackgroundTransparency=1
Status.Text="Chưa bắt đầu. Bấm ▶️ BẮT ĐẦU HINT khi vào ván."
Status.TextColor3=Color3.fromRGB(180,180,200)
Status.TextSize=11
Status.Font=Enum.Font.Gotham
Status.TextXAlignment=Enum.TextXAlignment.Left
Status.TextWrapped=true
Status.Parent=Menu

-- ========================================================
-- 🖐️ KÉO THẢ & CLICK
-- ========================================================
local function setupButton(btn,onClick)
    local startPos,startAbs,moved=nil,nil,false
    btn.InputBegan:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
            startPos=input.Position; startAbs=btn.Position; moved=false
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not startPos then return end
        if input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch then
            local d=input.Position-startPos
            if math.abs(d.X)>8 or math.abs(d.Y)>8 then moved=true end
            btn.Position=UDim2.new(startAbs.X.Scale,startAbs.X.Offset+d.X,startAbs.Y.Scale,startAbs.Y.Offset+d.Y)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if not startPos then return end
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
            local abs=btn.AbsolutePosition; local sz=btn.AbsoluteSize
            local inBtn=input.Position.X>=abs.X and input.Position.X<=abs.X+sz.X and input.Position.Y>=abs.Y and input.Position.Y<=abs.Y+sz.Y
            if not moved and inBtn and onClick then onClick() end
            startPos,startAbs,moved=nil,nil,false
        end
    end)
end

setupButton(OpenBtn,function()
    Menu.Visible=not Menu.Visible
    if Menu.Visible then
        Menu.Position=UDim2.new(0,OpenBtn.Position.X.Offset+65,0,OpenBtn.Position.Y.Offset)
    end
end)

do
    local dragging,startPos,startTargetPos=false,nil,nil
    Header.InputBegan:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
            dragging=true; startPos=input.Position; startTargetPos=Menu.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch) then
            local d=input.Position-startPos
            Menu.Position=UDim2.new(startTargetPos.X.Scale,startTargetPos.X.Offset+d.X,startTargetPos.Y.Scale,startTargetPos.Y.Offset+d.Y)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then dragging=false end
    end)
end

MinBtn.MouseButton1Click:Connect(function() Menu.Visible=false end)

-- ========================================================
-- 🔘 STATE + TOGGLE
-- ========================================================
local matchStartedManual = false -- bật bởi nút ▶️
local hintMode = "white" -- "white" | "black" | "off"
local hintEnabled = true

local function updateButtons()
    if hintMode == "white" then
        WhiteBtn.BackgroundColor3 = Color3.fromRGB(0,170,100)
        BlackBtn.BackgroundColor3 = Color3.fromRGB(60,60,70)
    elseif hintMode == "black" then
        WhiteBtn.BackgroundColor3 = Color3.fromRGB(60,60,70)
        BlackBtn.BackgroundColor3 = Color3.fromRGB(200,80,180)
    else
        WhiteBtn.BackgroundColor3 = Color3.fromRGB(60,60,70)
        BlackBtn.BackgroundColor3 = Color3.fromRGB(60,60,70)
    end
end

StartHintBtn.MouseButton1Click:Connect(function()
    matchStartedManual = true
    hintEnabled = true
    if hintMode == "off" then hintMode = "white" end
    updateButtons()
    Status.Text = "▶️ Trận đã bắt đầu! Đang quét..."
    clearArrows()
end)

WhiteBtn.MouseButton1Click:Connect(function()
    hintMode = "white"; hintEnabled = true; updateButtons(); clearArrows()
    Status.Text = "⚪ Hint cho quân Trắng"
end)

BlackBtn.MouseButton1Click:Connect(function()
    hintMode = "black"; hintEnabled = true; updateButtons(); clearArrows()
    Status.Text = "⚫ Hint cho quân Đen"
end)

StopHintBtn.MouseButton1Click:Connect(function()
    hintMode = "off"; hintEnabled = false
    matchStartedManual = false
    updateButtons()
    clearArrows()
    Status.Text = "⏹ Đã tắt hint"
end)

AntiBanToggle.MouseButton1Click:Connect(function()
    Config.AntiBan = not Config.AntiBan
    if Config.AntiBan then
        AntiBanToggle.Text="🛡️ ANTI-BAN: BẬT"; AntiBanToggle.BackgroundColor3=Color3.fromRGB(0,170,100)
    else
        AntiBanToggle.Text="🛡️ ANTI-BAN: TẮT"; AntiBanToggle.BackgroundColor3=Color3.fromRGB(60,60,70)
    end
end)

-- ========================================================
-- 🛡️ ANTI-BAN
-- ========================================================
local function checkSuspicious()
    local found=false
    local kws=Config.SuspiciousKeywords
    local function scan(parent)
        if not parent or found then return end
        for _,obj in ipairs(parent:GetDescendants()) do
            if obj:IsA("TextLabel") or obj:IsA("TextButton") then
                local t=obj.Text
                if t and #t>0 then
                    local l=t:lower()
                    for _,kw in ipairs(kws) do
                        if l:find(kw,1,true) then found=true; return end
                    end
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    return found
end

-- ========================================================
-- 🚀 LOOP CHÍNH
-- ========================================================
local lastScan=0
local lastBoardHash=""
local lastArrowTime=0
local lastMoveKey=""

local function boardHash(board)
    local parts={}
    for f=1,8 do for r=1,8 do
        local c=board[f][r]
        if c then table.insert(parts, string.format("%d%d%s%s",f,r,c.kind,c.isWhite and "W" or "B")) end
    end end
    return table.concat(parts,"|")
end

local function update()
    local now=tick()
    if now-lastScan < (Config.ScanInterval + (math.random()*0.3-0.15)) then return end
    lastScan=now

    if Config.AntiBan and checkSuspicious() then
        clearArrows()
        Status.Text="⚠️ Phát hiện từ khoá đáng ngờ"
        return
    end

    if lastArrowTime>0 and now-lastArrowTime>Config.ArrowLifetime then
        clearArrows()
        lastArrowTime=0
    end

    -- Chỉ chạy khi đã bắt đầu (thủ công)
    if not matchStartedManual then
        Status.Text="⏸️ Chưa bắt đầu. Bấm ▶️ BẮT ĐẦU HINT khi vào ván."
        clearArrows()
        return
    end

    if not hintEnabled or hintMode == "off" then
        clearArrows()
        Status.Text="⏹ Hint đang tắt"
        return
    end

    -- Quét bàn cờ
    local vw, vh = getViewport()
    local board, count, isFlipped = scanBoard(vw, vh)
    if not board or count < 4 then
        clearArrows()
        Status.Text = string.format("⚠️ Quét bàn: %d quân", count or 0)
        return
    end

    -- Bàn cờ đổi -> tới lượt
    local curHash = boardHash(board)
    if curHash == lastBoardHash then
        Status.Text = "⏳ Chờ đối thủ đi..."
        return
    end
    lastBoardHash = curHash

    -- Engine tính nước cho màu đang chọn
    local move, score
    if Config.UseEngine then
        move, score = bestMove(cloneBoard(board), hintMode, Config.EngineDepth)
    end
    if not move then
        clearArrows()
        Status.Text = "⚠️ Không có nước đi"
        return
    end

    -- Tọa độ mũi tên
    local fromCell = board[move.f1][move.r1]
    local toCell   = board[move.f2][move.r2]
    local fromX,fromY,toX,toY
    if fromCell then fromX,fromY=fromCell.cx,fromCell.cy end
    if toCell   then toX,toY    =toCell.cx,toCell.cy end
    if not fromX or not toX then
        -- Fallback: lấy từ grid
        local grid = findBoardGrid(vw, vh)
        if grid then
            local fcell = grid[9-move.r1] and grid[9-move.r1][move.f1]
            local tcell = grid[9-move.r2] and grid[9-move.r2][move.f2]
            if fcell then fromX,fromY = fcell.cx, fcell.cy end
            if tcell then toX,toY = tcell.cx, tcell.cy end
        end
    end
    if not fromX or not toX then
        clearArrows()
        Status.Text = "⚠️ Không tính được tọa độ ô"
        return
    end

    local key = string.format("%d%d-%d%d", move.f1, move.r1, move.f2, move.r2)
    Status.Text = string.format("✅ %s %s%d → %s%d (%.2f)",
        hintMode=="white" and "⚪" or "⚫",
        string.char(64+move.f1), move.r1,
        string.char(64+move.f2), move.r2,
        score or 0)

    if key == lastMoveKey and lastArrowTime > 0 then return end
    lastMoveKey = key
    lastArrowTime = now

    clearArrows()
    local arrowColor = (hintMode == "white") and Config.WhiteArrowColor or Config.BlackArrowColor
    createArrow(Vector2.new(fromX,fromY), Vector2.new(toX,toY), arrowColor)
end

RunService.RenderStepped:Connect(function()
    pcall(update)
end)

-- Áp dụng màu ban đầu
updateButtons()

print("✅ RoChess Solver v11 đã load! Bấm ♟️ để mở menu, rồi ▶️ để bắt đầu.")
