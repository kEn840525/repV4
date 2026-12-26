--!nocheck
-- RepV4 context.lua
-- Bootstrap에서 Context.new(Options, customRequire)로 호출된다.
-- loader가 없으면 내부 로더로 fallback (단독 로드/테스트용).
-- 모듈은 서비스를 ctx.<field>로 접근한다. ctx.require로 서비스를
-- 다시 require하면 별도 인스턴스가 생기므로 금지.

local Directory = shared.repv4dev and "RepV4Dev" or "RepV4"

local function makeDefaultLoader()
    local cache = {}
    return function(name)
        if cache[name] ~= nil then
            return cache[name] or nil
        end
        local rel = name:gsub("%.", "/")
        local candidates = {
            Directory .. "/" .. rel .. ".lua",
            Directory .. "/" .. rel .. "/init.lua",
        }
        for _, path in ipairs(candidates) do
            local ok, code = pcall(readfile, path)
            if ok and code and code ~= "" then
                local chunk = loadstring(code, "@" .. path)
                if chunk then
                    local okRun, result = pcall(chunk)
                    if okRun then
                        cache[name] = result or true
                        return result
                    end
                end
            end
        end
        cache[name] = false
        return nil
    end
end

local Context = {}

function Context.new(options, loader)
    options = type(options) == "table" and options or {}
    if type(loader) ~= "function" then
        loader = makeDefaultLoader()
    end

    local ctx = {
        options = options,
        require = loader,
    }

    local function load(name, default)
        local ok, mod = pcall(loader, name)
        if ok and type(mod) == "table" then
            return mod
        end
        return default or {}
    end

    -- 실행 환경 감지 (executor capability)
    ctx.capabilities = load("src.core.capabilities")

    -- 서비스
    ctx.storage    = load("src.services.storage")
    ctx.http       = load("src.services.http")
    ctx.input      = load("src.services.input")
    ctx.render     = load("src.services.rendering")
    ctx.notify     = load("src.services.notifications")
    ctx.scheduler  = load("src.services.scheduler")

    -- 로거: 실패 시 no-op으로 대체
    ctx.log = load("src.diagnostics.logger", {
        debug = function() end,
        info  = function() end,
        warn  = function() end,
        error = function() end,
    })

    -- 설정 / 프로필
    ctx.config  = load("src.core.config")
    ctx.profile = load("src.core.profiles")

    -- bootstrap이 채운다
    ctx.adapter = nil
    ctx.env     = nil
    ctx.modules = nil

    return ctx
end

return Context