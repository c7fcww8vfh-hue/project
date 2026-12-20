--[[
    ========================================================
    ♟️ ROCHESS SOLVER v6 (Phát hiện trận qua đồng hồ 5 phút)
    ========================================================
    - Đọc đồng hồ M:SS (5:00 -> 4:59...) -> trận đã bắt đầu
    - Chỉ vẽ mũi tên khi đồng hồ đang chạy
    - Tự nhận diện lật bàn (Trắng/Đen)
    - Minimax 2 tầng
    - Anti-Ban + Menu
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
    ArrowTransparency = 0.12,
    ArrowThickness = 0.06,

    ScanInterval = 0.35,
    EngineDepth = 2,
    UseEngine = true,
    ShowHint = true,
    AntiBan = true,
    ArrowLifetime = 2.5,

    -- Vùng bàn cờ theo tỉ lệ màn hình
    BoardLeft   = 0.055,
    BoardTop    = 0.165,
    BoardRight  = 0.945,
    BoardBottom = 0.618,

    MinPieceSize = 25,

    -- Đồng hồ trận đấu (5 phút)
    TimerInitialSec = 300,
    TimerToleranceSec = 15, -- dung sai khi kiểm tra

    SuspiciousKeywords = {
        "anticheat", "anti-cheat", "suspicious", "violation",
        "detect", "flagged", "cheat", "moderator", "quản trị",
    },
}

-- ========================================================
-- 🎨 OVERLAY
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("RoChessOverlayV6")
    if old then old:Destroy() end
end)

local Overlay = Instance.new("ScreenGui")
Overlay.Name = "RoChessOverlayV6"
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
-- 🧰 VIEWPORT + CELL
-- ========================================================
local function getViewport()
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(2400, 1080)
    return vp.X, vp.Y
end

local function cellCenter(fileIdx, rankIdx, vw, vh)
    local left   = Config.BoardLeft   * vw
    local top    = Config.BoardTop    * vh
    local right  = Config.BoardRight  * vw
    local bottom = Config.BoardBottom * vh
    local cw = (right - left) / 8
    local ch = (bottom - top) / 8
    local x = left + (fileIdx - 0.5) * cw
    local y = top  + (rankIdx - 0.5) * ch
    return x, y, cw, ch
end

-- ========================================================
-- 🎯 NHẬN DIỆN QUÂN
-- ========================================================
local function detectPieceAt(fileIdx, rankIdx, vw, vh, isFlipped)
    local cx, cy, cw, ch = cellCenter(fileIdx, rankIdx, vw, vh)
    local found = nil

    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("ImageLabel") or obj:IsA("ImageButton")) and obj.Visible and obj.Image ~= "" then
                local pos = obj.AbsolutePosition
                local size = obj.AbsoluteSize
                if size.X >= Config.MinPieceSize and size.X <= cw * 1.1
                and size.Y >= Config.MinPieceSize and size.Y <= ch * 1.1 then
                    local centerX = pos.X + size.X / 2
                    local centerY = pos.Y + size.Y / 2
                    if math.abs(centerX - cx) < cw * 0.45
                    and math.abs(centerY - cy) < ch * 0.45 then
                        found = {
                            obj = obj, name = obj.Name,
                            image = obj.Image, color = obj.ImageColor3,
                        }
                        return
                    end
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    if found then return found end

    local function scan2(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("Frame") or obj:IsA("ImageLabel") or obj:IsA("ImageButton")) and obj.Visible then
                local name = obj.Name:lower()
                if name:find("piece") or name:find("white") or name:find("black")
                or name:find("pawn") or name:find("knight") or name:find("rook")
                or name:find("bishop") or name:find("queen") or name:find("king") then
                    local pos = obj.AbsolutePosition
                    local size = obj.AbsoluteSize
                    local centerX = pos.X + size.X / 2
                    local centerY = pos.Y + size.Y / 2
                    if math.abs(centerX - cx) < cw * 0.45
                    and math.abs(centerY - cy) < ch * 0.45 then
                        found = {
                            obj = obj, name = obj.Name,
                            color = obj.BackgroundColor3,
                        }
                        return
                    end
                end
            end
        end
    end
    pcall(function() scan2(PlayerGui) end)
    return found
end

local function getPieceKind(piece)
    if not piece then return nil end
    local all = ((piece.name or "") .. " " .. (piece.image or "")):lower()
    if all:find("pawn") or all:find("tot") then return "Pawn" end
    if all:find("knight") or all:find("ngua") or all:find("horse") then return "Knight" end
    if all:find("bishop") or all:find("tuong") then return "Bishop" end
    if all:find("rook") or all:find("xe") then return "Rook" end
    if all:find("queen") or all:find("hau") then return "Queen" end
    if all:find("king") or all:find("vua") then return "King" end
    return nil
end

local function getPieceColor(piece, rankIdx, isFlipped)
    if not piece then return nil end
    local all = ((piece.name or "") .. " " .. (piece.image or "")):lower()
    if all:find("white") or all:find("light") or all:find("trang") then return true end
    if all:find("black") or all:find("dark") or all:find("den") then return false end

    if not isFlipped then
        if rankIdx <= 2 then return true end
        if rankIdx >= 7 then return false end
    else
        if rankIdx >= 7 then return true end
        if rankIdx <= 2 then return false end
    end

    if piece.color then
        local c = piece.color
        if (c.R + c.G + c.B) / 3 > 0.5 then return true end
    end
    return nil
end

local function scanBoard(vw, vh)
    local rawFlipTest = 0
    for f = 1, 8 do
        local piece = detectPieceAt(f, 8, vw, vh, false)
        if piece then
            local s = ((piece.name or "") .. " " .. (piece.image or "")):lower()
            if s:find("black") or s:find("dark") then
                rawFlipTest = rawFlipTest + 1
            end
        end
    end
    local isFlipped = rawFlipTest >= 4

    local board = {}
    for f = 1, 8 do
        board[f] = {}
        for r = 1, 8 do board[f][r] = nil end
    end
    local count = 0
    for f = 1, 8 do
        for r = 1, 8 do
            local piece = detectPieceAt(f, r, vw, vh, isFlipped)
            if piece then
                local kind = getPieceKind(piece)
                local isWhite = getPieceColor(piece, r, isFlipped)
                if kind and isWhite ~= nil then
                    board[f][r] = { kind = kind, isWhite = isWhite, obj = piece.obj }
                    count = count + 1
                end
            end
        end
    end
    return board, count, isFlipped
end

-- ========================================================
-- ⏱️ ĐỌC ĐỒNG HỒ M:SS
-- ========================================================
local function parseClockString(txt)
    if not txt then return nil end
    -- M:SS hoặc MM:SS
    local m, s = txt:match("^(%d+):(%d%d)$")
    if m and s then
        return tonumber(m) * 60 + tonumber(s)
    end
    return nil
end

-- Tìm tất cả đồng hồ trong PlayerGui
-- Trả về: { { obj = obj, sec = số giây, pos = Vector2 } }
local function scanClocks()
    local clocks = {}
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj:IsA("TextLabel") and obj.Visible then
                local txt = obj.Text
                if txt then
                    local sec = parseClockString(txt:match("^%s*(.-)%s*$"))
                    if sec and sec >= 0 and sec <= 900 then
                        table.insert(clocks, {
                            obj = obj,
                            sec = sec,
                            pos = obj.AbsolutePosition,
                        })
                    end
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    return clocks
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
    local old=CoreGui:FindFirstChild("RoChessMenuV6")
    if old then old:Destroy() end
    local old2=PlayerGui:FindFirstChild("RoChessMenuV6")
    if old2 then old2:Destroy() end
end)

local MenuGui=Instance.new("ScreenGui")
MenuGui.Name="RoChessMenuV6"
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
Menu.Size=UDim2.new(0,280,0,380)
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
Title.Text="ROCHESS SOLVER v6"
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
Status.Text="Chờ trận..."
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
local lastScan = 0
local lastBoardHash = ""
local lastArrowTime = 0
local myTurnActive = false
local lastMoveKey = ""
local detectedMyColor = "white"
local detectedFlipped = false

-- Timer tracking
local lastClockSec = nil
local clockRunning = false
local matchStartedAt = 0

local function boardHash(board)
    local parts = {}
    for f=1,8 do
        for r=1,8 do
            local c = board[f][r]
            if c then
                table.insert(parts, string.format("%d%d%s%s",
                    f, r, c.kind, c.isWhite and "W" or "B"))
            end
        end
    end
    return table.concat(parts, "|")
end

-- Xác định trận đã bắt đầu chưa: kiểm tra đồng hồ
-- Trả về (started, displayText)
local function checkMatchStarted()
    local clocks = scanClocks()
    if #clocks == 0 then
        return false, "🔍 Không thấy đồng hồ"
    end

    -- Chọn đồng hồ của mình (của người chơi) - đồng hồ có giá trị thấp nhất HOẶC ở gần đáy màn hình
    -- Theo ảnh: 4:51 ở trên (đối thủ) - 4:40 ở dưới (mình)
    -- Đơn giản: chọn đồng hồ ở nửa dưới (y > 0.5 * vh)
    local vw, vh = getViewport()
    local myClock = nil
    for _, c in ipairs(clocks) do
        if c.pos.Y > vh * 0.5 then
            if not myClock or c.sec < myClock.sec then
                myClock = c
            end
        end
    end
    if not myClock then
        -- fallback: lấy đồng hồ đầu tiên
        myClock = clocks[1]
    end

    local sec = myClock.sec
    local m = math.floor(sec / 60)
    local s = sec % 60
    local display = string.format("%d:%02d", m, s)

    -- So sánh với lần trước để biết đồng hồ đang chạy
    if lastClockSec == nil then
        lastClockSec = sec
        return false, "⏱️ Chờ đồng hồ chạy ("..display..")"
    end

    if sec < lastClockSec then
        -- Đang giảm -> trận đã bắt đầu
        clockRunning = true
        lastClockSec = sec
        if matchStartedAt == 0 then matchStartedAt = tick() end
        return true, "▶️ Trận đang diễn ra ("..display..")"
    elseif sec > lastClockSec then
        -- Tăng -> reset ván mới
        clockRunning = false
        lastClockSec = sec
        matchStartedAt = 0
        return false, "🔄 Ván mới ("..display..")"
    end
    lastClockSec = sec
    return clockRunning, "⏸️ Đồng hồ chưa chạy ("..display..")"
end

local function update()
    local now = tick()
    if now - lastScan < (Config.ScanInterval + (math.random()*0.3-0.15)) then return end
    lastScan = now

    if Config.AntiBan and checkSuspicious() then
        clearArrows()
        Status.Text = "⚠️ Phát hiện từ khoá đáng ngờ"
        return
    end

    if lastArrowTime > 0 and now - lastArrowTime > Config.ArrowLifetime then
        clearArrows()
        lastArrowTime = 0
    end

    -- 1. Kiểm tra đồng hồ trận đấu
    local started, timerText = checkMatchStarted()

    -- 2. Quét bàn cờ
    local vw, vh = getViewport()
    local board, count, isFlipped = scanBoard(vw, vh)

    detectedFlipped = isFlipped
    detectedMyColor = isFlipped and "black" or "white"

    -- 3. Nếu trận chưa bắt đầu -> không vẽ gì
    if not started then
        clearArrows()
        Status.Text = timerText .. "\nQuân: " .. count
        lastBoardHash = ""
        myTurnActive = false
        return
    end

    -- 4. Đã bắt đầu -> kiểm tra quân
    if count < 4 then
        clearArrows()
        Status.Text = timerText .. "\n⚠️ Không thấy quân"
        return
    end

    -- 5. Phát hiện nước đi mới
    local curHash = boardHash(board)
    if curHash ~= lastBoardHash then
        myTurnActive = true
        lastBoardHash = curHash
    end

    if not myTurnActive then
        Status.Text = timerText .. "\n⏳ Chờ tới lượt..."
        return
    end

    -- 6. Tính nước đi tốt nhất
    local now2 = tick()
    if lastArrowTime > 0 and now2 - lastArrowTime < 0.5 then return end

    local move, score
    if Config.UseEngine then
        move, score = bestMove(cloneBoard(board), detectedMyColor, Config.EngineDepth)
    end

    if not move then
        clearArrows()
        Status.Text = timerText .. "\n⚠️ Không có nước"
        return
    end

    -- 7. Vẽ mũi tên
    local fromX, fromY = cellCenter(move.f1, move.r1, vw, vh)
    local toX, toY = cellCenter(move.f2, move.r2, vw, vh)
    local key = string.format("%d%d-%d%d", move.f1, move.r1, move.f2, move.r2)

    Status.Text = timerText .. string.format("\n✅ %s%d → %s%d (%.2f)",
        string.char(64+move.f1), move.r1,
        string.char(64+move.f2), move.r2,
        score or 0)

    if key == lastMoveKey and lastArrowTime > 0 then return end
    lastMoveKey = key
    lastArrowTime = now

    clearArrows()
    if not Config.ShowHint then return end

    createArrow(Vector2.new(fromX, fromY), Vector2.new(toX, toY))
end

RunService.RenderStepped:Connect(function()
    pcall(update)
end)

print("✅ RoChess Solver v6 đã load! Đồng hồ 5 phút chạy -> tự vẽ mũi tên.")
