--[[
    ========================================================
    ♟️ ROCHESS SOLVER v12 (Chuẩn 100% theo Console ChessUI)
    ========================================================
    - Quét đúng ChessUI.Root.Board.Squares (bỏ qua Floater nền)
    - Tự học 12 loại quân từ thế cờ ban đầu (Dynamic Learning)
    - Đọc đồng hồ mọi chế độ (5:00 / 10:00 / 3:00...)
    - Có nút ▶️ BẮT ĐẦU HINT thủ công
    - Hint Trắng / Hint Đen / Auto + Minimax 2 tầng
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
    ArrowThickness = 0.06,
    ScanInterval = 0.35,
    EngineDepth = 2,
    ShowHint = true,
    AntiBan = true,
    ArrowLifetime = 3.5,
    Debug = true,
}

-- ========================================================
-- 🎨 OVERLAY
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("RoChessOverlayV12")
    if old then old:Destroy() end
end)

local Overlay = Instance.new("ScreenGui")
Overlay.Name = "RoChessOverlayV12"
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
    body.ZIndex = 25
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
    head.ZIndex = 25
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

local function parseClock(txt)
    if not txt then return nil end
    local m, s = txt:match("^(%d+):(%d%d)$")
    if m and s then return tonumber(m) * 60 + tonumber(s) end
    return nil
end

-- Lấy 2 đồng hồ từ ChessUI.Root.PlayerBar
local function getClocks()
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
                    local sec = parseClock(timeLbl.Text)
                    if sec then
                        table.insert(result, {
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
    return result
end

-- ========================================================
-- ♟️ QUÉT BÀN CỜ TỪ ChessUI.Root.Board.Squares
-- ========================================================
-- Tìm các ô bàn cờ (chỉ trong Board.Squares, bỏ qua Highlights)
local function findSquareCells()
    local chessUI = PlayerGui:FindFirstChild("ChessUI")
    if not chessUI then return nil end
    local root = chessUI:FindFirstChild("Root")
    if not root then return nil end
    local board = root:FindFirstChild("Board")
    if not board then return nil end
    local squares = board:FindFirstChild("Squares")
    if not squares then return nil end

    local cells = {}
    local function scan(parent)
        for _, obj in ipairs(parent:GetChildren()) do
            -- Bỏ qua Highlights
            if obj.Name == "Highlights" then
                -- không quét vào đây
            else
                if obj:IsA("Frame") or obj:IsA("ImageButton") or obj:IsA("TextButton") then
                    local s = obj.AbsoluteSize
                    if s.X >= 25 and s.X <= 160 and math.abs(s.X - s.Y) <= 12 then
                        local p = obj.AbsolutePosition
                        table.insert(cells, {
                            obj = obj,
                            x = p.X, y = p.Y,
                            w = s.X, h = s.Y,
                            cx = p.X + s.X/2,
                            cy = p.Y + s.Y/2,
                        })
                    end
                end
                -- Có thể ô nằm trong container con
                if #obj:GetChildren() > 0 and not obj:IsA("ImageLabel") then
                    -- Chỉ đệ quy thêm 1 cấp nếu chưa đủ ô
                end
            end
        end
    end
    scan(squares)

    -- Nếu chưa đủ 64 ô trực tiếp, quét sâu hơn 1 cấp (trừ Highlights)
    if #cells < 60 then
        for _, child in ipairs(squares:GetChildren()) do
            if child.Name ~= "Highlights" then
                for _, obj in ipairs(child:GetChildren()) do
                    if obj:IsA("Frame") or obj:IsA("ImageButton") or obj:IsA("TextButton") then
                        local s = obj.AbsoluteSize
                        if s.X >= 25 and s.X <= 160 and math.abs(s.X - s.Y) <= 12 then
                            local p = obj.AbsolutePosition
                            table.insert(cells, {
                                obj = obj, x = p.X, y = p.Y, w = s.X, h = s.Y,
                                cx = p.X + s.X/2, cy = p.Y + s.Y/2,
                            })
                        end
                    end
                end
            end
        end
    end

    if #cells < 60 then return nil end

    -- Sắp xếp thành 8 hàng x 8 cột
    table.sort(cells, function(a, b)
        if math.abs(a.y - b.y) < 15 then return a.x < b.x end
        return a.y < b.y
    end)

    local rows = {}
    local cur = {}
    local lastY = cells[1].y
    for _, c in ipairs(cells) do
        if math.abs(c.y - lastY) > 15 then
            if #cur >= 8 then
                table.sort(cur, function(a,b) return a.x < b.x end)
                table.insert(rows, cur)
            end
            cur = {}
            lastY = c.y
        end
        table.insert(cur, c)
    end
    if #cur >= 8 then
        table.sort(cur, function(a,b) return a.x < b.x end)
        table.insert(rows, cur)
    end
    if #rows < 8 then return nil end

    local grid = {}
    for r = 1, 8 do
        grid[r] = {}
        for f = 1, 8 do
            grid[r][f] = rows[r][f]
        end
    end
    return grid
end

-- Tìm ảnh quân cờ bên trong 1 ô (an toàn, không gọi .Image trên Frame)
local function getPieceImageInCell(cell)
    local obj = cell.obj
    -- 1. Tìm con trực tiếp là ImageLabel/ImageButton có ảnh
    for _, child in ipairs(obj:GetDescendants()) do
        if (child:IsA("ImageLabel") or child:IsA("ImageButton")) and child.Visible then
            local img = child.Image
            if img and img ~= "" then
                local s = child.AbsoluteSize
                if s.X >= 20 and s.X <= 140 then
                    return child
                end
            end
        end
    end
    -- 2. Nếu chính ô là ImageButton/ImageLabel có ảnh (không phải nền ô)
    if obj:IsA("ImageButton") or obj:IsA("ImageLabel") then
        local img = obj.Image
        if img and img ~= "" and #obj:GetChildren() == 0 then
            -- Kiểm tra kích thước ảnh quân (thường nhỏ hơn ô một chút)
            return obj
        end
    end
    return nil
end

-- Học bảng ánh xạ ImageId -> {kind, isWhite}
local learnedPieces = {} -- [imageId] = {kind=..., isWhite=...}

local function learnFromInitialSetup(board)
    -- Đếm số quân
    local count = 0
    for f=1,8 do for r=1,8 do if board[f][r] then count = count + 1 end end end
    if count ~= 32 then return end

    -- Xác định trắng/đen theo vị trí (hàng 1-2 Trắng, 7-8 Đen nếu không lật)
    -- Dò xem hàng 1 có quân Trắng hay Đen dựa trên màu/tên
    local function guessColor(obj, rank)
        local all = ((obj.Name or "") .. " " .. (obj.Image or "")):lower()
        if all:find("white") or all:find("light") then return true end
        if all:find("black") or all:find("dark") then return false end
        -- Mặc định: rank 1-2 Trắng, 7-8 Đen
        if rank <= 2 then return true end
        if rank >= 7 then return false end
        return nil
    end

    local function guessKind(obj, rank, file)
        local all = ((obj.Name or "") .. " " .. (obj.Image or "")):lower()
        if all:find("pawn") then return "Pawn" end
        if all:find("knight") or all:find("horse") then return "Knight" end
        if all:find("bishop") then return "Bishop" end
        if all:find("rook") then return "Rook" end
        if all:find("queen") then return "Queen" end
        if all:find("king") then return "King" end
        -- Suy từ vị trí chuẩn
        if rank == 2 or rank == 7 then return "Pawn" end
        if rank == 1 or rank == 8 then
            if file == 1 or file == 8 then return "Rook" end
            if file == 2 or file == 7 then return "Knight" end
            if file == 3 or file == 6 then return "Bishop" end
            if file == 4 then return "Queen" end
            if file == 5 then return "King" end
        end
        return nil
    end

    for f=1,8 do
        for r=1,8 do
            local c = board[f][r]
            if c and c.imageId then
                local isWhite = guessColor(c.obj, r)
                local kind = guessKind(c.obj, r, f)
                if isWhite ~= nil and kind then
                    learnedPieces[c.imageId] = { kind = kind, isWhite = isWhite }
                end
            end
        end
    end
end

-- Quét toàn bộ bàn cờ -> board[f][rank] = { kind, isWhite, cx, cy, imageId }
local function scanBoard()
    local grid = findSquareCells()
    if not grid then return nil, 0, false end

    local board = {}
    for f=1,8 do board[f] = {} end
    local count = 0
    local bottomBlack, bottomWhite = 0, 0
    local initialSetup = {}

    for r=1,8 do
        for f=1,8 do
            local cell = grid[r][f]
            local imgObj = getPieceImageInCell(cell)
            if imgObj then
                local imageId = imgObj.Image or ""
                local learned = learnedPieces[imageId]
                local kind, isWhite
                if learned then
                    kind = learned.kind
                    isWhite = learned.isWhite
                else
                    -- Phân loại tạm
                    local all = ((imgObj.Name or "") .. " " .. imageId):lower()
                    if all:find("pawn") then kind = "Pawn"
                    elseif all:find("knight") or all:find("horse") then kind = "Knight"
                    elseif all:find("bishop") then kind = "Bishop"
                    elseif all:find("rook") then kind = "Rook"
                    elseif all:find("queen") then kind = "Queen"
                    elseif all:find("king") then kind = "King" end
                    if all:find("white") or all:find("light") then isWhite = true
                    elseif all:find("black") or all:find("dark") then isWhite = false end
                    -- Suy theo hàng nếu chưa có
                    if kind == nil then
                        local rank = 9 - r
                        if rank == 2 or rank == 7 then kind = "Pawn"
                        elseif rank == 1 or rank == 8 then
                            if f == 1 or f == 8 then kind = "Rook"
                            elseif f == 2 or f == 7 then kind = "Knight"
                            elseif f == 3 or f == 6 then kind = "Bishop"
                            elseif f == 4 then kind = "Queen"
                            elseif f == 5 then kind = "King" end
                        end
                    end
                    if isWhite == nil then
                        if r >= 7 then isWhite = false else isWhite = true end
                    end
                end

                if kind and isWhite ~= nil then
                    local rank = 9 - r
                    board[f][rank] = {
                        kind = kind, isWhite = isWhite,
                        cx = cell.cx, cy = cell.cy,
                        imageId = imageId, obj = imgObj,
                    }
                    count = count + 1
                    if r == 8 then
                        if isWhite then bottomWhite = bottomWhite + 1
                        else bottomBlack = bottomBlack + 1 end
                    end
                    initialSetup[#initialSetup+1] = {f=f, r=rank, piece=board[f][rank]}
                end
            end
        end
    end

    local isFlipped = bottomBlack >= 4 and bottomBlack > bottomWhite

    -- Nếu đang ở thế cờ ban đầu 32 quân -> học bảng ánh xạ
    if count == 32 then
        learnFromInitialSetup(board)
    end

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
    local old=CoreGui:FindFirstChild("RoChessMenuV12")
    if old then old:Destroy() end
    local old2=PlayerGui:FindFirstChild("RoChessMenuV12")
    if old2 then old2:Destroy() end
end)

local MenuGui=Instance.new("ScreenGui")
MenuGui.Name="RoChessMenuV12"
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
Title.Text="ROCHESS SOLVER v12"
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
Status.Text="Chưa bắt đầu. Bấm ▶️ BẮT ĐẦU HINT."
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

-- State
local matchStartedManual = false
local hintMode = "white"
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
    Status.Text = "▶️ Trận đã bắt đầu! Đang quét bàn..."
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
    updateButtons(); clearArrows()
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
    local kws={"anticheat","anti-cheat","suspicious","violation","detect","flagged","cheat","moderator","quản trị"}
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
        clearArrows(); Status.Text="⚠️ Phát hiện từ khoá đáng ngờ"; return
    end
    if lastArrowTime>0 and now-lastArrowTime>Config.ArrowLifetime then
        clearArrows(); lastArrowTime=0
    end

    local vw,vh=getViewport()

    -- 1. Đọc đồng hồ để tự phát hiện trận bắt đầu
    local clocks = getClocks()
    if #clocks > 0 then
        local myClock = clocks[1]
        for _,c in ipairs(clocks) do
            if c.y > vh * 0.4 then myClock = c; break end
        end
        local sec = myClock.sec
        local display = string.format("%d:%02d", math.floor(sec/60), sec%60)
        if lastClockSec == nil then
            lastClockSec = sec
        else
            if sec < lastClockSec then clockRunning = true
            elseif sec > lastClockSec then clockRunning = false; lastBoardHash="" end
            lastClockSec = sec
        end
    else
        clockRunning = false
    end

    local started = clockRunning or matchStartedManual
    if not started then
        clearArrows()
        local disp = lastClockSec and string.format("%d:%02d", math.floor(lastClockSec/60), lastClockSec%60) or "--:--"
        Status.Text = string.format("⏸️ Chưa bắt đầu (%s).\nBấm ▶️ hoặc chờ đồng hồ giảm.", disp)
        return
    end

    if not hintEnabled or hintMode == "off" then
        clearArrows(); Status.Text="⏹ Hint đang tắt"; return
    end

    -- 2. Quét bàn cờ
    local board,count,isFlipped = scanBoard()
    if not board or count < 4 then
        clearArrows()
        Status.Text = string.format("⚠️ Quét bàn: %d quân\n(Nếu =0: sai đường dẫn Board)", count or 0)
        return
    end

    -- 3. Bàn cờ đổi -> tới lượt
    local curHash = boardHash(board)
    if curHash == lastBoardHash then
        Status.Text = string.format("⏳ Chờ tới lượt... (%d quân)", count)
        return
    end
    lastBoardHash = curHash

    -- 4. Engine tính nước cho màu đang chọn
    local move, score = bestMove(cloneBoard(board), hintMode, Config.EngineDepth)
    if not move then
        clearArrows(); Status.Text="⚠️ Không có nước đi"; return
    end

    -- 5. Tọa độ mũi tên
    local fromCell = board[move.f1][move.r1]
    local toCell   = board[move.f2][move.r2]
    local fromX,fromY,toX,toY
    if fromCell then fromX,fromY = fromCell.cx, fromCell.cy end
    if toCell   then toX,toY     = toCell.cx, toCell.cy end

    if not fromX or not toX then
        -- Fallback: dùng grid
        local grid = findSquareCells()
        if grid then
            local fcell = grid[9-move.r1] and grid[9-move.r1][move.f1]
            local tcell = grid[9-move.r2] and grid[9-move.r2][move.f2]
            if fcell then fromX,fromY = fcell.cx, fcell.cy end
            if tcell then toX,toY     = tcell.cx, tcell.cy end
        end
    end

    if not fromX or not toX then
        clearArrows(); Status.Text="⚠️ Không tính được tọa độ ô"; return
    end

    local key = string.format("%d%d-%d%d", move.f1, move.r1, move.f2, move.r2)
    Status.Text = string.format("✅ %s %s%d → %s%d (%.2f)\n(%d quân)",
        hintMode=="white" and "⚪" or "⚫",
        string.char(64+move.f1), move.r1,
        string.char(64+move.f2), move.r2,
        score or 0, count)

    if key == lastMoveKey and lastArrowTime > 0 then return end
    lastMoveKey = key
    lastArrowTime = now

    clearArrows()
    if not Config.ShowHint then return end
    local arrowColor = (hintMode == "white") and Config.WhiteArrowColor or Config.BlackArrowColor
    createArrow(Vector2.new(fromX,fromY), Vector2.new(toX,toY), arrowColor)
end

RunService.RenderStepped:Connect(function()
    pcall(update)
end)

updateButtons()
print("✅ RoChess Solver v12 đã load! Quét đúng Board.Squares + Dynamic Learning.")
