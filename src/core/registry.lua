--!nocheck
-- RepV4 games/registry.lua
-- placeId / GameId 매칭으로 게임 adapter를 선택한다.
-- aerov4 main.lua의 gameFileId 계산(GameId 2619619496 ->
-- PlaceId 6872265039/6872274481)을 manifest 기반으로 일반화했다.
-- 매칭 실패 시 src.games.fallback.adapter를 반환한다.
-- manifest/adapter는 ctx.require로 로드한다 (bootstrap의 customRequire).

local Registry = {}

-- 알려진 게임 manifest 목록. 새 게임 = 여기 한 줄 + manifest 파일.
local GAME_MANIFESTS = {
    "src.games.bedwars.manifest",
}

local cached = nil

local function warnf(fmt, ...)
    warn("[RepV4] games.registry: " .. string.format(fmt, ...))
end

-- manifest가 현재 게임과 매칭되는지.
-- gameIds / placeIds 둘 다 볼 수 있다. aerov4는 GameId와 PlaceId를
-- 함께 보고, repvape은 GameId만 본다. 둘 다 지원한다.
local function matches(manifest)
    local gameId = game.GameId
    local placeId = game.PlaceId

    if type(manifest.gameIds) == "table" then
        for _, id in ipairs(manifest.gameIds) do
            if gameId == id then
                return true
            end
        end
    end
    if type(manifest.placeIds) == "table" then
        for _, id in ipairs(manifest.placeIds) do
            if placeId == id then
                return true
            end
        end
    end
    return false
end

-- adapter shape 보정. 계약상 { id, env, modules, gui } 이지만
-- 일부가 빠져도 부팅이 죽지 않게 기본값을 채운다.
local function normalize(adapter, fallbackId)
    if type(adapter) ~= "table" then
        adapter = {}
    end
    if type(adapter.id) ~= "string" then
        adapter.id = fallbackId or "unknown"
    end
    if type(adapter.env) ~= "table" then
        adapter.env = {}
    end
    if adapter.modules == nil then
        adapter.modules = {}
    end
    if type(adapter.gui) ~= "table" then
        adapter.gui = { tabs = {} }
    end
    if type(adapter.gui.tabs) ~= "table" then
        adapter.gui.tabs = {}
    end
    return adapter
end

-- ctx.require로 모듈 하나 로드. 실패 시 nil, err.
local function loadModule(ctx, name)
    local ok, result = pcall(ctx.require, name)
    if not ok then
        return nil, tostring(result)
    end
    if type(result) ~= "table" then
        return nil, "returned " .. type(result) .. ", expected table"
    end
    return result
end

-- fallback adapter. 파일이 없거나 로드 실패해도 최소 shape를 반환.
local function loadFallback(ctx)
    local adapter, err = loadModule(ctx, "src.games.fallback.adapter")
    if adapter then
        return normalize(adapter, "fallback")
    end
    warnf("fallback adapter load failed (%s); using empty adapter", tostring(err))
    return normalize({
        id = "fallback",
        env = {},
        modules = {},
        gui = { tabs = {} },
    }, "fallback")
end

-- manifest에서 adapter 모듈 이름을 얻는다.
-- manifest.adapter가 없으면 manifest 이름에서 추정한다:
--   "src.games.bedwars.manifest" -> "src.games.bedwars.adapter"
local function adapterNameFor(manifest, manifestName)
    if type(manifest.adapter) == "string" and manifest.adapter ~= "" then
        return manifest.adapter
    end
    return (manifestName:gsub("%.manifest$", ".adapter"))
end

function Registry.getAdapter(ctx)
    if cached then
        return cached
    end

    if type(ctx) ~= "table" or type(ctx.require) ~= "function" then
        error("[RepV4] games.registry: getAdapter(ctx) requires ctx.require", 2)
    end

    for _, manifestName in ipairs(GAME_MANIFESTS) do
        local manifest, err = loadModule(ctx, manifestName)
        if not manifest then
            warnf("manifest load failed: %s (%s)",
                manifestName, tostring(err))
            continue
        end
        if matches(manifest) then
            local adapterName = adapterNameFor(manifest, manifestName)
            local adapter, adapterErr = loadModule(ctx, adapterName)
            if adapter then
                cached = normalize(adapter, manifest.id)
                return cached
            end
            warnf("adapter load failed: %s (%s); trying fallback",
                adapterName, tostring(adapterErr))
        end
    end

    cached = loadFallback(ctx)
    return cached
end

-- 테스트용. 다음 getAdapter 호출이 다시 매칭을 수행한다.
function Registry.reset()
    cached = nil
end

function Registry.manifests()
    return GAME_MANIFESTS
end

return Registry