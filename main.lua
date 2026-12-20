--[[
    ========================================================
    ♟️ ROCHESS SOLVER v8 (Đồng hồ 5 phút + Quét ChessUI)
    ========================================================
    - Đọc đồng hồ 5:00 tại PlayerGui.ChessUI.Root.PlayerBar.Clock.Time
    - Trận bắt đầu khi đồng hồ giảm từ 5:00
    - Quét quân trực tiếp từ ChessUI
    - Chỉ vẽ khi tới lượt mình
    - Minimax 2 tầng + Anti-Ban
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
    ArrowColor = Color3.fromRGB(80, 255, 170),
    ArrowTransparency = 0.10,
    ArrowThickness = 0.055,
    ScanInterval = 0.35,
    EngineDepth = 2,
    UseEngine = true,
    ShowHint = true,
    AntiBan = true,
    ArrowLifetime = 3.0,

    -- Đồng hồ 5 phút
    TimerInitialSec = 300, -- 5 phút

    SuspiciousKeywords = {
        "anticheat", "anti-cheat", "suspicious", "violation",
        "detect", "flagged", "cheat", "moderator", "quản trị",
    },
}

-- ========================================================
-- 🎨 OVERLAY
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("RoChessOverlayV8")
    if old then old:Destroy() end
end)

local Overlay = Instance.new("ScreenGui")
Overlay.Name = "RoChessOverlayV8"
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

local function createArrow(from2D, to2D)
    local dir = to2D - from2D
    local len = dir.Magnitude
    if len < 6 then return end
    local angle = math.deg(math.atan2(dir.Y, dir.X))
    local thickness = math.max(6, len * Config.ArrowThickness)

    local body = Instance.new("Frame")
    body.AnchorPoint = Vector2.new(0, 0.5)
    body.Size = UDim2.new(0, len, 0, thickness)
    body.Position = UDim2.new(0, from2D.X, 0, from2D.Y)
    body.BackgroundColor3 = Config.ArrowColor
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
    head.BackgroundColor3 = Config.ArrowColor
    head.BackgroundTransparency = Config.ArrowTransparency
    head.BorderSizePixel = 0
    head.Rotation = 45
    head.ZIndex = 20
    head.Parent = body
end

-- ========================================================
-- ⏱️ ĐỌC ĐỒNG HỒ 5 PHÚT
-- ========================================================
local function parseClock(txt)
    if not txt then return nil end
    local m, s = txt:match("^(%d+):(%d%d)$")
    if m and s then
        return tonumber(m) * 60 + tonumber(s)
    end
    return nil
end

local function getMyClock(vh)
    local chessUi = PlayerGui:FindFirstChild("ChessUI")
    if not chessUi then return nil, "🔍 Chưa có ChessUI" end

    local root = chessUi:FindFirstChild("Root")
    if not root then return nil, "🔍 Chưa có Root" end

    local clocks = {}
    for _, bar in ipairs(root:GetChildren()) do
        if bar.Name == "PlayerBar" then
            local clock = bar:FindFirstChild("Clock")
            if clock then
                local timeLbl = clock:FindFirstChild("Time")
                if timeLbl and timeLbl:IsA("TextLabel") then
                    local sec = parseClock(timeLbl.Text)
                    if sec then
                        table.insert(clocks, {
                            label = timeLbl,
                            sec = sec,
                            text = timeLbl.Text,
                            y = timeLbl.AbsolutePosition.Y,
                        })
                    end
                end
            end
        end
    end

    if #clocks == 0 then return nil, "🔍 Không thấy đồng hồ" end

    -- Chọn đồng hồ ở nửa dưới (của bạn)
    local myClock = clocks[1]
    for _, c in ipairs(clocks) do
        if c.y > vh * 0.4 then
            myClock = c
            break
        end
    end
    return myClock, nil
end

-- ========================================================
-- ♟️ QUÉT BÀN CỜ TRỰC TIẾP TỪ CHESSUI
-- ========================================================
-- Cách 1: tìm 64 ô vuông cùng kích thước, sắp xếp thành 8x8
local function findBoardCells()
    local chessUi = PlayerGui:FindFirstChild("ChessUI")
    if not chessUi then return nil end

    -- Quét tất cả các ô vuông (Frame/ImageButton) có kích thước khá bằng nhau
    local squares = {}
    for _, obj in ipairs(chessUi:GetDescendants()) do
        if (obj:IsA("Frame") or obj:IsA("ImageButton") or obj:IsA("TextButton")) and obj.Visible then
            local s = obj.AbsoluteSize
            if s.X >= 30 and s.X <= 150 and s.Y >= 30 and s.Y <= 150 then
                -- Kiểm tra tỉ lệ vuông
                if math.abs(s.X - s.Y) < 15 then
                    table.insert(squares, {
                        obj = obj,
                        x = obj.AbsolutePosition.X,
                        y = obj.AbsolutePosition.Y,
                        w = s.X,
                        h = s.Y,
                    })
                end
            end
        end
    end

    if #squares < 50 then return nil end

    -- Sắp xếp theo Y (hàng), mỗi hàng 8 ô
    table.sort(squares, function(a, b)
        if math.abs(a.y - b.y) < 10 then return a.x < b.x end
        return a.y < b.y
    end)

    -- Chia thành 8 hàng (mỗi hàng 8 ô)
    local rows = {}
    for i = 1, #squares, 8 do
        local row = {}
        for j = i, math.min(i + 7, #squares) do
            table.insert(row, squares[j])
        end
        if #row == 8 then table.insert(rows, row) end
    end

    if #rows < 8 then return nil end

    return rows  -- rows[rank][file] = { obj, x, y, w, h }
end

-- Nhận diện quân trong 1 ô
local function detectPieceInCell(cell)
    local obj = cell.obj
    -- Tìm ImageLabel/ImageButton con
    for _, child in ipairs(obj:GetDescendants()) do
        if (child:IsA("ImageLabel") or child:IsA("ImageButton")) and child.Visible and child.Image ~= "" then
            local s = child.AbsoluteSize
            if s.X >= 20 and s.X <= 140 then
                local all = (child.Name .. " " .. child.Image):lower()
                local kind = nil
                if all:find("pawn") then kind = "Pawn"
                elseif all:find("knight") or all:find("horse") then kind = "Knight"
                elseif all:find("bishop") then kind = "Bishop"
                elseif all:find("rook") then kind = "Rook"
                elseif all:find("queen") then kind = "Queen"
                elseif all:find("king") then kind = "King" end
                if kind then
                    local isWhite = all:find("white") ~= nil or all:find("light") ~= nil
                    if not isWhite and not all:find("black") and not all:find("dark") then
                        -- Dựa vào màu ảnh
                        local c = child.ImageColor3
                        isWhite = (c.R + c.G + c.B) / 3 > 0.5
                    end
                    return {
                        kind = kind,
                        isWhite = isWhite,
                        obj = child,
                    }
                end
            end
        end
    end
    return nil
end

-- Quét toàn bộ bàn
local function scanBoardFromUI()
    local rows = findBoardCells()
    if not rows then return nil, 0, false end

    local board = {}
    for f = 1, 8 do
        board[f] = {}
        for r = 1, 8 do board[f][r] = nil end
    end

    local count = 0
    local whiteCount, blackCount = 0, 0

    -- rows[1] là hàng trên cùng (rank 8 theo màn hình), rows[8] là dưới cùng (rank 1)
    for r = 1, 8 do
        for f = 1, 8 do
            local cell = rows[r][f]
            if cell then
                local piece = detectPieceInCell(cell)
                if piece then
                    board[f][9 - r] = {   -- rank: hàng dưới cùng (r=8) -> rank 1
                        kind = piece.kind,
                        isWhite = piece.isWhite,
                        obj = piece.obj,
                        cx = cell.x + cell.w / 2,
                        cy = cell.y + cell.h / 2,
                    }
                    count = count + 1
                    if piece.isWhite then whiteCount = whiteCount + 1
                    else blackCount = blackCount + 1 end
                end
            end
        end
    end

    -- Phát hiện bàn cờ lật: nếu hàng dưới cùng (r=8) có nhiều quân Đen -> bạn cầm Đen
    local bottomBlack = 0
    for f = 1, 8 do
        local c = board[f][1]  -- rank 1 = dưới cùng
        if c and not c.isWhite then bottomBlack = bottomBlack + 1 end
    end
    local isFlipped = bottomBlack >= 4

    return board, count, isFlipped
end

-- ========================================================
-- 🧠 ENGINE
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
                    if r==sRank and inB(f,r+dir*2) and not b[f][r+dir*2] then
                        add(f,r,f,r+dir*2)
                    end
                end
                for _,df in ipairs({-1,1}) do
                    if inB(f+df,r+dir) and enemy(b[f+df][r+dir]) then
                        add(f,r,f+df,r+dir)
                    end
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

local function evaluate(b, myColor)
    local s=0
    for f=1,8 do for r=1,8 do
        local c=b[f][r]
        if c then
            local v=VALUE[c.kind] or 0
            local center=(f>=3 and f<=6 and r>=3 and r<=6) and 0.2 or 0
            if (myColor=="white" and c.isWhite) or (myColor=="black" and not c.isWhite) then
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

local function minimax(b, depth, myColor, isMax)
    if depth==0 then return evaluate(b,myColor) end
    local colorToMove = isMax and myColor or (myColor=="white" and "black" or "white")
    local moves = generateMoves(b, colorToMove)
    if #moves==0 then return isMax and -99999 or 99999 end
    local best = isMax and -math.huge or math.huge
    for _,m in ipairs(moves) do
        local moved,cap = applyMove(b,m)
        local val
        if cap and cap.kind=="King" then
            val = isMax and 99999 or -99999
        else
            val = minimax(b, depth-1, myColor, not isMax)
        end
        undoMove(b,m,moved,cap)
        if isMax then best=math.max(best,val) else best=math.min(best,val) end
    end
    return best
end

local function bestMove(b, myColor, depth)
    local moves = generateMoves(b,myColor)
    if #moves==0 then return nil,0 end
    local best,bestScore=nil,-math.huge
    for _,m in ipairs(moves) do
        local moved,cap=applyMove(b,m)
        local val
        if cap and cap.kind=="King" then val=99999
        else val=minimax(b, depth-1, myColor, false) end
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
    local old=CoreGui:FindFirstChild("RoChessMenuV8")
    if old then old:Destroy() end
    local old2=PlayerGui:FindFirstChild("RoChessMenuV8")
    if old2 then old2:Destroy() end
end)

local MenuGui=Instance.new("ScreenGui")
MenuGui.Name="RoChessMenuV8"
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
Menu.Size=UDim2.new(0,280,0,360)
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
Title.Text="ROCHESS SOLVER v8 (5 phút)"
Title.TextColor3=Color3.fromRGB(80,255,170)
Title.TextSize=13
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

local HintToggle=Instance.new("TextButton")
HintToggle.Size=UDim2.new(1,-24,0,40)
HintToggle.Position=UDim2.new(0,12,0,52)
HintToggle.BackgroundColor3=Color3.fromRGB(0,170,100)
HintToggle.Text="🎯 GỢI Ý: BẬT"
HintToggle.TextColor3=Color3.fromRGB(255,255,255)
HintToggle.TextSize=13
HintToggle.Font=Enum.Font.GothamBold
HintToggle.AutoButtonColor=false
HintToggle.Parent=Menu
Instance.new("UICorner",HintToggle).CornerRadius=UDim.new(0,8)

local EngineToggle=Instance.new("TextButton")
EngineToggle.Size=UDim2.new(1,-24,0,34)
EngineToggle.Position=UDim2.new(0,12,0,100)
EngineToggle.BackgroundColor3=Color3.fromRGB(0,170,100)
EngineToggle.Text="🧠 ENGINE: MINIMAX"
EngineToggle.TextColor3=Color3.fromRGB(255,255,255)
EngineToggle.TextSize=12
EngineToggle.Font=Enum.Font.GothamBold
EngineToggle.AutoButtonColor=false
EngineToggle.Parent=Menu
Instance.new("UICorner",EngineToggle).CornerRadius=UDim.new(0,8)

local AntiBanToggle=Instance.new("TextButton")
AntiBanToggle.Size=UDim2.new(1,-24,0,34)
AntiBanToggle.Position=UDim2.new(0,12,0,142)
AntiBanToggle.BackgroundColor3=Color3.fromRGB(0,170,100)
AntiBanToggle.Text="🛡️ ANTI-BAN: BẬT"
AntiBanToggle.TextColor3=Color3.fromRGB(255,255,255)
AntiBanToggle.TextSize=12
AntiBanToggle.Font=Enum.Font.GothamBold
AntiBanToggle.AutoButtonColor=false
AntiBanToggle.Parent=Menu
Instance.new("UICorner",AntiBanToggle).CornerRadius=UDim.new(0,8)

local Status=Instance.new("TextLabel")
Status.Size=UDim2.new(1,-24,0,120)
Status.Position=UDim2.new(0,12,0,184)
Status.BackgroundTransparency=1
Status.Text="Chờ trận (5:00)..."
Status.TextColor3=Color3.fromRGB(180,180,200)
Status.TextSize=11
Status.Font=Enum.Font.Gotham
Status.TextXAlignment=Enum.TextXAlignment.Left
Status.TextWrapped=true
Status.Parent=Menu

-- Kéo thả & click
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

HintToggle.MouseButton1Click:Connect(function()
    Config.ShowHint=not Config.ShowHint
    if Config.ShowHint then
        HintToggle.Text="🎯 GỢI Ý: BẬT"; HintToggle.BackgroundColor3=Color3.fromRGB(0,170,100)
    else
        HintToggle.Text="🎯 GỢI Ý: TẮT"; HintToggle.BackgroundColor3=Color3.fromRGB(60,60,70)
        clearArrows()
    end
end)

EngineToggle.MouseButton1Click:Connect(function()
    Config.UseEngine=not Config.UseEngine
    if Config.UseEngine then
        EngineToggle.Text="🧠 ENGINE: MINIMAX"; EngineToggle.BackgroundColor3=Color3.fromRGB(0,170,100)
    else
        EngineToggle.Text="🧠 ENGINE: KHAI CUỘC"; EngineToggle.BackgroundColor3=Color3.fromRGB(60,60,70)
    end
end)

AntiBanToggle.MouseButton1Click:Connect(function()
    Config.AntiBan=not Config.AntiBan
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
-- 🚀 LOOP
-- ========================================================
local lastScan=0
local lastBoardHash=""
local lastArrowTime=0
local lastMoveKey=""
local lastClockSec=nil
local clockRunning=false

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

    -- 1. Đồng hồ 5 phút
    local vw,vh=getViewport()
    local myClock,clockErr=getMyClock(vh)

    if not myClock then
        clearArrows()
        Status.Text=clockErr or "⏱️ Chưa có đồng hồ"
        return
    end

    local sec=myClock.sec
    local display=string.format("%d:%02d",math.floor(sec/60),sec%60)

    -- Trận bắt đầu khi đồng hồ giảm lần đầu
    if lastClockSec==nil then
        lastClockSec=sec
        Status.Text="⏱️ Chờ trận... ("..display..")"
        return
    end

    if sec < lastClockSec then
        clockRunning=true
    elseif sec > lastClockSec then
        clockRunning=false
        lastBoardHash=""
    end
    lastClockSec=sec

    if not clockRunning then
        clearArrows()
        Status.Text="⏸️ Chưa bắt đầu ("..display..")"
        return
    end

    -- 2. Quét bàn cờ từ ChessUI
    local board,count,isFlipped=scanBoardFromUI()
    if not board or count<4 then
        clearArrows()
        Status.Text="⏱️ "..display.." | ⚠️ Quét bàn: "..count.." quân"
        return
    end

    local myColor = isFlipped and "black" or "white"

    -- 3. Bàn cờ thay đổi -> có nước đi mới
    local curHash=boardHash(board)
    if curHash==lastBoardHash then
        Status.Text=string.format("⏱️ %s | ⏳ Chờ tới lượt...",display)
        return
    end
    lastBoardHash=curHash

    -- 4. Engine chọn nước
    local move,score
    if Config.UseEngine then
        move,score=bestMove(cloneBoard(board), myColor, Config.EngineDepth)
    end
    if not move then
        clearArrows()
        Status.Text="⏱️ "..display.." | ⚠️ Không có nước"
        return
    end

    -- 5. Lấy tọa độ 2D của 2 ô từ board (đã lưu cx, cy khi quét)
    local fromCell=board[move.f1][move.r1]
    local toCell=board[move.f2][move.r2]
    local fromX,fromY,toX,toY
    if fromCell then fromX,fromY=fromCell.cx,fromCell.cy end
    if toCell then toX,toY=toCell.cx,toCell.cy end

    -- Nếu ô đích trống -> dùng tọa độ lưới suy ra
    local rows=findBoardCells()
    if rows and (not fromX or not toX) then
        local cellF=rows[9-move.r1] and rows[9-move.r1][move.f1]
        local cellT=rows[9-move.r2] and rows[9-move.r2][move.f2]
        if cellF then fromX,fromY=cellF.x+cellF.w/2, cellF.y+cellF.h/2 end
        if cellT then toX,toY=cellT.x+cellT.w/2, cellT.y+cellT.h/2 end
    end

    if not fromX or not toX then
        clearArrows()
        Status.Text="⚠️ Không tính được tọa độ ô"
        return
    end

    local key=string.format("%d%d-%d%d",move.f1,move.r1,move.f2,move.r2)
    Status.Text=string.format("⏱️ %s\n✅ %s%d → %s%d (%.2f)",
        display,
        string.char(64+move.f1),move.r1,
        string.char(64+move.f2),move.r2,
        score or 0)

    if key==lastMoveKey and lastArrowTime>0 then return end
    lastMoveKey=key
    lastArrowTime=now

    clearArrows()
    if not Config.ShowHint then return end
    createArrow(Vector2.new(fromX,fromY), Vector2.new(toX,toY))
end

RunService.RenderStepped:Connect(function()
    pcall(update)
end)

print("✅ RoChess Solver v8 (5 phút) đã load!")
