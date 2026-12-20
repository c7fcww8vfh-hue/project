--[[
    ========================================================
    📋 DELTA EXECUTOR - GET ALL OUTPUT (Project Remastered)
    ========================================================
    - Bắt toàn bộ log cũ + log mới (LogService)
    - Dump UI (PlayerGui + CoreGui)
    - Dump Workspace (giới hạn độ sâu)
    - Dump ReplicatedStorage (Remotes, Folders)
    - Lưu ra file: project_remastered_output.txt
    - Tự copy vào clipboard (nếu Delta hỗ trợ)
    ========================================================
]]

local LogService         = game:GetService("LogService")
local Players            = game:GetService("Players")
local CoreGui            = game:GetService("CoreGui")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local Workspace          = game:GetService("Workspace")
local UserInputService   = game:GetService("UserInputService")
local HttpService        = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui   = LocalPlayer:WaitForChild("PlayerGui")

-- ========================================================
-- ⚙️ CONFIG
-- ========================================================
local Config = {
    FileName        = "project_remastered_output.txt",
    MaxLogs         = 3000,      -- giới hạn số dòng log
    MaxUIDepth      = 6,         -- độ sâu dump UI
    MaxWorkspace    = 400,       -- giới hạn số object Workspace
    MaxRSItems      = 300,       -- giới hạn ReplicatedStorage
    AutoSaveAfter   = 5,         -- tự lưu sau 5 giây (giây)
    ShowMenuButton  = true,      -- hiện nút nổi 📋
}

-- ========================================================
-- 💾 BUFFER
-- ========================================================
local logs = {}          -- { "[TAG] message", ... }
local capturing = true
local capturedAt = os.time()

-- ========================================================
-- 1. LOG SERVICE
-- ========================================================
pcall(function()
    local history = LogService:GetLogHistory()
    if history then
        for i = math.max(1, #history - Config.MaxLogs), #history do
            local entry = history[i]
            table.insert(logs, string.format("[%.3f] %s", entry.timestamp or 0, tostring(entry.message or "")))
        end
    end
end)

LogService.MessageOut:Connect(function(message, messageType)
    if not capturing then return end
    local tag = "LOG"
    if messageType == Enum.MessageType.MessageWarning then tag = "WARN"
    elseif messageType == Enum.MessageType.MessageError then tag = "ERROR"
    elseif messageType == Enum.MessageType.MessageInfo then tag = "INFO" end
    table.insert(logs, string.format("[%s] %s", tag, tostring(message)))
    if #logs > Config.MaxLogs then table.remove(logs, 1) end
end)

-- ========================================================
-- 2. DUMP UI (PlayerGui + CoreGui)
-- ========================================================
local function dumpUI()
    local lines = {}
    table.insert(lines, "===== UI DUMP (PlayerGui + CoreGui) =====")
    table.insert(lines, string.format("Time: %s", os.date("%Y-%m-%d %H:%M:%S")))

    local count = 0
    local function scan(parent, depth)
        if not parent or depth > Config.MaxUIDepth then return end
        for _, obj in ipairs(parent:GetChildren()) do
            if obj:IsA("GuiObject") then
                count = count + 1
                if count > 2500 then return end
                local info = {}
                table.insert(info, string.rep("  ", depth) .. obj:GetFullName())
                table.insert(info, "Class=" .. obj.ClassName)
                table.insert(info, "Visible=" .. tostring(obj.Visible))

                pcall(function()
                    if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                        if obj.Text and obj.Text ~= "" then
                            table.insert(info, "Text=" .. tostring(obj.Text):gsub("\n", " "))
                        end
                    end
                end)
                pcall(function()
                    if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
                        if obj.Image and obj.Image ~= "" then
                            table.insert(info, "Image=" .. tostring(obj.Image))
                        end
                    end
                end)
                pcall(function()
                    local p = obj.AbsolutePosition
                    local s = obj.AbsoluteSize
                    table.insert(info, string.format("Pos=%.0f,%.0f Size=%.0fx%.0f", p.X, p.Y, s.X, s.Y))
                end)
                pcall(function()
                    if obj:IsA("TextLabel") or obj:IsA("TextButton") then
                        local c = obj.BackgroundColor3
                        table.insert(info, string.format("Bg=(%d,%d,%d) BgTrans=%.2f TextColor=(%d,%d,%d)",
                            c.R*255, c.G*255, c.B*255, obj.BackgroundTransparency,
                            obj.TextColor3.R*255, obj.TextColor3.G*255, obj.TextColor3.B*255))
                    end
                end)
                table.insert(lines, table.concat(info, " | "))
            end
            -- Đệ quy (kể cả Folder chứa GUI)
            if #obj:GetChildren() > 0 then
                scan(obj, depth + 1)
            end
        end
    end

    pcall(function() scan(PlayerGui, 0) end)
    pcall(function() scan(CoreGui, 0) end)
    table.insert(lines, string.format("TOTAL UI OBJECTS: %d", count))
    return table.concat(lines, "\n")
end

-- ========================================================
-- 3. DUMP WORKSPACE (giới hạn)
-- ========================================================
local function dumpWorkspace()
    local lines = {}
    table.insert(lines, "===== WORKSPACE DUMP =====")

    local count = 0
    local function scan(parent, depth)
        if not parent or depth > 3 then return end
        for _, obj in ipairs(parent:GetChildren()) do
            count = count + 1
            if count > Config.MaxWorkspace then return end
            local info = {}
            table.insert(info, string.rep("  ", depth) .. obj.Name)
            table.insert(info, "Class=" .. obj.ClassName)
            pcall(function()
                if obj:IsA("BasePart") then
                    local p = obj.Position
                    table.insert(info, string.format("Pos=%.1f,%.1f,%.1f", p.X, p.Y, p.Z))
                    if obj:IsA("Part") and obj.Color then
                        local c = obj.Color
                        table.insert(info, string.format("Color=(%d,%d,%d)", c.R*255, c.G*255, c.B*255))
                    end
                end
            end)
            pcall(function()
                if obj:IsA("Model") then
                    local p = obj:GetPivot().Position
                    table.insert(info, string.format("Pivot=%.1f,%.1f,%.1f", p.X, p.Y, p.Z))
                end
            end)
            table.insert(lines, table.concat(info, " | "))
            if #obj:GetChildren() > 0 then
                scan(obj, depth + 1)
            end
        end
    end

    pcall(function() scan(Workspace, 0) end)
    table.insert(lines, string.format("TOTAL WORKSPACE OBJECTS: %d", count))
    return table.concat(lines, "\n")
end

-- ========================================================
-- 4. DUMP REPLICATED STORAGE (Remotes / Folders)
-- ========================================================
local function dumpRS()
    local lines = {}
    table.insert(lines, "===== REPLICATED STORAGE DUMP =====")

    local count = 0
    local function scan(parent, depth)
        if not parent or depth > 4 then return end
        for _, obj in ipairs(parent:GetChildren()) do
            count = count + 1
            if count > Config.MaxRSItems then return end
            local info = {}
            table.insert(info, string.rep("  ", depth) .. obj.Name)
            table.insert(info, "Class=" .. obj.ClassName)
            table.insert(lines, table.concat(info, " | "))
            if #obj:GetChildren() > 0 then
                scan(obj, depth + 1)
            end
        end
    end

    pcall(function() scan(ReplicatedStorage, 0) end)
    table.insert(lines, string.format("TOTAL RS OBJECTS: %d", count))
    return table.concat(lines, "\n")
end

-- ========================================================
-- 5. TỔNG HỢP + LƯU
-- ========================================================
local function buildOutput(includeUI, includeWS, includeRS)
    local parts = {}

    table.insert(parts, "========================================")
    table.insert(parts, "PROJECT REMASTERED - ALL OUTPUT")
    table.insert(parts, "========================================")
    table.insert(parts, string.format("PlaceId: %s", tostring(game.PlaceId)))
    table.insert(parts, string.format("JobId:   %s", tostring(game.JobId)))
    table.insert(parts, string.format("Player:  %s", LocalPlayer.Name))
    table.insert(parts, string.format("Time:    %s", os.date("%Y-%m-%d %H:%M:%S")))
    table.insert(parts, string.format("Logs:    %d", #logs))
    table.insert(parts, "")

    table.insert(parts, "===== LOGS =====")
    table.insert(parts, table.concat(logs, "\n"))
    table.insert(parts, "")

    if includeUI then
        table.insert(parts, dumpUI())
        table.insert(parts, "")
    end
    if includeWS then
        table.insert(parts, dumpWorkspace())
        table.insert(parts, "")
    end
    if includeRS then
        table.insert(parts, dumpRS())
        table.insert(parts, "")
    end

    return table.concat(parts, "\n")
end

local function saveAll(includeUI, includeWS, includeRS)
    capturing = false
    local content = buildOutput(includeUI, includeWS, includeRS)
    local size = #content

    -- Ghi file
    local saved = false
    pcall(function()
        if writefile then
            writefile(Config.FileName, content)
            saved = true
        end
    end)

    -- Copy clipboard
    local copied = false
    pcall(function()
        if setclipboard then
            setclipboard(content)
            copied = true
        end
    end)

    print("========================================")
    print("📋 PROJECT REMASTERED OUTPUT")
    print("========================================")
    print(string.format("📦 Size: %d bytes", size))
    print(string.format("📁 File: %s (%s)", Config.FileName, saved and "OK" or "FAILED"))
    print(string.format("📋 Clipboard: %s", copied and "COPIED" or "FAILED"))
    print(string.format("📄 Logs: %d", #logs))

    if not saved and not copied then
        print("⚠️ Executor không hỗ trợ writefile/setclipboard")
        print("📤 In ra console (chia khúc 3000 ký tự):")
        for i = 1, #content, 3000 do
            print(content:sub(i, i + 2999))
            task.wait(0.2)
        end
    end

    return content
end

-- ========================================================
-- 6. MENU NỔI (nút 📋 + nút Save)
-- ========================================================
if Config.ShowMenuButton then
    pcall(function()
        local old = CoreGui:FindFirstChild("DeltaOutputUI")
        if old then old:Destroy() end
    end)

    local Gui = Instance.new("ScreenGui")
    Gui.Name = "DeltaOutputUI"
    Gui.ResetOnSpawn = false
    Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    pcall(function() Gui.Parent = CoreGui end)
    if not Gui.Parent then pcall(function() Gui.Parent = PlayerGui end) end

    local Btn = Instance.new("TextButton")
    Btn.Size = UDim2.new(0, 52, 0, 52)
    Btn.Position = UDim2.new(0, 16, 0, 100)
    Btn.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
    Btn.Text = "📋"
    Btn.TextColor3 = Color3.fromRGB(80, 255, 170)
    Btn.TextSize = 24
    Btn.Font = Enum.Font.GothamBold
    Btn.AutoButtonColor = false
    Btn.Parent = Gui
    Instance.new("UICorner", Btn).CornerRadius = UDim.new(1, 0)

    local Stroke = Instance.new("UIStroke", Btn)
    Stroke.Color = Color3.fromRGB(80, 255, 170)
    Stroke.Thickness = 2

    local SaveBtn = Instance.new("TextButton")
    SaveBtn.Size = UDim2.new(0, 52, 0, 52)
    SaveBtn.Position = UDim2.new(0, 16, 0, 160)
    SaveBtn.BackgroundColor3 = Color3.fromRGB(255, 140, 0)
    SaveBtn.Text = "💾"
    SaveBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    SaveBtn.TextSize = 22
    SaveBtn.Font = Enum.Font.GothamBold
    SaveBtn.AutoButtonColor = false
    SaveBtn.Visible = false
    SaveBtn.Parent = Gui
    Instance.new("UICorner", SaveBtn).CornerRadius = UDim.new(1, 0)

    local TotalBtn = Instance.new("TextButton")
    TotalBtn.Size = UDim2.new(0, 52, 0, 52)
    TotalBtn.Position = UDim2.new(0, 16, 0, 220)
    TotalBtn.BackgroundColor3 = Color3.fromRGB(70, 120, 200)
    TotalBtn.Text = "🌐"
    TotalBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    TotalBtn.TextSize = 22
    TotalBtn.Font = Enum.Font.GothamBold
    TotalBtn.AutoButtonColor = false
    TotalBtn.Visible = false
    TotalBtn.Parent = Gui
    Instance.new("UICorner", TotalBtn).CornerRadius = UDim.new(1, 0)

    -- Kéo thả nút
    local function makeDraggable(btn)
        local dragging, startPos, startAbs = false, nil, nil
        btn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                startPos = input.Position
                startAbs = btn.Position
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
                local d = input.Position - startPos
                btn.Position = UDim2.new(startAbs.X.Scale, startAbs.X.Offset + d.X,
                    startAbs.Y.Scale, startAbs.Y.Offset + d.Y)
            end
        end)
        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
    end

    makeDraggable(Btn)
    makeDraggable(SaveBtn)
    makeDraggable(TotalBtn)

    Btn.MouseButton1Click:Connect(function()
        SaveBtn.Visible = not SaveBtn.Visible
        TotalBtn.Visible = not TotalBtn.Visible
    end)

    -- Save: log + UI + Workspace + RS
    SaveBtn.MouseButton1Click:Connect(function()
        saveAll(true, true, true)
    end)

    -- Total: chuyển sang chế độ ghi log liên tục (dừng/tiếp tục)
    local capturingToggle = true
    TotalBtn.MouseButton1Click:Connect(function()
        capturingToggle = not capturingToggle
        capturing = capturingToggle
        if capturingToggle then
            TotalBtn.BackgroundColor3 = Color3.fromRGB(70, 120, 200)
            TotalBtn.Text = "🌐"
            print("▶️ Đã tiếp tục ghi log")
        else
            TotalBtn.BackgroundColor3 = Color3.fromRGB(120, 60, 60)
            TotalBtn.Text = "⏸"
            print("⏸ Đã tạm dừng ghi log")
        end
    end)
end

-- ========================================================
-- 7. TỰ ĐỘNG LƯU SAU X GIÂY
-- ========================================================
task.delay(Config.AutoSaveAfter, function()
    if #logs >= 5 then
        -- Có log rồi -> tự lưu bản có UI + Workspace
        saveAll(true, true, false)
    else
        print(string.format("⏳ Sau %ds chưa có log nào. Bấm nút 💾 để lưu thủ công.",
            Config.AutoSaveAfter))
    end
end)

print("✅ Delta Get-Output đã load!")
print("📋 Nút 📋 = hiện nút lưu (💾) và điều khiển ghi log (🌐/⏸)")
print(string.format("⏱️ Tự động lưu sau %d giây (%s)", Config.AutoSaveAfter, Config.FileName))
