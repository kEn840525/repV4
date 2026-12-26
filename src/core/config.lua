--!nocheck
-- RepV4 core/config.lua
-- 모듈 settings 스키마의 default + 활성 프로필 병합으로 캐시를 만들고
-- get/set/isEnabled/setEnabled/save를 제공한다.
-- set/setEnabled는 0.5초 debounce로 프로필에 저장한다.

local Config = {}

local ctx_ref = nil
local profile_data = nil
local cache = {}
local enabled_state = {}
local savePending = false
local SAVE_DELAY = 0.5

-- 배열/맵 둘 다에서 (id, mod) 쌍을 순회하는 이터레이터.
local function iterateModulePairs(modules)
    if type(modules) ~= "table" then
        return function() return nil end
    end
    -- 배열
    if modules[1] ~= nil then
        local i = 0
        return function()
            while true do
                i = i + 1
                local mod = modules[i]
                if mod == nil then
                    return nil
                end
                if type(mod) == "table" and type(mod.id) == "string" then
                    return mod.id, mod
                end
            end
        end
    end
    -- 맵 (registry.loadAll 반환: id -> module)
    local lastKey = nil
    return function()
        while true do
            local key, value = next(modules, lastKey)
            if key == nil then
                return nil
            end
            lastKey = key
            if type(value) == "table" and type(value.id) == "string" then
                return value.id, value
            end
        end
    end
end

local function clampNumber(val, schema)
    if type(val) ~= "number" then
        return schema.default
    end
    if type(schema.min) == "number" and val < schema.min then
        val = schema.min
    end
    if type(schema.max) == "number" and val > schema.max then
        val = schema.max
    end
    return val
end

local function validateEnum(val, schema)
    if type(schema.options) ~= "table" then
        return val
    end
    for _, opt in ipairs(schema.options) do
        if val == opt then
            return val
        end
    end
    return schema.default
end

local function coerceValue(val, schema)
    if val == nil then
        return schema.default
    end
    local t = schema.type
    if t == "number" then
        return clampNumber(val, schema)
    elseif t == "bool" then
        if type(val) ~= "boolean" then
            return schema.default
        end
        return val
    elseif t == "string" then
        if type(val) ~= "string" then
            return schema.default
        end
        if type(schema.maxLen) == "number" and #val > schema.maxLen then
            val = val:sub(1, schema.maxLen)
        end
        return val
    elseif t == "enum" then
        return validateEnum(val, schema)
    elseif t == "keybind" then
        return val
    end
    return val
end

local function buildModuleSettings(mod, saved)
    local settings = {}
    if type(mod.settings) ~= "table" then
        return settings
    end
    for key, schema in pairs(mod.settings) do
        if type(schema) == "table" then
            local val = saved and saved[key] or nil
            settings[key] = coerceValue(val, schema)
        end
    end
    return settings
end

-- 저장 예약. 0.5초 debounce. task.delay 없으면 즉시 저장.
local function scheduleSave()
    if savePending then
        return
    end
    savePending = true
    if task and task.delay then
        task.delay(SAVE_DELAY, function()
            savePending = false
            pcall(Config.save)
        end)
    else
        savePending = false
        pcall(Config.save)
    end
end

function Config.init(ctx)
    ctx_ref = ctx
    profile_data = nil
    if type(ctx) == "table" and type(ctx.profile) == "table"
        and type(ctx.profile.loadMerged) == "function" then
        local ok, data = pcall(ctx.profile.loadMerged)
        if ok and type(data) == "table" then
            profile_data = data
        end
    end
    Config.reload()
end

function Config.reload()
    cache = {}
    enabled_state = {}
    if type(ctx_ref) ~= "table" or type(ctx_ref.modules) ~= "table" then
        return
    end
    local saved_modules = profile_data and profile_data.modules or {}

    for id, mod in iterateModulePairs(ctx_ref.modules) do
        if type(mod) == "table" then
            local saved = saved_modules[id]
            if type(saved) ~= "table" then
                saved = {}
            end
            cache[id] = buildModuleSettings(mod, saved.settings)
            enabled_state[id] = (saved.enabled == true)
        end
    end
end

function Config.get(modId, key)
    if type(modId) ~= "string" then
        return nil
    end
    local settings = cache[modId]
    if not settings then
        return nil
    end
    return settings[key]
end

function Config.set(modId, key, value)
    if type(modId) ~= "string" or type(key) ~= "string" then
        return false
    end
    local settings = cache[modId]
    if not settings then
        return false
    end
    local mod = ctx_ref and ctx_ref.modules and ctx_ref.modules[modId]
    local schema = mod and type(mod) == "table"
        and type(mod.settings) == "table"
        and mod.settings[key] or nil
    if type(schema) == "table" then
        value = coerceValue(value, schema)
    end
    if settings[key] == value then
        return true
    end
    settings[key] = value
    scheduleSave()
    return true
end

function Config.isEnabled(modId)
    if type(modId) ~= "string" then
        return false
    end
    return enabled_state[modId] == true
end

function Config.setEnabled(modId, enabled)
    if type(modId) ~= "string" then
        return false
    end
    if cache[modId] == nil then
        return false
    end
    local newVal = enabled and true or false
    if enabled_state[modId] == newVal then
        return true
    end
    enabled_state[modId] = newVal
    scheduleSave()
    return true
end

function Config.serializeModules()
    local out = {}
    for id, settings in pairs(cache) do
        local copy = {}
        for k, v in pairs(settings) do
            copy[k] = v
        end
        out[id] = {
            enabled = enabled_state[id] == true,
            settings = copy,
        }
    end
    return out
end

function Config.save()
    if type(ctx_ref) ~= "table"
        or type(ctx_ref.profile) ~= "table"
        or type(ctx_ref.profile.saveActive) ~= "function" then
        return false
    end
    local current = {}
    if type(ctx_ref.profile.loadMerged) == "function" then
        local ok, data = pcall(ctx_ref.profile.loadMerged)
        if ok and type(data) == "table" then
            current = data
        end
    end
    current.modules = Config.serializeModules()
    local ok, res = pcall(ctx_ref.profile.saveActive, current)
    return ok and res == true
end

return Config