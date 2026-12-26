--!nocheck
-- RepV4 core/lifecycle.lua
-- Lifecycle.start(ctx)가 모듈 생명주기를 시작한다.
-- ctx.config.isEnabled -> onEnable/onTick/onDisable.
-- repvape bedwars.luau의 Enabled 상태 저장, Vape v4의 onEnabled/onDisabled
-- 훅 패턴을 따른다. tick 루프는 ctx.scheduler.every로 구동한다.

local Lifecycle = {}

local ctx_ref = nil
local started = false
local tickJobs = {}     -- modId -> scheduler job id
local enabledCache = {} -- modId -> bool (현재 lifecycle이 파악한 상태)

local function warnf(fmt, ...)
    warn("[RepV4] lifecycle: " .. string.format(fmt, ...))
end

-- ctx.modules 순회. 배열/맵 둘 다.
local function iterateModules(ctx)
    local modules = ctx and ctx.modules
    if type(modules) ~= "table" then
        return function() return nil end
    end
    if modules[1] ~= nil then
        local i = 0
        return function()
            while true do
                i = i + 1
                local mod = modules[i]
                if mod == nil then return nil end
                if type(mod) == "table" and type(mod.id) == "string" then
                    return mod.id, mod
                end
            end
        end
    end
    local lastKey = nil
    return function()
        while true do
            local key, value = next(modules, lastKey)
            if key == nil then return nil end
            lastKey = key
            if type(value) == "table" and type(value.id) == "string" then
                return value.id, value
            end
        end
    end
end

-- config에서 enabled 상태 읽기. config가 없으면 false.
local function isEnabled(modId)
    local cfg = ctx_ref and ctx_ref.config
    if cfg and type(cfg.isEnabled) == "function" then
        local ok, result = pcall(cfg.isEnabled, modId)
        if ok then
            return result == true
        end
    end
    return enabledCache[modId] == true
end

-- config에 enabled 상태 쓰기. 실패해도 조용히.
local function setEnabled(modId, value)
    enabledCache[modId] = value and true or false
    local cfg = ctx_ref and ctx_ref.config
    if cfg and type(cfg.setEnabled) == "function" then
        pcall(cfg.setEnabled, modId, value)
    end
end

-- 모듈의 tick 루프를 시작한다. 이미 있으면 아무것도 안 함.
local function startTick(modId, mod)
    if tickJobs[modId] then
        return
    end
    if type(mod.onTick) ~= "function" then
        return
    end
    local scheduler = ctx_ref and ctx_ref.scheduler
    if not scheduler or type(scheduler.every) ~= "function" then
        return
    end

    local function tick()
        -- 루프 도중 비활성화되었으면 조용히 종료.
        -- enabledCache는 setEnabled가 갱신하므로 여기서 확인 가능.
        if not isEnabled(modId) then
            local jobId = tickJobs[modId]
            tickJobs[modId] = nil
            if jobId and type(scheduler.cancel) == "function" then
                pcall(scheduler.cancel, jobId)
            end
            return
        end
        local ok, err = pcall(mod.onTick, ctx_ref)
        if not ok then
            warnf("onTick error in %s: %s", modId, tostring(err))
        end
    end

    local ok, jobId = pcall(scheduler.every, 0.01, tick)
    if ok and jobId then
        tickJobs[modId] = jobId
    else
        warnf("scheduler.every failed for %s: %s", modId, tostring(jobId))
    end
end

-- tick 루프 취소.
local function stopTick(modId)
    local jobId = tickJobs[modId]
    if not jobId then
        return
    end
    tickJobs[modId] = nil
    local scheduler = ctx_ref and ctx_ref.scheduler
    if scheduler and type(scheduler.cancel) == "function" then
        pcall(scheduler.cancel, jobId)
    end
end

-- 모듈 하나의 상태를 목표 상태에 맞춘다.
local function syncModule(modId, mod, shouldBeEnabled)
    local currentlyEnabled = enabledCache[modId] == true

    if shouldBeEnabled and not currentlyEnabled then
        -- 활성화
        enabledCache[modId] = true
        if type(mod.onEnable) == "function" then
            local ok, err = pcall(mod.onEnable, ctx_ref)
            if not ok then
                warnf("onEnable error in %s: %s", modId, tostring(err))
                -- 롤백: 실패한 모듈은 비활성 상태로 되돌린다.
                enabledCache[modId] = false
                setEnabled(modId, false)
                return
            end
        end
        startTick(modId, mod)

    elseif not shouldBeEnabled and currentlyEnabled then
        -- 비활성화
        stopTick(modId)
        enabledCache[modId] = false
        if type(mod.onDisable) == "function" then
            local ok, err = pcall(mod.onDisable, ctx_ref)
            if not ok then
                warnf("onDisable error in %s: %s", modId, tostring(err))
            end
        end
    end
end

-- 모든 모듈을 config 상태에 맞춘다. Config.reload 후에도 호출 가능.
function Lifecycle.sync()
    if not ctx_ref then
        return
    end
    for modId, mod in iterateModules(ctx_ref) do
        local shouldBeEnabled = isEnabled(modId)
        syncModule(modId, mod, shouldBeEnabled)
    end
end

-- 시작. bootstrap이 lifecycle.start(ctx)로 호출.
function Lifecycle.start(ctx)
    if started then
        warnf("already started")
        return
    end
    if type(ctx) ~= "table" then
        error("[RepV4] lifecycle.start: ctx must be a table", 2)
    end
    ctx_ref = ctx
    started = true

    -- 초기 상태: 모든 모듈을 config 기준으로 동기화.
    for modId, mod in iterateModules(ctx_ref) do
        enabledCache[modId] = false
        local shouldBeEnabled = isEnabled(modId)
        syncModule(modId, mod, shouldBeEnabled)
    end
end

-- 정지. 모든 tick 루프를 취소하고 활성 모듈을 비활성화한다.
function Lifecycle.stop()
    if not started then
        return
    end
    for modId, mod in iterateModules(ctx_ref) do
        if enabledCache[modId] == true then
            stopTick(modId)
            if type(mod.onDisable) == "function" then
                pcall(mod.onDisable, ctx_ref)
            end
        end
    end
    tickJobs = {}
    enabledCache = {}
    started = false
end

-- 특정 모듈 활성화. config에도 반영.
function Lifecycle.enable(modId)
    if not ctx_ref then
        return false
    end
    for id, mod in iterateModules(ctx_ref) do
        if id == modId then
            setEnabled(modId, true)
            syncModule(modId, mod, true)
            return enabledCache[modId] == true
        end
    end
    return false
end

-- 특정 모듈 비활성화. config에도 반영.
function Lifecycle.disable(modId)
    if not ctx_ref then
        return false
    end
    for id, mod in iterateModules(ctx_ref) do
        if id == modId then
            setEnabled(modId, false)
            syncModule(modId, mod, false)
            return true
        end
    end
    return false
end

-- 상태 조회.
function Lifecycle.isRunning()
    return started
end

function Lifecycle.activeCount()
    local n = 0
    for _, v in pairs(enabledCache) do
        if v then n = n + 1 end
    end
    return n
end

return Lifecycle