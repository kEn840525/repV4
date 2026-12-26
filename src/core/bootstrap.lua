--!nocheck
-- RepV4 bootstrap.lua
-- main.lua가 호출하는 부팅 진입점.
-- repvape init.lua의 cloneref/isfile fallback, aerov4 main.lua의
-- executor별 보정 패턴을 따른다. repV4는 파일 분리 구조이므로
-- require 대신 customRequire(loadstring + readfile)를 사용한다.

local Directory = shared.repv4dev and "RepV4Dev" or "RepV4"
local Options = ...
if type(Options) ~= "table" then
    Options = {}
end

-- ── executor 호환 유틸 ──────────────────────────────────────────
-- aerov4 main.lua: queue_on_teleport / isfile / cloneref fallback
local function getWait()
    if task and task.wait then
        return task.wait
    end
    if wait then
        return wait
    end
    return function(seconds)
        local start = os.clock()
        while os.clock() - start < (seconds or 0) do end
    end
end
local waitFn = getWait()

local function getClock()
    if os and os.clock then
        return os.clock
    end
    if tick then
        return tick
    end
    return function()
        return 0
    end
end
local clock = getClock()

local isYieldable = (coroutine and coroutine.isyieldable)
    or function()
        return true
    end

local function fileExists(path)
    if isfile then
        local ok, result = pcall(isfile, path)
        if ok then
            return result
        end
    end
    local ok, result = pcall(readfile, path)
    return ok and result ~= nil and result ~= ""
end

-- repvape init.lua: package.path 등록. 표준 Lua require를 쓰는
-- executor에서는 이 경로가 유효하다. Luau require는 별개로
-- customRequire가 담당한다.
if package and package.path then
    package.path = table.concat({
        Directory .. "/?.lua",
        Directory .. "/?/init.lua",
        Directory .. "/src/?.lua",
        Directory .. "/src/?/init.lua",
        package.path,
    }, ";")
end

-- ── customRequire ───────────────────────────────────────────────
-- "src.core.context" -> RepV4/src/core/context.lua
local moduleCache = {}

local function resolveModulePath(name)
    if type(name) ~= "string" then
        return nil
    end
    local rel = name:gsub("%.", "/")
    local candidates = {
        Directory .. "/" .. rel .. ".lua",
        Directory .. "/" .. rel .. "/init.lua",
        Directory .. "/src/" .. rel .. ".lua",
        Directory .. "/src/" .. rel .. "/init.lua",
    }
    for _, path in ipairs(candidates) do
        if fileExists(path) then
            return path
        end
    end
    return nil
end

local function customRequire(name)
    local cached = moduleCache[name]
    if cached ~= nil then
        return cached
    end
    local path = resolveModulePath(name)
    if not path then
        error("[RepV4] bootstrap: module not found: " .. tostring(name), 2)
    end
    local code = readfile(path)
    if not code or code == "" then
        error("[RepV4] bootstrap: empty module: " .. path, 2)
    end
    local chunk, err = loadstring(code, "@" .. path)
    if not chunk then
        error("[RepV4] bootstrap: compile failed for "
            .. path .. ": " .. tostring(err), 2)
    end
    local result = chunk()
    if result == nil then
        result = true
    end
    moduleCache[name] = result
    return result
end

-- ── 프레임 양보 ─────────────────────────────────────────────────
-- repvape 번들 로더의 yield 패턴. 0.6초 경과 전에는 6ms,
-- 이후에는 16ms 간격으로 양보한다.
local startClock = clock()
local lastYield = startClock

local function bundlePause()
    local now = clock()
    local threshold = (now - startClock > 0.6) and 0.016 or 0.006
    if now - lastYield > threshold and isYieldable() then
        waitFn()
        lastYield = clock()
    end
end

local function fail(stage, err)
    error(string.format("[RepV4] bootstrap failed at %s: %s",
        stage, tostring(err)), 0)
end

-- ── 1. context ──────────────────────────────────────────────────
bundlePause()
local okContext, Context = pcall(customRequire, "src.core.context")
if not okContext then
    fail("context load", Context)
end
if type(Context) ~= "table" or type(Context.new) ~= "function" then
    fail("context", "src.core.context must expose .new(options)")
end
local ctx = Context.new(Options)
ctx.require = customRequire

-- ── 2. 게임 어댑터 (fallback 포함) ──────────────────────────────
bundlePause()
local okGames, GameRegistry = pcall(customRequire, "src.games.registry")
if not okGames then
    fail("games.registry load", GameRegistry)
end
if type(GameRegistry) ~= "table"
    or type(GameRegistry.getAdapter) ~= "function" then
    fail("games.registry", "missing getAdapter()")
end
local okAdapter, adapter = pcall(GameRegistry.getAdapter)
if not okAdapter then
    fail("games.registry.getAdapter", adapter)
end
if type(adapter) ~= "table" then
    fail("adapter", "getAdapter() returned non-table")
end
ctx.adapter = adapter
ctx.env = adapter.env or {}

-- ── 3. 모듈 로드 (kits 포함, 단일 계약) ─────────────────────────
bundlePause()
local okRegistry, ModuleRegistry = pcall(customRequire, "src.core.registry")
if not okRegistry then
    fail("registry load", ModuleRegistry)
end
if type(ModuleRegistry) ~= "table"
    or type(ModuleRegistry.loadAll) ~= "function" then
    fail("registry", "missing loadAll(modules)")
end
local okLoad, modules = pcall(
    ModuleRegistry.loadAll, adapter.modules or {})
if not okLoad then
    fail("registry.loadAll", modules)
end
ctx.modules = modules or {}

-- ── 4. lifecycle ────────────────────────────────────────────────
bundlePause()
local okLifecycle, Lifecycle = pcall(customRequire, "src.core.lifecycle")
if not okLifecycle then
    fail("lifecycle load", Lifecycle)
end
if type(Lifecycle) ~= "table" or type(Lifecycle.start) ~= "function" then
    fail("lifecycle", "missing start(ctx)")
end
local okStart, startErr = pcall(Lifecycle.start, ctx)
if not okStart then
    fail("lifecycle.start", startErr)
end

-- ── 5. GUI (선택) ───────────────────────────────────────────────
bundlePause()
local okGui, Gui = pcall(customRequire, "src.gui.init")
if okGui and type(Gui) == "table" and type(Gui.start) == "function" then
    local okGuiStart, guiErr = pcall(Gui.start, ctx)
    if not okGuiStart then
        warn("[RepV4] bootstrap: gui.start failed: " .. tostring(guiErr))
    end
else
    warn("[RepV4] bootstrap: src.gui.init unavailable, continuing without GUI")
end

return ctx