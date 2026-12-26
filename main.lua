--!nocheck
-- RepV4 main.lua — repvape main.lua 골격 기반.
-- init.lua가 src/ 전체를 내려받은 상태로 이 파일을 호출한다.

local Directory = shared.repv4dev and "RepV4Dev" or "RepV4"
local Options = ... or {}

-- BedWars 전용 게이트 (repvape: 2619619496)
if game.GameId ~= 2619619496 then
    warn("[RepV4] only BedWars is supported")
    return
end

-- 기존 Vape 계열 언인젝트
if shared.vape then
    pcall(function() shared.vape:Uninject() end)
    shared.vape = nil
end

-- executor별 queue_on_teleport 후보 탐색
local function getQueue()
    local candidates = {
        queue_on_teleport,
        queueonteleport,
        queue_on_rejoin,
        queue_on_join,
        queueteleport,
        syn and syn.queue_on_teleport,
        fluxus and fluxus.queue_on_teleport,
    }
    for _, fn in ipairs(candidates) do
        if type(fn) == "function" then
            return fn
        end
    end
    return nil
end

-- 텔레포트 재주입 (repvape: queue_on_teleport)
local Queue = getQueue()
if Queue and not shared.RepV4TeleportQueued then
    shared.RepV4TeleportQueued = true
    local Source = 'game:HttpGet("https://raw.githubusercontent.com/kEn840525/repV4/main/init.lua", true)'
    local Script = string.format('loadstring(%s, "init")()', Source)
    if shared.repv4dev then
        Script = "shared.repv4dev = true\n" .. Script
    end
    pcall(Queue, Script)
end

-- 부트스트랩 로드
local bootstrapPath = Directory .. "/src/core/bootstrap.lua"
local bootstrapCode = readfile(bootstrapPath)
if not bootstrapCode or bootstrapCode == "" then
    error("[RepV4] bootstrap.lua missing at " .. bootstrapPath)
end

return loadstring(bootstrapCode, "bootstrap")(Options)