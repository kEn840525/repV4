--!nocheck
-- RepV4 services/rendering.lua
-- Drawing 라이브러리 우선, 없으면 Instance fallback.
-- aerov4 universal.lua의 Drawing.new('Circle') 패턴,
-- repvape bedwars.luau의 Instance 기반 ESP(BillboardGui/Frame) 패턴을 참고.

local Rendering = {}

local hasDrawing = type(Drawing) == "table"
    and type(Drawing.new) == "function"

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")

local localPlayer = Players.LocalPlayer

-- fallback용 GUI 컨테이너. CoreGui 우선, 실패하면 PlayerGui.
local function getGuiParent()
    if CoreGui then
        local ok, children = pcall(function()
            return CoreGui:GetChildren()
        end)
        if ok then
            return CoreGui
        end
    end
    return localPlayer and localPlayer:FindFirstChildOfClass("PlayerGui")
end

-- ── Drawing 오브젝트 ────────────────────────────────────────────
local drawingObjects = {} -- id -> Drawing object

local function createDrawing(kind, props)
    if not hasDrawing then
        return nil
    end
    local ok, obj = pcall(Drawing.new, kind)
    if not ok or not obj then
        return nil
    end
    for k, v in pairs(props or {}) do
        pcall(function() obj[k] = v end)
    end
    return obj
end

local function destroyDrawing(obj)
    if not obj then
        return
    end
    pcall(function()
        obj.Visible = false
        obj:Remove()
    end)
end

-- ── Instance fallback ───────────────────────────────────────────
-- Drawing이 없을 때 CoreGui/PlayerGui에 Frame을 붙여 선/박스를 그린다.

local fallbackObjects = {} -- id -> { instances = { ... } }

local function makeFrame(parent, props)
    local frame = Instance.new("Frame")
    frame.BackgroundTransparency = 1
    frame.BorderSizePixel = 0
    for k, v in pairs(props or {}) do
        pcall(function() frame[k] = v end)
    end
    frame.Parent = parent
    return frame
end

local function destroyFallback(entry)
    if not entry or type(entry.instances) ~= "table" then
        return
    end
    for _, inst in ipairs(entry.instances) do
        pcall(function() inst:Destroy() end)
    end
    entry.instances = {}
end

-- ── 공개 API ────────────────────────────────────────────────────

-- 선. from/to: Vector2. color: Color3. thickness: number.
-- 반환: id (number) 또는 nil.
function Rendering.line(from, to, color, thickness)
    from = from or Vector2.new(0, 0)
    to = to or Vector2.new(0, 0)
    color = color or Color3.new(1, 1, 1)
    thickness = thickness or 1

    local id = Rendering._nextId()
    if hasDrawing then
        local obj = createDrawing("Line", {
            From = from,
            To = to,
            Color = color,
            Thickness = thickness,
            Visible = true,
        })
        if obj then
            drawingObjects[id] = obj
            return id
        end
    end

    -- fallback: Frame의 회전으로 선을 근사.
    local parent = getGuiParent()
    if not parent then
        return nil
    end
    local dx = to.X - from.X
    local dy = to.Y - from.Y
    local length = math.sqrt(dx * dx + dy * dy)
    local angle = math.deg(math.atan2(dy, dx))
    local frame = makeFrame(parent, {
        Position = UDim2.fromOffset(from.X, from.Y),
        Size = UDim2.fromOffset(length, thickness),
        BackgroundColor3 = color,
        BackgroundTransparency = 0,
        Rotation = angle,
        AnchorPoint = Vector2.new(0, 0.5),
    })
    fallbackObjects[id] = { instances = { frame }, kind = "line" }
    return id
end

-- 원. center: Vector2. radius: number. color: Color3.
function Rendering.circle(center, radius, color, filled, transparency, thickness)
    center = center or Vector2.new(0, 0)
    radius = radius or 0
    color = color or Color3.new(1, 1, 1)
    filled = filled == true
    transparency = transparency or 0
    thickness = thickness or 1

    local id = Rendering._nextId()
    if hasDrawing then
        local obj = createDrawing("Circle", {
            Position = center,
            Radius = radius,
            Color = color,
            Filled = filled,
            Transparency = transparency,
            Thickness = thickness,
            NumSides = 100,
            Visible = true,
        })
        if obj then
            drawingObjects[id] = obj
            return id
        end
    end

    -- fallback: Frame을 원처럼 보이게 (정사각형 + 둥근 모서리).
    local parent = getGuiParent()
    if not parent then
        return nil
    end
    local size = radius * 2
    local frame = makeFrame(parent, {
        Position = UDim2.fromOffset(center.X - radius, center.Y - radius),
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = color,
        BackgroundTransparency = filled and transparency or 1,
        BorderSizePixel = 0,
    })
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = frame

    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Thickness = thickness
    stroke.Transparency = transparency
    stroke.Parent = frame

    fallbackObjects[id] = {
        instances = { frame, corner, stroke },
        kind = "circle",
    }
    return id
end

-- 사각형. position: Vector2(좌상단). size: Vector2.
function Rendering.box(position, size, color, filled, transparency, thickness)
    position = position or Vector2.new(0, 0)
    size = size or Vector2.new(0, 0)
    color = color or Color3.new(1, 1, 1)
    filled = filled == true
    transparency = transparency or 0
    thickness = thickness or 1

    local id = Rendering._nextId()
    if hasDrawing then
        local obj = createDrawing("Square", {
            Position = position,
            Size = size,
            Color = color,
            Filled = filled,
            Transparency = transparency,
            Thickness = thickness,
            Visible = true,
        })
        if obj then
            drawingObjects[id] = obj
            return id
        end
    end

    local parent = getGuiParent()
    if not parent then
        return nil
    end
    local frame = makeFrame(parent, {
        Position = UDim2.fromOffset(position.X, position.Y),
        Size = UDim2.fromOffset(size.X, size.Y),
        BackgroundColor3 = color,
        BackgroundTransparency = filled and transparency or 1,
        BorderSizePixel = 0,
    })
    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Thickness = thickness
    stroke.Transparency = transparency
    stroke.Parent = frame

    fallbackObjects[id] = { instances = { frame, stroke }, kind = "box" }
    return id
end

-- 텍스트. position: Vector2. text: string. color: Color3. size: number.
function Rendering.text(position, content, color, size, centered)
    position = position or Vector2.new(0, 0)
    content = tostring(content or "")
    color = color or Color3.new(1, 1, 1)
    size = size or 14
    centered = centered == true

    local id = Rendering._nextId()
    if hasDrawing then
        local obj = createDrawing("Text", {
            Position = position,
            Text = content,
            Color = color,
            Size = size,
            Center = centered,
            Outline = true,
            Visible = true,
        })
        if obj then
            drawingObjects[id] = obj
            return id
        end
    end

    local parent = getGuiParent()
    if not parent then
        return nil
    end
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Text = content
    label.TextColor3 = color
    label.TextSize = size
    label.Font = Enum.Font.SourceSans
    label.TextStrokeTransparency = 0.5
    label.Position = UDim2.fromOffset(position.X, position.Y)
    label.Size = UDim2.fromOffset(200, size + 4)
    label.TextXAlignment = centered
        and Enum.TextXAlignment.Center
        or Enum.TextXAlignment.Left
    label.Parent = parent

    fallbackObjects[id] = { instances = { label }, kind = "text" }
    return id
end

-- ── 오브젝트 제어 ───────────────────────────────────────────────

function Rendering.setVisible(id, visible)
    if id == nil then
        return
    end
    local obj = drawingObjects[id]
    if obj then
        pcall(function() obj.Visible = visible and true or false end)
        return
    end
    local entry = fallbackObjects[id]
    if entry then
        for _, inst in ipairs(entry.instances) do
            if inst:IsA("GuiObject") then
                pcall(function() inst.Visible = visible and true or false end)
            end
        end
    end
end

function Rendering.update(id, props)
    if id == nil or type(props) ~= "table" then
        return
    end
    local obj = drawingObjects[id]
    if obj then
        for k, v in pairs(props) do
            pcall(function() obj[k] = v end)
        end
        return
    end
    -- fallback은 위치/크기만 갱신 지원.
    local entry = fallbackObjects[id]
    if entry and entry.instances[1] then
        local frame = entry.instances[1]
        if props.Position then
            pcall(function()
                frame.Position = UDim2.fromOffset(
                    props.Position.X, props.Position.Y)
            end)
        end
        if props.Size then
            pcall(function()
                frame.Size = UDim2.fromOffset(
                    props.Size.X, props.Size.Y)
            end)
        end
        if props.Color then
            pcall(function()
                frame.BackgroundColor3 = props.Color
            end)
        end
    end
end

function Rendering.remove(id)
    if id == nil then
        return
    end
    local obj = drawingObjects[id]
    if obj then
        destroyDrawing(obj)
        drawingObjects[id] = nil
        return
    end
    local entry = fallbackObjects[id]
    if entry then
        destroyFallback(entry)
        fallbackObjects[id] = nil
    end
end

function Rendering.clear()
    for id, obj in pairs(drawingObjects) do
        destroyDrawing(obj)
        drawingObjects[id] = nil
    end
    for id, entry in pairs(fallbackObjects) do
        destroyFallback(entry)
        fallbackObjects[id] = nil
    end
end

-- ── 내부 ID 생성 ────────────────────────────────────────────────
local idCounter = 0
function Rendering._nextId()
    idCounter = idCounter + 1
    return idCounter
end

-- ── 월드 → 스크린 변환 ──────────────────────────────────────────
-- ESP가 자주 쓰는 헬퍼. WorldToScreenPoint가 없는 executor 대비.
function Rendering.worldToScreen(worldPos)
    local camera = workspace.CurrentCamera
    if not camera then
        return nil, false
    end
    local vector, onScreen = camera:WorldToViewportPoint(worldPos)
    if not onScreen then
        return nil, false
    end
    return Vector2.new(vector.X, vector.Y), true
end

-- 스크린 크기. Drawing 좌표계 기준.
function Rendering.screenSize()
    local camera = workspace.CurrentCamera
    if camera then
        return Vector2.new(
            camera.ViewportSize.X, camera.ViewportSize.Y)
    end
    return Vector2.new(1920, 1080)
end

-- 현재 rendering 백엔드 ("drawing" 또는 "instance").
function Rendering.backend()
    return hasDrawing and "drawing" or "instance"
end

return Rendering