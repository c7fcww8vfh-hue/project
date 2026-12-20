--[[
    ========================================================
    ♟️ ROCHESS SOLVER v9 (Full Hint + Clock + ChessUI)
    ========================================================
    - Đọc đồng hồ thực tế: ChessUI.Root.PlayerBar.Clock.Time
    - Trận bắt đầu khi đồng hồ bắt đầu đếm ngược (giảm)
    - Quét kĩ bàn cờ 8x8 trong ChessUI (tự nhận lật)
    - Nhận diện quân: Name / Image / Màu
    - Chỉ vẽ khi tới lượt bạn
    - Engine minimax 2 tầng: chiếu bí > ăn quân > trung tâm
    - Menu kéo thả + Anti-Ban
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
    ScanInterval = 0.30,
    EngineDepth = 2,
    UseEngine = true,
    ShowHint = true,
    AntiBan = true,
    ArrowLifetime = 3.0,
    Debug = true,

    SuspiciousKeywords = {
        "anticheat", "anti-cheat", "suspicious", "violation",
        "detect", "flagged", "cheat", "moderator", "quản trị",
    },
}

-- ========================================================
-- 🎨 OVERLAY (Mũi tên)
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("RoChessOverlayV9")
    if old then old:Destroy() end
end)

local Overlay = Instance.new("ScreenGui")
Overlay.Name = "RoChessOverlayV9"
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
-- 🧰 UTILS
-- ========================================================
local function getViewport()
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(2400, 1080)
    return vp.X, vp.Y
end

-- ========================================================
-- ⏱️ ĐỌC ĐỒNG HỒ THỰC TẾ TỪ ChessUI
-- ========================================================
local function parseClock(txt)
    if not txt then return nil end
    -- Hỗ trợ M:SS hoặc MM:SS
    local m, s = txt:match("^(%d+):(%d%d)$")
    if m and s then return tonumber(m) * 60 + tonumber(s) end
    return nil
end

local function getClockLabels()
    local result = {}
    local chessUI = PlayerGui:FindFirstChild("ChessUI")
    if not chessUI then return result end
    local root = chessUI:FindFirstChild("Root")
    if not root then return result end

    for _, bar in ipairs(root:GetChildren()) do
        if bar.Name == "PlayerBar" then
            local clock = bar:FindFirstChild("Clock")
            if clock then
                local timeLbl = clock:FindFirstChild("Time")
                if timeLbl and timeLbl:IsA("TextLabel") then
                    table.insert(result, timeLbl)
                end
            end
        end
    end
    return result
end

-- Chọn đồng hồ của người chơi (nằm nửa dưới màn hình)
local function getMyClock(vh)
    local labels = getClockLabels()
    if #labels == 0 then return nil, "Không thấy ChessUI Clock" end
    local best = labels[1]
    for _, lbl in ipairs(labels) do
        if lbl.AbsolutePosition.Y > vh * 0.4 then best = lbl; break end
    end
    local sec = parseClock(best.Text)
    if not sec then return nil, "Đồng hồ sai định dạng: "..tostring(best.Text) end
    return { label = best, sec = sec, text = best.Text, y = best.AbsolutePosition.Y }, nil
end

-- ========================================================
-- ♟️ QUÉT BÀN CỜ TỪ ChessUI
-- ========================================================
-- Tìm khung bàn cờ 8x8: 64 ô vuông cùng kích thước
local function findBoardGrid(chessUI, vw, vh)
    local cells = {}
    for _, obj in ipairs(chessUI:GetDescendants()) do
        if obj.Visible and (obj:IsA("Frame") or obj:IsA("ImageButton") or obj:IsA("TextButton")) then
            local s = obj.AbsoluteSize
            -- Ô bàn cờ có kích thước vuông vắn tầm 30..160px
            if s.X >= 25 and s.X <= 160 and math.abs(s.X - s.Y) < 15 then
                local p = obj.AbsolutePosition
                -- Chỉ nằm trong vùng màn hình bàn cờ (tránh nút menu)
                if p.X > vw * 0.02 and p.X < vw * 0.98 and p.Y > vh * 0.10 and p.Y < vh * 0.75 then
                    table.insert(cells, {
                        obj = obj,
                        x = p.X, y = p.Y,
                        w = s.X, h = s.Y,
                        cx = p.X + s.X / 2,
                        cy = p.Y + s.Y / 2,
                    })
                end
            end
        end
    end

    if #cells < 50 then return nil end

    -- Sắp xếp theo Y (hàng) và X (cột)
    table.sort(cells, function(a, b)
        if math.abs(a.y - b.y) < 12 then return a.x < b.x end
        return a.y < b.y
    end)

    -- Chia thành 8 hàng, mỗi hàng 8 ô
    local rows = {}
    local currentRow = {}
    local lastY = cells[1].y
    for _, c in ipairs(cells) do
        if math.abs(c.y - lastY) > 12 then
            if #currentRow == 8 then table.insert(rows, currentRow) end
            currentRow = {}
            lastY = c.y
        end
        table.insert(currentRow, c)
        if #currentRow == 8 then
            table.sort(currentRow, function(a, b) return a.x < b.x end)
        end
    end
    if #currentRow == 8 then table.insert(rows, currentRow) end

    if #rows < 8 then return nil end

    -- Trả về 8x8 (rows[1] = hàng trên cùng, rows[8] = hàng dưới cùng)
    local grid = {}
    for r = 1, 8 do
        grid[r] = rows[r]
    end
    return grid
end

-- Nhận diện quân cờ bên trong 1 ô
local function getPieceInCell(cell)
    local obj = cell.obj
    local candidates = {}
    -- Quét con của ô
    for _, child in ipairs(obj:GetDescendants()) do
        if (child:IsA("ImageLabel") or child:IsA("ImageButton")) and child.Visible and child.Image ~= "" then
            local s = child.AbsoluteSize
            if s.X >= 20 and s.X <= 140 then
                table.insert(candidates, child)
            end
        end
    end
    -- Nếu không có con, kiểm tra chính obj (nếu là ImageButton/ImageLabel có ảnh)
    if #candidates == 0 and obj.Image and obj.Image ~= "" then
        table.insert(candidates, obj)
    end

    for _, c in ipairs(candidates) do
        local s = (c.Name or "") .. " " .. (c.Image or "")
        local lower = s:lower()
        local kind = nil
        if lower:find("pawn") then kind = "Pawn"
        elseif lower:find("knight") or lower:find("horse") then kind = "Knight"
        elseif lower:find("bishop") then kind = "Bishop"
        elseif lower:find("rook") then kind = "Rook"
        elseif lower:find("queen") then kind = "Queen"
        elseif lower:find("king") then kind = "King" end
        if kind then
            local isWhite = nil
            if lower:find("white") or lower:find("light") then isWhite = true
            elseif lower:find("black") or lower:find("dark") then isWhite = false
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

-- Quét bàn cờ -> board[file][rank] = {kind, isWhite, cx, cy}
-- rank 1 = dưới cùng (theo góc nhìn quân Trắng)
local function scanBoard(vw, vh)
    local chessUI = PlayerGui:FindFirstChild("ChessUI")
    if not chessUI then return nil, 0, false end

    local grid = findBoardGrid(chessUI, vw, vh)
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
                -- r=1 là hàng trên màn hình (rank 8 nếu không lật)
                -- r=8 là hàng dưới màn hình (rank 1 nếu không lật)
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

    -- Phát hiện bàn lật: nếu hàng dưới cùng toàn quân Đen -> bạn cầm Đen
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
    local old=CoreGui:FindFirstChild("RoChessMenuV9")
    if old then old:Destroy() end
    local old2=PlayerGui:FindFirstChild("RoChessMenuV9")
    if old2 then old2:Destroy() end
end)

local MenuGui=Instance.new("ScreenGui")
MenuGui.Name="RoChessMenuV9"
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
Title.Text="ROCHESS SOLVER v9"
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
-- 🚀 LOOP CHÍNH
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

    local vw,vh=getViewport()

    -- 1. Đọc đồng hồ
    local myClock, clockErr = getMyClock(vh)
    if not myClock then
        clearArrows()
        Status.Text=clockErr or "⏱️ Chưa có đồng hồ"
        return
    end

    local sec=myClock.sec
    local display=string.format("%d:%02d",math.floor(sec/60),sec%60)

    -- Xác định trận đã bắt đầu: đồng hồ giảm lần đầu
    if lastClockSec==nil then
        lastClockSec=sec
        Status.Text="⏱️ Chờ trận... ("..display..")"
        return
    end
    if sec < lastClockSec then clockRunning=true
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

    -- 2. Quét bàn cờ
    local board,count,isFlipped = scanBoard(vw, vh)
    if not board or count<4 then
        clearArrows()
        Status.Text=string.format("⏱️ %s | ⚠️ Quét bàn: %d quân", display, count or 0)
        return
    end

    local myColor = isFlipped and "black" or "white"

    -- 3. Bàn cờ đổi -> có nước đi mới
    local curHash = boardHash(board)
    if curHash == lastBoardHash then
        Status.Text=string.format("⏱️ %s | ⏳ Chờ tới lượt...", display)
        return
    end
    lastBoardHash = curHash

    -- 4. Engine tính nước
    local move, score
    if Config.UseEngine then
        move, score = bestMove(cloneBoard(board), myColor, Config.EngineDepth)
    else
        -- Khai cuộc đơn giản: đi pawn giữa
        for f=1,8 do for r=1,8 do
            local c=board[f][r]
            if c and c.kind=="Pawn" and ((myColor=="white" and c.isWhite) or (myColor=="black" and not c.isWhite)) then
                local dir = myColor=="white" and 1 or -1
                if not board[f][r+dir] and not board[f][r+dir*2] then
                    move={ f1=f,r1=r,f2=f,r2=r+dir*2 }
                    break
                end
            end
        end end
    end

    if not move then
        clearArrows()
        Status.Text=string.format("⏱️ %s | ⚠️ Không có nước", display)
        return
    end

    -- 5. Lấy tọa độ 2D cho mũi tên
    local fromCell = board[move.f1][move.r1]
    local toCell   = board[move.f2][move.r2]
    local fromX,fromY,toX,toY
    if fromCell then fromX,fromY=fromCell.cx,fromCell.cy end
    if toCell   then toX,toY    =toCell.cx,toCell.cy end

    if not fromX or not toX then
        -- Fallback: dùng lưới đã quét
        local grid = findBoardGrid(PlayerGui.ChessUI, vw, vh)
        if grid then
            local fcell = grid[9-move.r1] and grid[9-move.r1][move.f1]
            local tcell = grid[9-move.r2] and grid[9-move.r2][move.f2]
            if fcell then fromX,fromY = fcell.cx,fcell.cy end
            if tcell then toX,toY     = tcell.cx,tcell.cy end
        end
    end
    if not fromX or not toX then
        clearArrows()
        Status.Text=string.format("⏱️ %s | ⚠️ Không tính được tọa độ ô", display)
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

print("✅ RoChess Solver v9 (Full Hint + Clock) đã load!")
