--!nocheck
-- RepV4 capabilities.lua
-- 실행 환경 감지. context 초기화 때 로드되어 ctx.capabilities에 붙는다.
-- 감지 패턴은 repvape/aerov4의 identifyexecutor / isfile / getcustomasset
-- 사용례와 UNC 표준의 능력 탐지 관례를 따른다.

local Capabilities = {}

-- 전역 함수 존재 여부를 안전하게 확인.
-- 어떤 executor는 getgenv()에, 어떤 건 _G에 함수를 둔다. 둘 다 본다.
local function checkGlobal(name)
    local env = (type(getgenv) == "function" and getgenv()) or _G
    if type(env) == "table" and type(env[name]) == "function" then
        return true
    end
    if type(rawget(_G, name)) == "function" then
        return true
    end
    return false
end

-- 전역 함수 참조 반환. 없으면 nil.
local function getGlobal(name)
    local env = (type(getgenv) == "function" and getgenv()) or _G
    if type(env) == "table" and type(env[name]) == "function" then
        return env[name]
    end
    if type(rawget(_G, name)) == "function" then
        return rawget(_G, name)
    end
    return nil
end

-- executor 이름·버전 감지.
-- repvape는 identifyexecutor를 로그 마커로, aerov4는 오류 팝업에 쓴다.
local function detectExecutor()
    local name, version = "Unknown", ""
    if type(identifyexecutor) == "function" then
        local ok, n, v = pcall(identifyexecutor)
        if ok then
            name = tostring(n or "Unknown")
            version = tostring(v or "")
        end
    elseif type(getexecutorname) == "function" then
        local ok, n = pcall(getexecutorname)
        if ok then
            name = tostring(n or "Unknown")
        end
    end
    return name, version
end

local function init()
    local name, version = detectExecutor()
    Capabilities.executorName = name
    Capabilities.executorVersion = version

    -- 파일 시스템 (init.lua / bootstrap 로컬 미러의 전제)
    Capabilities.hasWritefile  = checkGlobal("writefile")
    Capabilities.hasReadfile   = checkGlobal("readfile")
    Capabilities.hasIsfile     = checkGlobal("isfile")
    Capabilities.hasDelfile    = checkGlobal("delfile")
    Capabilities.hasMakefolder = checkGlobal("makefolder")
    Capabilities.hasIsfolder   = checkGlobal("isfolder")
    Capabilities.hasListfiles  = checkGlobal("listfiles")

    -- 코드 실행
    Capabilities.hasLoadstring = checkGlobal("loadstring")
    Capabilities.hasGetgenv    = checkGlobal("getgenv")
    Capabilities.hasGetfenv    = checkGlobal("getfenv")
    Capabilities.hasSetfenv    = checkGlobal("setfenv")

    -- 메타메서드·훅 (모듈이 쓸 수 있는 훅 능력)
    Capabilities.hasHookmetamethod  = checkGlobal("hookmetamethod")
    Capabilities.hasHookfunction    = checkGlobal("hookfunction")
    Capabilities.hasGetrawmetatable = checkGlobal("getrawmetatable")
    Capabilities.hasSetrawmetatable = checkGlobal("setrawmetatable")
    Capabilities.hasNewcclosure     = checkGlobal("newcclosure")
    Capabilities.hasCheckcaller     = checkGlobal("checkcaller")
    Capabilities.hasIslclosure      = checkGlobal("islclosure")
    Capabilities.hasIscclosure      = checkGlobal("iscclosure")

    -- 리플렉션·검사
    Capabilities.hasGetconnections   = checkGlobal("getconnections")
    Capabilities.hasGetsignal        = checkGlobal("getsignal")
    Capabilities.hasGetinstances     = checkGlobal("getinstances")
    Capabilities.hasGetnilinstances  = checkGlobal("getnilinstances")
    Capabilities.hasGetloadedmodules = checkGlobal("getloadedmodules")
    Capabilities.hasGetgc            = checkGlobal("getgc")
    Capabilities.hasGetreg           = checkGlobal("getreg")

    -- 네트워크·외부 상호작용
    Capabilities.hasHttp = type(game) == "table"
        and type(game.HttpGet) == "function"
    Capabilities.hasSetclipboard = checkGlobal("setclipboard")

    -- queue_on_teleport: main.lua가 이미 후보를 펼쳤다. 여기선 플래그만.
    Capabilities.hasQueueOnTeleport = checkGlobal("queue_on_teleport")
        or checkGlobal("queueonteleport")
        or checkGlobal("queueteleport")

    -- getcustomasset: repvape/aerov4가 로컬 PNG를 rbxasset:// URL로
    -- 바꿀 때 쓴다. 별칭이 많아서 전부 모은다.
    Capabilities.getcustomasset = getGlobal("getcustomasset")
        or getGlobal("getsynasset")
        or getGlobal("getexecutorasset")
        or getGlobal("getasset")
    Capabilities.hasGetcustomasset = Capabilities.getcustomasset ~= nil

    -- GUI 보호 (일부 executor에 있음)
    Capabilities.hasProtectgui = checkGlobal("protectgui")

    -- 스레드 아이덴티티
    Capabilities.hasGetthreadidentity = checkGlobal("getthreadidentity")
        or checkGlobal("getidentity")
    Capabilities.hasSetthreadidentity = checkGlobal("setthreadidentity")
        or checkGlobal("setidentity")

    return Capabilities
end

-- 로드 시 자동 초기화. bootstrap은 이 모듈을 require만 하면 된다.
Capabilities.init()

return Capabilities