--!nocheck
-- RepV4 registry.lua
-- adapter.modules(이미 로드된 모듈 테이블) 또는 문자열 경로를 받아
-- id -> module 맵으로 평탄화하고 단일 계약을 검증한다.
-- kits도 다른 카테고리와 동일하게 취급한다.
-- repvape의 I.RepModules 문자열 키 저장, aerov4의 run 래퍼(8회마다 yield)를 참고.

local Directory = shared.repv4dev and "RepV4Dev" or "RepV4"

local Registry = {}

local loaded = {}   -- id -> module
local order = {}    -- 로드 순서 유지 (배열)
local lastCount = 0

local REQUIRED = { "id", "name", "category", "settings" }

local function fail(fmt, ...)
    error("[RepV4] registry: " .. string.format(fmt, ...), 3)
end

-- 파일 존재 확인. isfile/readfile 어느 쪽이든.
local function fileExists(path)
    if isfile then
        local ok, res = pcall(isfile, path)
        if ok then
            return res
        end
    end
    local ok, res = pcall(readfile, path)
    return ok and res ~= nil and res ~= ""
end

-- 디렉토리의 .lua 파일 목록. listfiles 반환 형식이 executor마다 다르므로
-- 전체 경로/파일명 둘 다 처리한다.
local function listLuaFiles(dir)
    if not listfiles then
        return {}
    end
    local ok, entries = pcall(listfiles, dir)
    if not ok or type(entries) ~= "table" then
        return {}
    end
    local files = {}
    for _, entry in ipairs(entries) do
        if type(entry) == "string" and entry:find("%.lua$") then
            if entry:sub(1, #dir) == dir then
                files[#files + 1] = entry
            else
                files[#files + 1] = dir .. "/" .. entry
            end
        end
    end
    table.sort(files)
    return files
end

-- 모듈 파일 하나 로드. loadstring(readfile) 기반.
local function loadModuleFile(path)
    local code = readfile(path)
    if not code or code == "" then
        fail("empty module file: %s", path)
    end
    local chunk, err = loadstring(code, "@" .. path)
    if not chunk then
        fail("compile failed for %s: %s", path, tostring(err))
    end
    local ok, result = pcall(chunk)
    if not ok then
        fail("runtime error in %s: %s", path, tostring(result))
    end
    return result
end

-- 모듈 테이블 검증.
local function validate(mod)
    if type(mod) ~= "table" then
        fail("module is not a table (got %s)", type(mod))
    end
    for _, key in ipairs(REQUIRED) do
        if mod[key] == nil then
            fail("module missing required field '%s' (id=%s)",
                key, tostring(mod.id))
        end
    end
    if type(mod.id) ~= "string" or mod.id == "" then
        fail("module id must be a non-empty string")
    end
    if type(mod.name) ~= "string" then
        fail("module '%s': name must be a string", mod.id)
    end
    if type(mod.category) ~= "string" then
        fail("module '%s': category must be a string", mod.id)
    end
    if type(mod.settings) ~= "table" then
        fail("module '%s': settings must be a table", mod.id)
    end
end

-- 모듈 하나 등록. 이미 있으면 에러.
local function register(mod)
    validate(mod)
    if loaded[mod.id] then
        fail("duplicate module id: %s", mod.id)
    end
    loaded[mod.id] = mod
    order[#order + 1] = mod.id
end

-- 반환값이 배열이면 펼쳐서 각각 등록, 단일 테이블이면 그대로 등록.
local function ingest(result)
    if type(result) ~= "table" then
        return
    end
    -- 배열 판별: [1]이 테이블이고 [1].id가 문자열이면 배열.
    if type(result[1]) == "table" and type(result[1].id) == "string" then
        for _, mod in ipairs(result) do
            register(mod)
        end
    elseif type(result.id) == "string" then
        register(result)
    else
        -- 알 수 없는 형태. 무시하지 않고 실패.
        fail("module table has neither .id nor array shape")
    end
end

-- 문자열 경로 아래의 모든 .lua 파일을 로드.
local function loadFromPath(path)
    local files = listLuaFiles(path)
    if #files == 0 then
        -- listfiles가 없거나 경로가 비었을 때. 에러 대신 빈 결과.
        return
    end
    for i, file in ipairs(files) do
        -- aerov4 run 래퍼: 8개마다 한 번 yield.
        if i % 8 == 0 and coroutine.isyieldable() then
            task.wait()
        end
        local ok, result = pcall(loadModuleFile, file)
        if ok then
            ingest(result)
        else
            -- 한 파일 실패가 전체를 막지 않도록 경고 후 계속.
            warn(string.format("[RepV4] registry: %s", tostring(result)))
        end
    end
end

-- 테이블(단일 또는 배열)을 평탄화.
local function loadFromTable(source)
    if type(source[1]) == "table" and type(source[1].id) == "string" then
        for _, mod in ipairs(source) do
            register(mod)
        end
    elseif type(source.id) == "string" then
        register(source)
    end
end

-- 공개 API.
-- source: 문자열 경로 또는 모듈 테이블(단일/배열)
-- 반환: id -> module 맵
function Registry.loadAll(source)
    loaded = {}
    order = {}
    lastCount = 0

    if type(source) == "string" then
        loadFromPath(source)
    elseif type(source) == "table" then
        loadFromTable(source)
    else
        fail("loadAll expects string path or table (got %s)", type(source))
    end

    lastCount = #order
    return loaded
end

function Registry.count()
    return lastCount
end

function Registry.get(id)
    return loaded[id]
end

function Registry.ids()
    return order
end

return Registry