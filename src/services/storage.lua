--!nocheck
-- RepV4 services/storage.lua
-- 파일 시스템 접근을 한 곳으로 모은다.
-- core/profiles.lua, core/config.lua가 이 서비스를 통해서만 파일에 접근한다.
-- repvape init.lua의 readfile/isfile/isfolder/makefolder/writefile/listfiles
-- fallback, EnsureFolders/ReadFile/WriteFileVerified 패턴,
-- aerov4 downloader.lua의 동일 fallback과 wipeFolder 패턴을 따른다.

local Storage = {}

-- ── executor fallback ───────────────────────────────────────────
local readfile = readfile or function()
    return ""
end

local isfile = isfile or function(file)
    local ok, res = pcall(readfile, file)
    return ok and res ~= nil and res ~= ""
end

local isfolder = isfolder or function()
    return false
end

local makefolder = makefolder or function() end

local writefile = writefile or function() end

local listfiles = listfiles or function()
    return {}
end

local delfile = delfile or function(file)
    writefile(file, "")
end

-- ── 내부 헬퍼 ───────────────────────────────────────────────────
-- 경로의 상위 폴더를 순서대로 만든다. repvape EnsureFolders와 동일.
local function ensureFolders(filePath)
    local parts = string.split(filePath, "/")
    local current = ""
    for i = 1, #parts - 1 do
        current = (current == "" and parts[i]) or (current .. "/" .. parts[i])
        if not isfolder(current) then
            pcall(makefolder, current)
        end
    end
end

-- ── 공개 API ────────────────────────────────────────────────────

-- 파일 읽기. 실패 시 nil.
function Storage.read(path)
    if type(path) ~= "string" or path == "" then
        return nil
    end
    local ok, body = pcall(readfile, path)
    if ok and type(body) == "string" then
        return body
    end
    return nil
end

-- 파일 쓰기. 상위 폴더를 자동 생성하고, 쓴 뒤 다시 읽어 검증한다.
-- repvape WriteFileVerified 패턴.
function Storage.write(path, body)
    if type(path) ~= "string" or path == "" then
        return false
    end
    if type(body) ~= "string" then
        return false
    end
    ensureFolders(path)
    -- 이미 같은 내용이면 쓰기 생략.
    if isfile(path) and Storage.read(path) == body then
        return true
    end
    if not pcall(writefile, path, body) then
        return false
    end
    -- 검증: 다시 읽어 같은 내용인지 확인.
    return Storage.read(path) == body
end

-- 파일 존재 여부.
function Storage.exists(path)
    if type(path) ~= "string" or path == "" then
        return false
    end
    return isfile(path)
end

-- 폴더 존재 여부.
function Storage.folderExists(path)
    if type(path) ~= "string" or path == "" then
        return false
    end
    return isfolder(path)
end

-- 폴더 생성. 이미 있으면 아무것도 안 한다.
function Storage.makeFolder(path)
    if type(path) ~= "string" or path == "" then
        return false
    end
    if isfolder(path) then
        return true
    end
    return pcall(makefolder, path)
end

-- 디렉토리 안의 항목 목록. listfiles가 없으면 빈 배열.
function Storage.list(path)
    if type(path) ~= "string" or path == "" then
        return {}
    end
    local ok, entries = pcall(listfiles, path)
    if ok and type(entries) == "table" then
        return entries
    end
    return {}
end

-- 파일 삭제. delfile이 없으면 빈 내용으로 덮어쓴다.
function Storage.delete(path)
    if type(path) ~= "string" or path == "" then
        return false
    end
    if not isfile(path) then
        return true
    end
    return pcall(delfile, path)
end

-- 폴더 안의 모든 파일을 순회하며 조건에 맞는 것만 삭제.
-- aerov4 wipeFolder 패턴 (단, watermark 조건 대신 predicate).
function Storage.wipeFolder(path, predicate)
    if type(path) ~= "string" or path == "" then
        return
    end
    if not isfolder(path) then
        return
    end
    local entries = Storage.list(path)
    for _, entry in ipairs(entries) do
        if type(entry) ~= "string" then
            continue
        end
        local fullPath = entry
        if entry:sub(1, #path) ~= path then
            fullPath = path .. "/" .. entry
        end
        if isfile(fullPath) then
            if type(predicate) ~= "function" or predicate(fullPath) then
                pcall(delfile, fullPath)
            end
        end
    end
end

-- JSON 읽기/쓰기 헬퍼. HttpService:JSONDecode/JSONEncode 사용.
local HttpService = game:GetService("HttpService")

function Storage.readJSON(path)
    local body = Storage.read(path)
    if not body or body == "" then
        return nil
    end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, body)
    if ok and type(data) == "table" then
        return data
    end
    return nil
end

function Storage.writeJSON(path, data)
    if type(data) ~= "table" then
        return false
    end
    local ok, body = pcall(HttpService.JSONEncode, HttpService, data)
    if not ok or type(body) ~= "string" then
        return false
    end
    return Storage.write(path, body)
end

return Storage