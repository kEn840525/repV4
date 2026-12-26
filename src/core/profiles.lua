--!nocheck
-- RepV4 core/profiles.lua
-- 프로필 로드/저장/병합/검증/마이그레이션.
-- 활성 프로필 기본값은 "main". "default"는 레포에서 내려오는 읽기 전용
-- 기본값 레이어라 save()가 차단된다.

local Profiles = {}

local storage = nil
local Directory = shared.repv4dev and "RepV4Dev" or "RepV4"

local function profileDir()
    return Directory .. "/profiles"
end

local function profilePath(name)
    return profileDir() .. "/" .. name .. ".json"
end

local function pointerPath()
    return profileDir() .. "/profile.txt"
end

function Profiles.init(storageService)
    storage = storageService
end

local function readFile(path)
    if storage and storage.read then
        return storage.read(path)
    end
    local ok, body = pcall(readfile, path)
    if ok and type(body) == "string" then
        return body
    end
    return nil
end

local function writeFile(path, body)
    if storage and storage.write then
        return storage.write(path, body)
    end
    return pcall(writefile, path, body)
end

local function fileExists(path)
    if storage and storage.exists then
        return storage.exists(path)
    end
    local ok, res = pcall(isfile, path)
    if ok then
        return res
    end
    local ok2, body = pcall(readfile, path)
    return ok2 and body ~= nil and body ~= ""
end

local function listDir(path)
    if storage and storage.list then
        return storage.list(path)
    end
    local ok, entries = pcall(listfiles, path)
    if ok and type(entries) == "table" then
        return entries
    end
    return {}
end

local HttpService = game:GetService("HttpService")

local function decodeJSON(body)
    if type(body) ~= "string" or body == "" then
        return nil
    end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, body)
    if ok and type(data) == "table" then
        return data
    end
    return nil
end

local function encodeJSON(data)
    if type(data) ~= "table" then
        return nil
    end
    local ok, body = pcall(HttpService.JSONEncode, HttpService, data)
    if ok and type(body) == "string" then
        return body
    end
    return nil
end

local function deepMerge(base, override)
    if type(base) ~= "table" then
        return override
    end
    if type(override) ~= "table" then
        return base
    end
    local result = {}
    for k, v in pairs(base) do
        result[k] = v
    end
    for k, v in pairs(override) do
        if type(result[k]) == "table" and type(v) == "table" then
            result[k] = deepMerge(result[k], v)
        else
            result[k] = v
        end
    end
    return result
end

function Profiles.validate(data)
    if type(data) ~= "table" then
        return false, "profile data must be a table"
    end
    return true
end

function Profiles.migrate(data)
    if type(data) ~= "table" then
        return {}
    end
    return data
end

function Profiles.list()
    local names = {}
    local entries = listDir(profileDir())
    for _, entry in ipairs(entries) do
        if type(entry) == "string" then
            local filename = entry
            if entry:sub(1, #profileDir()) == profileDir() then
                filename = entry:sub(#profileDir() + 2)
            end
            local name = filename:match("^(.+)%.json$")
            if name and not name:match("%.bak$") and not name:match("%.backup$") then
                names[#names + 1] = name
            end
        end
    end
    table.sort(names, function(a, b)
        if a == "main" then return true end
        if b == "main" then return false end
        if a == "default" then return true end
        if b == "default" then return false end
        return a:lower() < b:lower()
    end)
    return names
end

-- 활성 프로필 포인터. 없으면 "main".
function Profiles.active()
    local body = readFile(pointerPath())
    if type(body) == "string" then
        local name = body:gsub("%s+", "")
        if name ~= "" then
            return name
        end
    end
    return "main"
end

function Profiles.setActive(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    return writeFile(pointerPath(), name) and true or false
end

function Profiles.load(name)
    name = name or Profiles.active()
    local path = profilePath(name)
    local body = readFile(path)
    local data = decodeJSON(body)
    if type(data) ~= "table" then
        if name ~= "default" then
            return Profiles.load("default")
        end
        return {}
    end
    data = Profiles.migrate(data)
    local ok = Profiles.validate(data)
    if not ok then
        return Profiles.load("default")
    end
    return data
end

-- default를 베이스로, 활성 프로필을 override로 병합.
function Profiles.loadMerged(name)
    name = name or Profiles.active()
    local defaultData = Profiles.load("default")
    if name and name ~= "default" then
        local data = Profiles.load(name)
        return deepMerge(defaultData, data)
    end
    return defaultData
end

-- "default"는 읽기 전용. 레포에서 내려오므로 사용자 저장 차단.
function Profiles.save(name, data)
    if type(name) ~= "string" or name == "" then
        return false, "invalid profile name"
    end
    if name == "default" then
        return false, "default profile is read-only (shipped from repo)"
    end
    if type(data) ~= "table" then
        return false, "data must be a table"
    end
    local body = encodeJSON(data)
    if not body then
        return false, "encode failed"
    end
    local path = profilePath(name)

    local existing = readFile(path)
    if existing == body then
        return true
    end

    if existing and existing ~= "" then
        writeFile(path .. ".bak", existing)
    end

    local ok = writeFile(path, body)
    if not ok then
        return false, "write failed"
    end
    return true
end

function Profiles.saveActive(data)
    return Profiles.save(Profiles.active(), data)
end

function Profiles.delete(name)
    if type(name) ~= "string" or name == ""
        or name == "default" or name == "main" then
        return false
    end
    local path = profilePath(name)
    if not fileExists(path) then
        return true
    end
    if storage and storage.delete then
        return storage.delete(path)
    end
    return pcall(delfile, path)
end

return Profiles