--!nocheck
-- RepV4 bedwars adapter.lua
-- games/registry.lua가 이 파일을 로드해 { id, env, modules, gui }를 얻는다.
-- repvape bedwars.luau의 I.RepModules 등록, aerov4 6872274481.lua의
-- shared.vape API 연동 대신, RepV4 계약 shape을 직접 반환한다.

local Directory = shared.repv4dev and "RepV4Dev" or "RepV4"

local function loadFile(path)
    local ok, code = pcall(readfile, path)
    if not ok or type(code) ~= "string" or code == "" then
        return nil
    end
    local chunk, err = pcall(loadstring, code, "@" .. path)
    if not chunk then
        return nil
    end
    local okRun, result = pcall(chunk)
    if not okRun then
        return nil
    end
    return result
end

-- env.lua가 일부 함수만 반환해도 모듈이 nil 호출로 죽지 않게
-- no-op fallback을 __index로 깐다.
local defaultEnv = {
    applyKitMods   = function() end,
    clearKitMods   = function() end,
    getPlayerStats = function() return nil end,
    getMatchState  = function() return nil end,
    getKitData     = function() return nil end,
}

local loadedEnv = loadFile(Directory .. "/src/games/bedwars/env.lua")
if type(loadedEnv) ~= "table" then
    loadedEnv = {}
end
local env = setmetatable(loadedEnv, { __index = defaultEnv })

-- tabs.lua는 { { id, label, build }, ... } 배열을 반환해야 한다.
local tabs = loadFile(Directory .. "/src/games/bedwars/gui/tabs.lua")
if type(tabs) ~= "table" then
    tabs = {}
end

return {
    id      = "bedwars",
    env     = env,
    modules = Directory .. "/src/games/bedwars/modules",
    gui     = { tabs = tabs },
}