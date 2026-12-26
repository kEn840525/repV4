--!nocheck
-- RepV4 bedwars env.lua
-- BedWars 게임 환경 접근. adapter가 이 파일을 loadstring(readfile)로
-- 로드해 ctx.env로 노출한다.
-- aerov4 6872274481.lua의 getLocalKits(PlayingAsKits 속성 읽기),
-- store.matchState, repvape bedwars.luau의 getcustomasset 래핑 패턴을
-- 참고해 RepV4 env 인터페이스로 정리했다.

local Players = game:GetService("Players")
local player = Players.LocalPlayer

local env = {}

-- ── kit 데이터 ──────────────────────────────────────────────────
-- aerov4 getLocalKits: LocalPlayer:GetAttribute('PlayingAsKits')는
-- "kit1,kit2" 형태의 문자열이다. "none"은 제외한다.
local function parseKitList(raw)
    local list = {}
    if type(raw) ~= "string" or raw == "" then
        return list
    end
    for kit in raw:gmatch("[%w_]+") do
        if kit ~= "none" and kit ~= "" then
            list[#list + 1] = kit
        end
    end
    return list
end

function env.getKitData(target)
    local p = target or player
    if not p then
        return {}
    end
    local ok, raw = pcall(function()
        return p:GetAttribute("PlayingAsKits")
    end)
    if not ok then
        return {}
    end
    return parseKitList(raw)
end

-- ── 매치 상태 ───────────────────────────────────────────────────
-- aerov4 store.matchState를 1순위로, 없으면 workspace의 매치 폴더를 본다.
-- 반환값이 0이면 매치 밖, >0이면 진행 중.
function env.getMatchState()
    local store = getgenv().store
    if type(store) == "table" and type(store.matchState) == "number" then
        return store.matchState
    end
    -- repvape CatMatchHold: PlayerConnected 속성이 있으면 매치 중.
    local ok, connected = pcall(function()
        return player:GetAttribute("PlayerConnected")
    end)
    if ok and connected then
        return 1
    end
    return 0
end

-- ── 플레이어 스탯 ───────────────────────────────────────────────
-- BedWars는 스탯을 속성/커스텀 데이터로 노출한다.
-- 알려진 속성(kills, finalKills, bedsBroken, wins)을 우선 읽고,
-- 없으면 빈 테이블을 반환한다.
local STAT_ATTRS = {
    kills = "Kills",
    finalKills = "FinalKills",
    bedsBroken = "BedsBroken",
    wins = "Wins",
}

function env.getPlayerStats(target)
    local p = target or player
    if not p then
        return nil
    end
    local stats = {}
    local any = false
    for key, attr in pairs(STAT_ATTRS) do
        local ok, value = pcall(function()
            return p:GetAttribute(attr)
        end)
        if ok and value ~= nil then
            stats[key] = value
            any = true
        end
    end
    if not any then
        return nil
    end
    return stats
end

-- ── kit mods ────────────────────────────────────────────────────
-- 모듈이 kit 스탯 변조를 등록하는 자리.
-- getgenv().repv4KitMods에 노출해 다른 모듈/프로필이 읽을 수 있다.
-- 실제 스탯 반영은 BedWars의 kit 툴/속성에 접근하는 훅이 필요하다.
-- // FILL: 키트별 스탯 변조를 실제로 적용하는 로직 (remote/속성 훅)

local function ensureModTable()
    if type(getgenv().repv4KitMods) ~= "table" then
        getgenv().repv4KitMods = {}
    end
    return getgenv().repv4KitMods
end

function env.applyKitMods(kitId, mods)
    if type(kitId) ~= "string" or kitId == "" then
        return
    end
    if type(mods) ~= "table" then
        return
    end
    local store = ensureModTable()
    store[kitId] = mods
    -- // FILL: 여기서 실제 kit 스탯을 변조한다.
    -- 예: kit tool을 찾아 damage/speed 등 속성을 덮어쓰기.
end

function env.clearKitMods(kitId)
    if type(kitId) ~= "string" or kitId == "" then
        return
    end
    local store = ensureModTable()
    store[kitId] = nil
    -- // FILL: 실제 kit 스탯 변조를 되돌린다.
end

return env