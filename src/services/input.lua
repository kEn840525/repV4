--!nocheck
-- RepV4 services/input.lua
-- 输入服务。keybind / isKeyDown / isMouseDown / getMouseLocation.
-- repvape/aerov4는 UserInputService를 직접 쓰지만, RepV4는 이 서비스로
-- 한 곳에 모으고 ContextActionService 대체와 gameProcessedEvent 필터를 넣는다.

local Input = {}

local UIS = game:GetService("UserInputService")
local CAS = game:GetService("ContextActionService")

-- bind: id -> { keyCode, callback, conn, actionName }
local binds = {}
local nextBindId = 0

-- ── 공개 API ────────────────────────────────────────────────────

-- keyCode: Enum.KeyCode (또는 문자열, 예: "E", "F")
-- callback(input, gameProcessedEvent) -> 반환
-- 옵션: { ignoreGameProcessed = true|false (기본 false) }
-- 반환: bind id (number)
function Input.bind(keyCode, callback, options)
    if keyCode == nil or type(callback) ~= "function" then
        return nil
    end
    if type(keyCode) == "string" then
        local ok, code = pcall(function()
            return Enum.KeyCode[keyCode]
        end)
        if not ok or not code then
            warn("[RepV4] input.bind: unknown keyCode " .. tostring(keyCode))
            return nil
        end
        keyCode = code
    end
    options = type(options) == "table" and options or {}
    local ignoreProcessed = options.ignoreGameProcessed == true

    nextBindId = nextBindId + 1
    local id = nextBindId

    local function handler(input, gameProcessed)
        if input.KeyCode ~= keyCode then
            return
        end
        if not ignoreProcessed and gameProcessed then
            return
        end
        local ok, err = pcall(callback, input, gameProcessed)
        if not ok then
            warn("[RepV4] input.bind callback: " .. tostring(err))
        end
    end

    local conn = UIS.InputBegan:Connect(handler)
    binds[id] = {
        keyCode = keyCode,
        callback = callback,
        conn = conn,
        options = options,
    }
    return id
end

-- bind 취소. id가 nil이면 아무것도 안 함.
function Input.unbind(id)
    if id == nil then
        return false
    end
    local entry = binds[id]
    if not entry then
        return false
    end
    if entry.conn then
        pcall(function() entry.conn:Disconnect() end)
    end
    binds[id] = nil
    return true
end

-- keyCode가 지금 눌려 있는지.
function Input.isKeyDown(keyCode)
    if keyCode == nil then
        return false
    end
    if type(keyCode) == "string" then
        local ok, code = pcall(function()
            return Enum.KeyCode[keyCode]
        end)
        if not ok or not code then
            return false
        end
        keyCode = code
    end
    local ok, down = pcall(function()
        return UIS:IsKeyDown(keyCode)
    end)
    return ok and down == true
end

-- 마우스 버튼이 눌려 있는지.
-- button: Enum.UserInputType (MouseButton1, MouseButton2, ...)
function Input.isMouseDown(button)
    if button == nil then
        button = Enum.UserInputType.MouseButton1
    end
    local ok, down = pcall(function()
        return UIS:IsMouseButtonPressed(button)
    end)
    return ok and down == true
end

-- 현재 마우스 화면 좌표. Vector2 반환.
-- GetMouseLocation은 top-bar inset을 포함하지 않으므로 GuiService inset을 더한다.
function Input.getMouseLocation()
    local ok, loc = pcall(function()
        return UIS:GetMouseLocation()
    end)
    if not ok or not loc then
        return Vector2.new(0, 0)
    end
    -- GuiService inset 보정. 없으면 그대로 반환.
    local okInset, inset = pcall(function()
        return game:GetService("GuiService"):GetGuiInset()
    end)
    if okInset and inset then
        return Vector2.new(loc.X + inset.X, loc.Y + inset.Y)
    end
    return loc
end

-- 현재 마우스 델타 (마지막 프레임 대비). Vector2.
function Input.getMouseDelta()
    local ok, delta = pcall(function()
        return UIS:GetMouseDelta()
    end)
    if ok and delta then
        return delta
    end
    return Vector2.new(0, 0)
end

-- 터치 디바이스 여부.
function Input.isTouch()
    local ok, enabled = pcall(function()
        return UIS.TouchEnabled
    end)
    return ok and enabled == true
end

-- 게임패드 연결 여부.
function Input.hasGamepad()
    local ok, pads = pcall(function()
        return UIS:GetConnectedGamepads()
    end)
    return ok and type(pads) == "table" and #pads > 0
end

-- 모든 bind 해제.
function Input.unbindAll()
    for id, entry in pairs(binds) do
        if entry.conn then
            pcall(function() entry.conn:Disconnect() end)
        end
        binds[id] = nil
    end
end

-- ── ContextActionService fallback ───────────────────────────────
-- UserInputService.InputBegan이 특정 executor에서 안 잡히는 경우를 위해
-- CAS.BindAction으로 우회 바인드. 일반적으로는 위의 bind를 쓴다.
function Input.bindAction(actionName, keyCode, callback)
    if type(actionName) ~= "string" or type(callback) ~= "function" then
        return false
    end
    local ok, result = pcall(function()
        CAS:BindAction(actionName, function(_, state, input)
            if state == Enum.UserInputState.Begin then
                local ok2, err = pcall(callback, input)
                if not ok2 then
                    warn("[RepV4] input.bindAction: " .. tostring(err))
                end
            end
            return Enum.ContextActionResult.Sink
        end, false, keyCode)
        return true
    end)
    return ok and result == true
end

function Input.unbindAction(actionName)
    if type(actionName) ~= "string" then
        return false
    end
    return pcall(function()
        CAS:UnbindAction(actionName)
    end)
end

return Input