--[[
    ========================================================
    ⚔️ PROJETO REMASTERIZADO - FULL SCRIPT (Aimbot + ESP + Teleport)
    ========================================================
    - Aimbot 360° (FOV toàn màn hình, tự động ngắm mục tiêu gần nhất)
    - ESP Player (vẽ khung, tên, máu, khoảng cách)
    - Teleport All Đảo (dùng CommF_ cho các đảo chính, tọa độ CFrame cho đảo nhỏ)
    ========================================================
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- ========================================================
-- ⚙️ CẤU HÌNH CHUNG
-- ========================================================
local Config = {
    -- Aimbot
    AimbotEnabled = false,
    AimbotKey = Enum.KeyCode.Q,
    AimbotFOV = 360,             -- 360 độ = toàn màn hình
    AimbotRange = 5000,          -- tầm xa tối đa
    AimbotPart = "Head",         -- bộ phận ngắm (Head / HumanoidRootPart)
    TeamCheck = false,           -- bỏ qua đồng đội

    -- ESP
    ESPEnabled = true,
    ESPColor = Color3.fromRGB(0, 255, 127),
    ESPTextColor = Color3.fromRGB(255, 255, 255),

    -- Teleport
    TPList = {
        ["Sea 1 (Main)"] = {type = "remote", remote = "TravelMain"},
        ["Sea 2 (Dressrosa)"] = {type = "remote", remote = "TravelDressrosa"},
        ["Sea 3 (Zou)"] = {type = "remote", remote = "TravelZou"},

        -- Các đảo (tọa độ CFrame từ script cộng đồng)
        ["WindMill"] = {type = "cframe", cf = CFrame.new(979.8, 16.5, 1429.0)},
        ["Marine"] = {type = "cframe", cf = CFrame.new(-2566.4, 6.9, 2045.3)},
        ["Middle Town"] = {type = "cframe", cf = CFrame.new(-690.3, 15.1, 1582.2)},
        ["Jungle"] = {type = "cframe", cf = CFrame.new(-1612.8, 36.9, 149.1)},
        ["Pirate Village"] = {type = "cframe", cf = CFrame.new(-1181.3, 4.8, 3803.5)},
        ["Desert"] = {type = "cframe", cf = CFrame.new(-1181.3, 4.8, 3803.5)}, -- ví dụ
        ["Snow Island"] = {type = "cframe", cf = CFrame.new(753.1, 408.2, -5274.6)},
        ["Shank Room"] = {type = "cframe", cf = CFrame.new(-3032.8, 317.9, -10075.4)},
        -- Bạn có thể thêm các đảo khác từ danh sách trong script gốc
    },
}

-- ========================================================
-- 🛠️ HÀM TIỆN ÍCH
-- ========================================================
local function getCharacter(player)
    return player.Character
end

local function getRoot(player)
    local char = getCharacter(player)
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function isAlive(player)
    local char = getCharacter(player)
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0
end

-- ========================================================
-- 🎯 AIMBOT 360°
-- ========================================================
local function getBestTarget()
    if not Config.AimbotEnabled then return nil end
    local localRoot = getRoot(LocalPlayer)
    if not localRoot then return nil end

    local bestTarget = nil
    local bestScore = math.huge
    local screenCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and isAlive(player) then
            local root = getRoot(player)
            if root then
                local dist = (root.Position - localRoot.Position).Magnitude
                if dist <= Config.AimbotRange then
                    -- Kiểm tra FOV: 360 độ = luôn hợp lệ
                    local screenPos, onScreen = Camera:WorldToViewportPoint(root.Position)
                    if Config.AimbotFOV >= 360 or onScreen then
                        local score = dist
                        -- Ưu tiên mục tiêu gần tâm màn hình nếu FOV < 360
                        if Config.AimbotFOV < 360 and onScreen then
                            score = (screenPos - screenCenter).Magnitude
                        end
                        if score < bestScore then
                            bestScore = score
                            bestTarget = player
                        end
                    end
                end
            end
        end
    end
    return bestTarget
end

local function aimAt(target)
    if not target then return end
    local aimPart = target.Character and target.Character:FindFirstChild(Config.AimbotPart)
    if not aimPart then return end
    local targetPos = aimPart.Position
    Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, targetPos)
end

-- Vòng lặp aimbot (chỉ hoạt động khi bật)
RunService.RenderStepped:Connect(function()
    if Config.AimbotEnabled then
        local target = getBestTarget()
        if target then
            aimAt(target)
        end
    end
end)

-- Bật/tắt aimbot bằng phím Q
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Config.AimbotKey then
        Config.AimbotEnabled = not Config.AimbotEnabled
        print("[Projeto] Aimbot:", Config.AimbotEnabled and "ON" or "OFF")
    end
end)

-- ========================================================
-- 👁️ ESP PLAYER (vẽ khung + tên + máu)
-- ========================================================
local ESPGui = Instance.new("ScreenGui")
ESPGui.Name = "ProjetoESP"
ESPGui.ResetOnSpawn = false
ESPGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function() ESPGui.Parent = CoreGui end)
if not ESPGui.Parent then pcall(function() ESPGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end) end

local ESPObjects = {}

local function createESP(player)
    local box = Instance.new("Frame")
    box.Name = "ESP_" .. player.Name
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Visible = false
    box.Parent = ESPGui

    local outline = Instance.new("UIStroke", box)
    outline.Color = Config.ESPColor
    outline.Thickness = 1.5
    outline.Transparency = 0.2

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "Name"
    nameLabel.BackgroundTransparency = 1
    nameLabel.TextColor3 = Config.ESPTextColor
    nameLabel.TextSize = 13
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.Text = player.Name
    nameLabel.Parent = box

    local healthBar = Instance.new("Frame")
    healthBar.Name = "HealthBar"
    healthBar.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
    healthBar.BorderSizePixel = 0
    healthBar.Parent = box

    local healthBg = Instance.new("Frame")
    healthBg.Name = "HealthBg"
    healthBg.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
    healthBg.BorderSizePixel = 0
    healthBg.Parent = box

    local distLabel = Instance.new("TextLabel")
    distLabel.Name = "Distance"
    distLabel.BackgroundTransparency = 1
    distLabel.TextColor3 = Config.ESPTextColor
    distLabel.TextSize = 11
    distLabel.Font = Enum.Font.Gotham
    distLabel.Parent = box

    ESPObjects[player] = {
        box = box,
        nameLabel = nameLabel,
        healthBar = healthBar,
        healthBg = healthBg,
        distLabel = distLabel,
        outline = outline,
    }
end

local function removeESP(player)
    local obj = ESPObjects[player]
    if obj and obj.box then
        obj.box:Destroy()
    end
    ESPObjects[player] = nil
end

-- Cập nhật ESP mỗi frame
RunService.RenderStepped:Connect(function()
    if not Config.ESPEnabled then
        for _, obj in pairs(ESPObjects) do
            if obj.box then obj.box.Visible = false end
        end
        return
    end

    local localRoot = getRoot(LocalPlayer)
    if not localRoot then return end
    local localPos = localRoot.Position

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and isAlive(player) then
            local obj = ESPObjects[player]
            if not obj then
                createESP(player)
                obj = ESPObjects[player]
            end
            local root = getRoot(player)
            if root then
                local screenPos, onScreen = Camera:WorldToViewportPoint(root.Position)
                if onScreen then
                    local dist = (root.Position - localPos).Magnitude
                    local height = 80 -- chiều cao khung ước lượng
                    local width = height * 0.5

                    obj.box.Visible = true
                    obj.box.Size = UDim2.new(0, width, 0, height)
                    obj.box.Position = UDim2.new(0, screenPos.X - width / 2, 0, screenPos.Y - height / 2)

                    obj.nameLabel.Size = UDim2.new(1, 0, 0, 16)
                    obj.nameLabel.Position = UDim2.new(0, 0, 0, -18)
                    obj.nameLabel.Text = player.Name

                    obj.healthBg.Size = UDim2.new(1, 0, 0, 4)
                    obj.healthBg.Position = UDim2.new(0, 0, 0, height + 2)
                    obj.healthBg.Visible = true

                    local hum = player.Character:FindFirstChildOfClass("Humanoid")
                    local hpRatio = hum and (hum.Health / hum.MaxHealth) or 0
                    obj.healthBar.Size = UDim2.new(hpRatio, 0, 0, 4)
                    obj.healthBar.Position = UDim2.new(0, 0, 0, height + 2)
                    obj.healthBar.Visible = true

                    obj.distLabel.Size = UDim2.new(1, 0, 0, 14)
                    obj.distLabel.Position = UDim2.new(0, 0, 0, height + 8)
                    obj.distLabel.Text = string.format("%.0fm", dist)
                else
                    obj.box.Visible = false
                end
            end
        else
            if ESPObjects[player] then
                ESPObjects[player].box.Visible = false
            end
        end
    end
end)

Players.PlayerRemoving:Connect(function(player)
    removeESP(player)
end)

-- ========================================================
-- 🚀 TELEPORT ALL ĐẢO
-- ========================================================
local function teleportTo(cf)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if root then
        root.CFrame = cf
    end
end

local function travelToIsland(name)
    local data = Config.TPList[name]
    if not data then return end

    if data.type == "remote" then
        game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer(data.remote)
    elseif data.type == "cframe" then
        teleportTo(data.cf)
    end
end

-- Tạo GUI Teleport nhanh (tùy chọn)
local TPButton = Instance.new("TextButton")
TPButton.Size = UDim2.new(0, 140, 0, 34)
TPButton.Position = UDim2.new(0, 16, 0, 100)
TPButton.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
TPButton.TextColor3 = Color3.fromRGB(0, 255, 127)
TPButton.Text = "📍 TELEPORT ĐẢO"
TPButton.TextSize = 14
TPButton.Font = Enum.Font.GothamBold
TPButton.Parent = ESPGui
Instance.new("UICorner", TPButton).CornerRadius = UDim.new(0, 8)

local TPFrame = Instance.new("Frame")
TPFrame.Size = UDim2.new(0, 260, 0, 300)
TPFrame.Position = UDim2.new(0, 16, 0, 140)
TPFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
TPFrame.Visible = false
TPFrame.Parent = ESPGui
Instance.new("UICorner", TPFrame).CornerRadius = UDim.new(0, 12)

local UIList = Instance.new("UIListLayout", TPFrame)
UIList.Padding = UDim.new(0, 4)
UIList.SortOrder = Enum.SortOrder.LayoutOrder

TPButton.MouseButton1Click:Connect(function()
    TPFrame.Visible = not TPFrame.Visible
end)

-- Tạo nút cho từng đảo
for name, _ in pairs(Config.TPList) do
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -16, 0, 26)
    btn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Text = name
    btn.TextSize = 12
    btn.Font = Enum.Font.Gotham
    btn.Parent = TPFrame
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

    btn.MouseButton1Click:Connect(function()
        travelToIsland(name)
        TPFrame.Visible = false
    end)
end

-- ========================================================
-- 🚀 KHỞI CHẠY
-- ========================================================
print("✅ Projeto Remasterizado Full Script đã load!")
print("🎯 Aimbot: Nhấn Q để bật/tắt (FOV 360°)")
print("👁️ ESP: Đang bật cho tất cả người chơi")
print("📍 Teleport: Bấm nút 'TELEPORT ĐẢO' để chọn đảo")
