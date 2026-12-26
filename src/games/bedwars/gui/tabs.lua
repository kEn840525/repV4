--!nocheck
-- RepV4 bedwars gui/tabs.lua
-- adapter.gui.tabs가 이 파일의 반환값을 받는다.
-- 반환: { { id, label, build }, ... } 배열.
-- build(container, ctx)는 GUI 라이브러리가 탭을 그릴 때 호출한다.
-- repvape bedwars.luau의 런타임 UI 조립, aerov4 mainapi.Categories의
-- 카테고리 순회 패턴을 RepV4 모듈 맵(ctx.modules)에 맞게 정리했다.

-- 탭 순서. combat -> blatant -> ... kits 마지막.
local TAB_ORDER = {
    "combat",
    "blatant",
    "utility",
    "inventory",
    "render",
    "world",
    "legit",
    "kits",
}

local TAB_LABELS = {
    combat    = "Combat",
    blatant   = "Blatant",
    utility   = "Utility",
    inventory = "Inventory",
    render    = "Render",
    world     = "World",
    legit     = "Legit",
    kits      = "Kits",
}

-- ctx.modules가 배열이든 id->module 맵이든 순회 가능하게.
local function iterateModules(ctx)
    local modules = ctx and ctx.modules
    if type(modules) ~= "table" then
        return function() end
    end
    -- registry.loadAll이 id->module 맵을 반환한다.
    if modules[1] == nil then
        local keys = {}
        for id in pairs(modules) do
            keys[#keys + 1] = id
        end
        table.sort(keys)
        local i = 0
        return function()
            i = i + 1
            local id = keys[i]
            if id then
                return modules[id]
            end
        end
    end
    -- 배열 형태(테스트/수동 구성)도 지원.
    local i = 0
    return function()
        i = i + 1
        return modules[i]
    end
end

-- 한 카테고리에 속한 모듈을 모은다.
local function modulesByCategory(ctx, category)
    local list = {}
    for mod in iterateModules(ctx) do
        if type(mod) == "table" and mod.category == category then
            list[#list + 1] = mod
        end
    end
    return list
end

-- build 함수: 컨테이너에 카테고리 모듈을 그린다.
-- GUI 라이브러리가 실제 위젯 생성(모듈 카드, 설정)을 담당한다고 가정한다.
-- // FILL: gui/components 쪽에서 실제 위젯 빌더 API가 확정되면
-- 여기서 ctx.gui.renderModuleCard(container, mod, ctx) 같은 호출로 바꾼다.
local function makeBuild(category)
    return function(container, ctx)
        if type(container) ~= "table" and type(container) ~= "userdata" then
            return
        end
        local mods = modulesByCategory(ctx, category)
        for _, mod in ipairs(mods) do
            if type(ctx) == "table"
                and type(ctx.gui) == "table"
                and type(ctx.gui.renderModuleCard) == "function" then
                pcall(ctx.gui.renderModuleCard, container, mod, ctx)
            end
        end
    end
end

local tabs = {}

-- 표준 카테고리 탭.
for _, category in ipairs(TAB_ORDER) do
    if category ~= "kits" then
        tabs[#tabs + 1] = {
            id    = category,
            label = TAB_LABELS[category] or category,
            build = makeBuild(category),
        }
    end
end

-- kits 탭: kit 모듈이 하나라도 있을 때만 추가.
local hasKits = false
for mod in iterateModules(nil) do
    -- ctx 없이 호출되므로 여기서는 스킵. 아래 ctx를 받는 build에서 처리.
    hasKits = true
    break
end
-- ctx 유무와 무관하게 kits 탭은 항상 넣는다.
-- 모듈이 없으면 빈 탭이 된다.
tabs[#tabs + 1] = {
    id    = "kits",
    label = TAB_LABELS.kits,
    build = makeBuild("kits"),
}

return tabs