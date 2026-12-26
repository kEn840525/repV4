--!nocheck
-- RepV4 core/errors.lua
-- 런타임 에러 핸들링 유틸리티.
-- repvape/aerov4의 pcall + warn("[repvape]/[aerov4] ...") 패턴을
-- 한 곳으로 모으고, try/safeCall/installGlobalHandler를 제공한다.

local Errors = {}

-- 로거. ctx.log가 있으면 주입된다. 없으면 warn 사용.
local logger = nil
local loggerInitialized = false

local function defaultWarn(fmt, ...)
    local msg = select("#", ...) > 0
        and string.format(fmt, ...)
        or tostring(fmt)
    warn("[RepV4] " .. msg)
end

local function logWarn(fmt, ...)
    if logger and type(logger.warn) == "function" then
        local ok = pcall(logger.warn, fmt, ...)
        if ok then return end
    end
    defaultWarn(fmt, ...)
end

local function logError(fmt, ...)
    if logger and type(logger.error) == "function" then
        local ok = pcall(logger.error, fmt, ...)
        if ok then return end
    end
    defaultWarn("ERROR: " .. string.format(fmt, ...))
end

-- ── 로거 주입 ───────────────────────────────────────────────────
function Errors.setLogger(log)
    if type(log) == "table" then
        logger = log
        loggerInitialized = true
    end
end

-- ── 에러 메시지 변환 ────────────────────────────────────────────
-- pcall이 반환한 err는 string/table/userdata 등 다양하다.
-- 안전하게 문자열로 변환.
local function toErrorString(err)
    if err == nil then
        return "unknown error"
    end
    local ok, str = pcall(tostring, err)
    if ok and type(str) == "string" then
        return str
    end
    return "<unprintable error>"
end

-- ── try ─────────────────────────────────────────────────────────
-- pcall 래퍼. 성공 시 모든 반환값을 그대로 전달.
-- 실패 시 (false, errString, context) 반환.
-- context: string, 에러가 발생한 위치 설명 (선택)
--
-- 사용 예:
--   local ok, result = Errors.try("aimassist.tick", function(ctx)
--       -- ...
--       return 123
--   end, ctx)
--   if ok then print(result) end
--
-- 반환: (true, ...) 또는 (false, errString)
function Errors.try(context, fn, ...)
    if type(context) ~= "string" then
        -- context 생략된 호출: try(fn, ...)
        ...
    end
    if type(fn) ~= "function" then
        return false, "try: fn must be a function"
    end
    local args = { ... }
    local results = table.pack(pcall(fn, table.unpack(args)))
    if results[1] then
        -- 성공: pcall이 넘긴 반환값을 그대로 재구성.
        -- results[1] = true, results[2..n] = 실제 반환값들
        return true, table.unpack(results, 2, results.n)
    end
    local err = toErrorString(results[2])
    logWarn("%s: %s", context, err)
    return false, err
end

-- ── safeCall ────────────────────────────────────────────────────
-- 컨텍스트 없이 fn을 pcall로 감싼다. 에러 시 warn + nil 반환.
-- try와 차이: 에러를 삼키고 첫 번째 반환값만 전달.
function Errors.safeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local args = { ... }
    local results = table.pack(pcall(fn, table.unpack(args)))
    if results[1] then
        return table.unpack(results, 2, results.n)
    end
    local err = toErrorString(results[2])
    logWarn("safeCall: %s", err)
    return nil
end

-- ── tryAsync ────────────────────────────────────────────────────
-- task.spawn으로 fn을 실행하면서 pcall로 감싼다.
-- yield하는 콜백(HTTP 요청 등)을 안전하게 돌린다.
-- task가 없으면 Errors.try로 폴백.
function Errors.tryAsync(context, fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    if not (task and task.spawn) then
        return Errors.try(context, fn, ...)
    end
    local args = { ... }
    local ok, thread = pcall(task.spawn, function()
        Errors.try(context, fn, table.unpack(args))
    end)
    if not ok then
        logWarn("tryAsync spawn failed: %s", toErrorString(thread))
        return nil
    end
    return thread
end

-- ── 전역 에러 핸들러 ────────────────────────────────────────────
-- 스크립트 최상위 레벨 에러를 잡아 로그로 남긴다.
-- repvape/aerov4는 로더 단계에서 이미 에러를 잡으므로
-- RepV4에서는 모듈 로드 이후 발생하는 백그라운드 에러를 잡는 데 쓴다.
-- 기존 핸들러가 있으면 체인으로 남긴다.

local installing = false

function Errors.installGlobalHandler()
    if installing then
        return false
    end
    installing = true
    if type(getgenv) == "function" then
        local env = getgenv()
        if type(env.__repv4_prevErrorHandler) ~= "function" then
            env.__repv4_prevErrorHandler = env.error or error
        end
    end
    installing = false
    -- Roblox 환경에서는 ScriptContext.Error 이벤트가 스크립트 에러를 잡는다.
    -- hookmetamethod는 아니고, Error 이벤트 구독만으로 충분.
    local ok, ScriptContext = pcall(function()
        return game:GetService("ScriptContext")
    end)
    if not ok or not ScriptContext then
        return false
    end
    if Errors._errorConn then
        pcall(function() Errors._errorConn:Disconnect() end)
    end
    local conn = ScriptContext.Error:Connect(function(message, stackTrace, script)
        -- RepV4의 스크립트인 경우만 상세 로그.
        local scriptName = script and script.Name or "unknown"
        if type(message) == "string" and message:find("RepV4") then
            logError("script error in %s: %s", scriptName, message)
        end
    end)
    Errors._errorConn = conn
    return true
end

function Errors.uninstallGlobalHandler()
    if Errors._errorConn then
        pcall(function() Errors._errorConn:Disconnect() end)
        Errors._errorConn = nil
    end
end

-- ── 재시도 ──────────────────────────────────────────────────────
-- fn을 attempts회까지 재시도. delay는 재시도 간 대기 초.
-- fn은 (attempt) 인자를 받는다. 성공 시 (true, ...), 실패 시 (false, err).
function Errors.retry(context, attempts, delay, fn, ...)
    attempts = type(attempts) == "number" and attempts or 3
    delay = type(delay) == "number" and delay or 0.1
    if type(fn) ~= "function" then
        return false, "retry: fn must be a function"
    end
    local args = { ... }
    local lastErr = nil
    for attempt = 1, attempts do
        local results = table.pack(
            pcall(fn, attempt, table.unpack(args)))
        if results[1] then
            return true, table.unpack(results, 2, results.n)
        end
        lastErr = toErrorString(results[2])
        if attempt < attempts then
            if task and task.wait then
                task.wait(delay)
            elseif wait then
                wait(delay)
            end
        end
    end
    logWarn("%s: failed after %d attempts: %s",
        context, attempts, tostring(lastErr))
    return false, lastErr
end

-- ── 진단 ────────────────────────────────────────────────────────

-- 에러 로그를 남기지 않고 pcall 결과만 반환.
function Errors.pcall(fn, ...)
    local args = { ... }
    return pcall(fn, table.unpack(args))
end

-- 마지막 에러 문자열. 디버깅용.
local lastError = nil
function Errors.lastError()
    return lastError
end
function Errors.setLastError(err)
    lastError = toErrorString(err)
end

-- 컨텍스트별 pcall. 결과를 lastError에 기록.
function Errors.tryTracked(context, fn, ...)
    local args = { ... }
    local results = table.pack(pcall(fn, table.unpack(args)))
    if results[1] then
        return true, table.unpack(results, 2, results.n)
    end
    lastError = toErrorString(results[2])
    logWarn("%s: %s", context, lastError)
    return false, lastError
end

return Errors