--!nocheck
-- RepV4 init.lua — repvape 패턴 기반.
-- commits API -> SHA -> tree API -> 변경 파일만 raw(SHA 경로)로 다운로드.
-- 프로필 보호: profiles/default.json만 레포에서 갱신. 사용자 프로필은 로컬 전용.

if not game:IsLoaded() then game.Loaded:Wait() end

local Directory = shared.repv4dev and "RepV4Dev" or "RepV4"
local Options = ... or {}

local cloneref = cloneref or function(ref) return ref end
local isfile = isfile or function(file)
    local ok, res = pcall(readfile, file)
    return ok and res ~= nil and res ~= ""
end
local HttpService = cloneref(game:GetService("HttpService"))

local REPO = "kEn840525/repV4"
local BRANCH = "main"

local function EnsureFolders(filePath)
    local parts = string.split(filePath, "/")
    local current = ""
    for i = 1, #parts - 1 do
        current = (current == "" and parts[i]) or (current .. "/" .. parts[i])
        if not isfolder(current) then makefolder(current) end
    end
end

local function DownloadFile(commit, repoPath, relPath)
    local ok, body = pcall(function()
        return game:HttpGet(
            string.format("https://raw.githubusercontent.com/%s/%s/%s",
                REPO, commit, repoPath), true)
    end)
    if ok and type(body) == "string" then
        local filePath = string.format("%s/%s", Directory, relPath)
        EnsureFolders(filePath)
        if not isfile(filePath) or readfile(filePath) ~= body then
            writefile(filePath, body)
        end
        return true
    end
    return false
end

for _, folder in ipairs({
    Directory,
    Directory .. "/src",
    Directory .. "/src/core",
    Directory .. "/src/services",
    Directory .. "/src/gui",
    Directory .. "/src/games",
    Directory .. "/src/games/bedwars",
    Directory .. "/src/games/bedwars/modules",
    Directory .. "/src/games/fallback",
    Directory .. "/src/shared",
    Directory .. "/src/diagnostics",
    Directory .. "/assets",
    Directory .. "/profiles",
}) do
    if not isfolder(folder) then makefolder(folder) end
end

if not (shared.VapeDeveloper or shared.RepDeveloper or shared.repv4dev) then
    local Commit = Options.Commit
    if not Commit then
        local ok, result = pcall(function()
            return game:HttpGet(
                string.format("https://api.github.com/repos/%s/commits/%s",
                    REPO, BRANCH), true)
        end)
        if ok then
            local okJson, json = pcall(HttpService.JSONDecode, HttpService, result)
            if okJson and type(json) == "table" and json.sha then
                Commit = json.sha
            end
        end
    end

    local NewUser = not isfile(Directory .. "/commit.txt")
        or #listfiles(Directory) < 4
        or not isfile(Directory .. "/main.lua")

    if Commit and (NewUser or readfile(Directory .. "/commit.txt") ~= Commit) then
        local ok, treeResult = pcall(function()
            return game:HttpGet(
                string.format("https://api.github.com/repos/%s/git/trees/%s?recursive=1",
                    REPO, Commit), true)
        end)
        local Updated = false
        if ok then
            local okJson, tree = pcall(HttpService.JSONDecode, HttpService, treeResult)
            if okJson and type(tree) == "table" and type(tree.tree) == "table" then
                local allOk = true
                for _, item in ipairs(tree.tree) do
                    if item.type ~= "blob" or type(item.path) ~= "string" then
                        continue
                    end
                    -- 프로필 보호: default.json만 레포에서 갱신.
                    -- 사용자 프로필(main.json 등)은 로컬 전용으로 남긴다.
                    local wanted = item.path == "main.lua"
                        or item.path:find("^src/") ~= nil
                        or item.path:find("^assets/") ~= nil
                        or item.path == "profiles/default.json"
                    if not wanted then
                        continue
                    end
                    if not DownloadFile(Commit, item.path, item.path) then
                        allOk = false
                    end
                end
                Updated = allOk
            end
        end
        if Updated then
            writefile(Directory .. "/commit.txt", Commit)
            warn(string.format("[RepV4] updated -> %s", Commit:sub(1, 7)))
        else
            warn("[RepV4] update failed")
        end
    end
end

local mainCode = readfile(Directory .. "/main.lua")
if not mainCode or mainCode == "" then
    error("[RepV4] main.lua missing")
end
return loadstring(mainCode, "main")(Options)