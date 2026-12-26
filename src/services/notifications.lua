--!nocheck
-- RepV4 services/notifications.lua
-- StarterGui:SetCore("SendNotification") 우선, 없으면 Notify() ->
-- 자체 스택 GUI 순으로 fallback.
-- repvape의 GuiLibrary["Notifications"] / ToggleNotifications 토글 패턴,
-- aerov4의 pcall(sendNotification) 래퍼 패턴을 따른다.

local Notify = {}

local StarterGui = game:GetService("StarterGui")
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")

local localPlayer = Players.LocalPlayer

-- 알림 표시 토글. repvape ToggleNotifications 대응.
local enabled = true

-- SetCore이 CoreScript 로드 전에는 실패할 수 있다.
-- 0.1초 간격 3회 재시도.
local MAX_RETRIES = 3
local RETRY_DELAY = 0.1

local function sleep(seconds)
    if task and task.wait then
        task.wait(seconds)
    elseif wait then
        wait(seconds)
    end
end

-- ── SetCore 경로 ────────────────────────────────────────────────
local function trySetCore(payload)
    local lastErr = nil
    for attempt = 1, MAX_RETRIES do
        local ok, err = pcall(function()
            StarterGui:SetCore("SendNotification", payload)
        end)
        if ok then
            return true
        end
        lastErr = err
        if attempt < MAX_RETRIES then
            sleep(RETRY_DELAY)
        end
    end
    return false, lastErr
end

-- ── Notify() 경로 (executor 고유) ───────────────────────────────
local function tryNotify(title, text, duration)
    local fn = type(Notify) == "function" and Notify
        or (type(getgenv) == "function" and type(getgenv().Notify) == "function"
            and getgenv().Notify)
    if not fn then
        return false
    end
    local ok = pcall(fn, title, text, duration)
    return ok
end

-- ── 자체 스택 GUI fallback ──────────────────────────────────────
-- SetCore도 Notify도 없을 때만 쓴다. repvape의 GuiLibrary 알림 스택과
-- 같은 역할이지만 최소 형태.

local stackGui = nil
local stackContainer = nil
local activeToasts = {}
local MAX_TOASTS = 4

local function getGuiParent()
    if CoreGui then
        local ok = pcall(function() return CoreGui:GetChildren() end)
        if ok then
            return CoreGui
        end
    end
    if localPlayer then
        return localPlayer:FindFirstChildOfClass("PlayerGui")
    end
    return nil
end

local function ensureStackGui()
    if stackGui and stackGui.Parent then
        return true
    end
    local parent = getGuiParent()
    if not parent then
        return false
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "RepV4Toasts"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 999999
    gui.Parent = parent

    local container = Instance.new("Frame")
    container.BackgroundTransparency = 1
    container.AnchorPoint = Vector2.new(1, 1)
    container.Position = UDim2.new(1, -16, 1, -16)
    container.Size = UDim2.fromOffset(320, 0)
    container.AutomaticSize = Enum.AutomaticSize.Y
    container.Parent = gui

    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
    layout.Padding = UDim.new(0, 6)
    layout.Parent = container

    stackGui = gui
    stackContainer = container
    return true
end

local function removeToast(frame)
    if not frame then
        return
    end
    for i, f in ipairs(activeToasts) do
        if f == frame then
            table.remove(activeToasts, i)
            break
        end
    end
    pcall(function() frame:Destroy() end)
end

local function pushToast(title, text, duration)
    if not ensureStackGui() then
        return false
    end
    -- 최대 개수 초과 시 가장 오래된 것 제거.
    while #activeToasts >= MAX_TOASTS do
        local oldest = table.remove(activeToasts, 1)
        pcall(function() oldest:Destroy() end)
    end

    local frame = Instance.new("Frame")
    frame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
    frame.BackgroundTransparency = 0.1
    frame.BorderSizePixel = 0
    frame.Size = UDim2.fromOffset(320, 60)
    frame.LayoutOrder = os.clock()
    frame.Parent = stackContainer

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = frame

    local titleLabel = Instance.new("TextLabel")
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = title
    titleLabel.TextColor3 = Color3.new(1, 1, 1)
    titleLabel.TextSize = 14
    titleLabel.Font = Enum.Font.GothamBold
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.Position = UDim2.fromOffset(12, 8)
    titleLabel.Size = UDim2.new(1, -24, 0, 18)
    titleLabel.Parent = frame

    local textLabel = Instance.new("TextLabel")
    textLabel.BackgroundTransparency = 1
    textLabel.Text = text
    textLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
    textLabel.TextSize = 13
    textLabel.Font = Enum.Font.Gotham
    textLabel.TextXAlignment = Enum.TextXAlignment.Left
    textLabel.TextWrapped = true
    textLabel.Position = UDim2.fromOffset(12, 28)
    textLabel.Size = UDim2.new(1, -24, 0, 26)
    textLabel.Parent = frame

    activeToasts[#activeToasts + 1] = frame

    local ttl = type(duration) == "number" and duration or 5
    if task and task.delay then
        task.delay(ttl, function() removeToast(frame) end)
    elseif delay then
        delay(ttl, function() removeToast(frame) end)
    end
    return true
end

-- ── 공개 API ────────────────────────────────────────────────────

-- 알림 표시 토글. repvape ToggleNotifications 대응.
function Notify.setEnabled(value)
    enabled = value and true or false
end

function Notify.isEnabled()
    return enabled
end

-- title, text: string. duration: number(초, 기본 5). icon: string(rbxassetid).
-- options: { callback = function(buttonText) end }
function Notify.send(title, text, duration, icon, options)
    if not enabled then
        return false
    end

    title = tostring(title or "RepV4")
    text = tostring(text or "")
    duration = type(duration) == "number" and duration or 5
    options = type(options) == "table" and options or {}

    local payload = {
        Title = title,
        Text = text,
        Duration = duration,
    }
    if type(icon) == "string" and icon ~= "" then
        payload.Icon = icon
    end
    if type(options.callback) == "function" then
        local bindable = Instance.new("BindableFunction")
        bindable.OnInvoke = function(buttonText)
            pcall(options.callback, buttonText)
        end
        payload.Callback = bindable
    end

    -- 1순위: SetCore
    local ok = trySetCore(payload)
    if ok then
        return true
    end

    -- 2순위: executor Notify()
    if tryNotify(title, text, duration) then
        return true
    end

    -- 3순위: 자체 스택 GUI
    return pushToast(title, text, duration)
end

-- 경고/오류 스타일 알림 편의 함수.
function Notify.warn(title, text, duration)
    return Notify.send(title or "Warning", text, duration or 5)
end

function Notify.error(title, text, duration)
    return Notify.send(title or "Error", text, duration or 8)
end

-- 현재 백엔드: "setcore" / "notify" / "gui" / "none".
function Notify.backend()
    -- SetCore는 존재하지만 CoreScript 로드 전일 수 있으므로
    -- 실제 호출 없이 판단하지 않는다. 여기서는 대략적 표시만.
    if type(StarterGui) == "table"
        and type(StarterGui.SetCore) == "function" then
        return "setcore"
    end
    if type(Notify) == "function"
        or (type(getgenv) == "function"
            and type(getgenv().Notify) == "function") then
        return "notify"
    end
    if stackGui then
        return "gui"
    end
    return "none"
end

-- 스택 GUI 정리. 언인젝트/리로드 시 호출.
function Notify.clear()
    for _, frame in ipairs(activeToasts) do
        pcall(function() frame:Destroy() end)
    end
    activeToasts = {}
    if stackGui then
        pcall(function() stackGui:Destroy() end)
        stackGui = nil
        stackContainer = nil
    end
end

return Notify