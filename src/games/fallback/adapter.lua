--!nocheck
-- RepV4 fallback adapter.lua
-- games/registry.lua가 placeId/GameId 매칭에 실패했을 때 반환.
-- 부팅이 nil deref 없이 진행되도록 bedwars adapter와 동일한 shape을
-- no-op으로 채운다.

return {
    id = "fallback",

    env = {
        applyKitMods   = function() end,
        clearKitMods   = function() end,
        getPlayerStats = function() return nil end,
        getMatchState  = function() return nil end,
        getKitData     = function() return nil end,
    },

    -- 경로 문자열이 아니라 빈 배열. listfiles 없는 executor에서
    -- registry.loadAll이 빈 맵을 얻도록.
    modules = {},

    gui = { tabs = {} },
}