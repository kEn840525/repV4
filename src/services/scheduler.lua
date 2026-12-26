--!nocheck
-- RepV4 services/scheduler.lua
-- after / every / defer / cancel.
-- repvape/aerov4는 task.spawn / task.delay를 직접 쓰고, 없는 executor는
-- spawn/delay로 떨어진다. 이 서비스는 그 분기를 한 곳으로 모으고,
-- task 라이브러리가 전혀 없는 executor를 위한 coroutine fallback을 둔다.

local Scheduler = {}

-- ── executor fallback ───────────────────────────────────────────
local taskSpawn = (task and task.spawn) or spawn
local taskDelay = (task and task.delay) or delay
local taskDefer = (task and task.defer) or taskDelay
local taskWait  = (task and task.wait)  or wait
local taskCancel = task and task.cancel or nil

-- task 라이브러리가 없는 executor: coroutine 기반 fallback.
local function spawnFallback(fn)
    local co = coroutine.create(fn)
    local ok, err = coroutine.resume(co)
    if not ok then
        warn("[RepV4] scheduler: " .. tostring(err))
    end
    return co
end

local function delayFallback(seconds, fn)
    return taskDelay(seconds, fn)
end

-- ── 내부 상태 ───────────────────────────────────────────────────
-- id -> { thread = <thread>, cancelled = bool }
local jobs = {}
local nextId = 0

local function newId()
    nextId = nextId + 1
    return nextId
end

-- 스레드 취소. task.cancel이 있으면 그것, 없으면 cancelled 플래그.
local function killJob(id)
    local job = jobs[id]
    if not job then
        return false
    end
    job.cancelled = true
    if job.thread and taskCancel then
        pcall(taskCancel, job.thread)
    end
    jobs[id] = nil
    return true
end

-- ── 공개 API ────────────────────────────────────────────────────

-- delay초 후에 fn(args...)을 한 번 실행. 반환: job id.
function Scheduler.after(delay, fn, ...)
    if type(delay) ~= "number" or delay < 0 then
        delay = 0
    end
    if type(fn) ~= "function" then
        return nil
    end
    local args = { ... }
    local id = newId()
    local job = { cancelled = false }
    jobs[id] = job

    local function runner()
        if job.cancelled then
            return
        end
        jobs[id] = nil
        local ok, err = pcall(fn, table.unpack(args))
        if not ok then
            warn("[RepV4] scheduler.after: " .. tostring(err))
        end
    end

    -- task.delay가 있으면 스레드 핸들을 job.thread에 저장.
    local ok, thread = pcall(taskDelay, delay, runner)
    if ok and thread then
        job.thread = thread
    else
        -- fallback: delay가 없거나 실패하면 spawn으로 대체.
        local spawnOk, spawned = pcall(taskSpawn, runner)
        if spawnOk then
            job.thread = spawned
        end
    end
    return id
end

-- interval초마다 fn(args...)을 반복 실행. 반환: job id.
-- 콜백 에러가 나도 루프는 계속 돈다.
function Scheduler.every(interval, fn, ...)
    if type(interval) ~= "number" or interval <= 0 then
        interval = 0.1
    end
    if type(fn) ~= "function" then
        return nil
    end
    local args = { ... }
    local id = newId()
    local job = { cancelled = false }
    jobs[id] = job

    local function loop()
        while not job.cancelled do
            local ok, err = pcall(fn, table.unpack(args))
            if not ok then
                warn("[RepV4] scheduler.every: " .. tostring(err))
            end
            if job.cancelled then
                break
            end
            -- task.wait가 있으면 yield, 없으면 busy-wait.
            if taskWait then
                taskWait(interval)
            else
                local start = os.clock()
                while os.clock() - start < interval and not job.cancelled do
                end
            end
        end
        jobs[id] = nil
    end

    local ok, thread = pcall(taskSpawn, loop)
    if ok and thread then
        job.thread = thread
    else
        -- spawn도 없으면 coroutine fallback.
        job.thread = spawnFallback(loop)
    end
    return id
end

-- 다음 프레임에 fn(args...)을 실행. 반환: job id.
function Scheduler.defer(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local args = { ... }
    local id = newId()
    local job = { cancelled = false }
    jobs[id] = job

    local function runner()
        if job.cancelled then
            return
        end
        jobs[id] = nil
        local ok, err = pcall(fn, table.unpack(args))
        if not ok then
            warn("[RepV4] scheduler.defer: " .. tostring(err))
        end
    end

    local ok, thread = pcall(taskDefer, runner)
    if ok and thread then
        job.thread = thread
    else
        local spawnOk, spawned = pcall(taskSpawn, runner)
        if spawnOk then
            job.thread = spawned
        end
    end
    return id
end

-- 작업 취소. 반환: 취소 성공 여부.
function Scheduler.cancel(id)
    if id == nil then
        return false
    end
    return killJob(id)
end

-- 모든 작업 취소. 언인젝트/리로드 시 사용.
function Scheduler.cancelAll()
    for id in pairs(jobs) do
        killJob(id)
    end
    jobs = {}
end

-- 현재 살아있는 작업 수 (테스트/진단용).
function Scheduler.count()
    local n = 0
    for _ in pairs(jobs) do
        n = n + 1
    end
    return n
end

return Scheduler