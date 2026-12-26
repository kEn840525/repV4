--!nocheck
-- RepV4 bedwars manifest.lua
-- PlaceId / GameId 매칭 데이터. games/registry.lua가 이 테이블을 읽어
-- adapter를 선택한다.
-- repvape main.lua: GameId == 2619619496 게이트.
-- aerov4 games/: PlaceId 6872265039(루트) + 6872274481(매치) 파일 존재.

return {
    id     = "bedwars",
    name   = "BedWars",

    -- Universe ID. repvape의 BedWars 게이트와 동일.
    gameIds = {
        2619619496,
    },

    -- Place ID. aerov4가 games/ 아래에 두 파일로 들고 있는 값들.
    -- 루트 place(6872265039)와 매치 place(6872274481) 둘 다 매칭.
    placeIds = {
        6872265039,
        6872274481,
    },

    -- games/registry.lua의 adapterNameFor()가 이 필드를 우선 사용.
    adapter = "src.games.bedwars.adapter",
}