--!nocheck
-- RepV4 services/http.lua
-- game:HttpGet / game:HttpPost 래퍼. executor별 request 함수가 있으면
-- 헤더·메서드·타임아웃을 지원하는 request 경로를 우선 사용한다.
-- repvape/aerov4의 requestfunc 후보 탐색 패턴을 따른다.

local Http = {}

-- ── executor request 함수 탐색 ──────────────────────────────────
-- repvape: syn.request / http.request / http_request / fluxus.request /
-- getgenv().request / request
local function findRequest()
    local candidates = {
        syn and syn.request,
        http and http.request,
        http_request,
        fluxus and fluxus.request,
        getgenv and getgenv().request,
        request,
    }
    for _, fn in ipairs(candidates) do
        if type(fn) == "function" then
            return fn
        end
    end
    return nil
end

local requestFn = findRequest()

-- game:HttpGet이 존재하는지.
local hasHttpGet = type(game) == "table"
    and type(game.HttpGet) == "function"

-- game:HttpPost이 존재하는지.
local hasHttpPost = type(game) == "table"
    and type(game.HttpPost) == "function"

-- 404 같은 에러 문자열 판별. repvape/aerov4 모두 "404: Not Found"를
-- 에러로 취급한다.
local function isErrorBody(body)
    if type(body) ~= "string" then
        return true
    end
    if body == "" then
        return true
    end
    if body:find("^404:") or body:find("Not Found$") then
        return true
    end
    if body:find("^502:") or body:find("^503:") then
        return true
    end
    return false
end

-- ── GET ─────────────────────────────────────────────────────────

-- url: string
-- options: { headers = { ... }, timeout = number }
-- 반환: body (string) 또는 nil, err
function Http.get(url, options)
    if type(url) ~= "string" or url == "" then
        return nil, "invalid url"
    end
    options = type(options) == "table" and options or {}

    -- request 함수가 있으면 우선 사용 (헤더·타임아웃 지원).
    if requestFn then
        local payload = {
            Url = url,
            Method = "GET",
            Headers = options.headers or {},
        }
        local ok, res = pcall(requestFn, payload)
        if ok and type(res) == "table" then
            if res.Success == false then
                return nil, res.StatusMessage or "request failed"
            end
            local body = res.Body
            if isErrorBody(body) then
                return nil, "error body: " .. tostring(body):sub(1, 120)
            end
            return body
        end
        -- request 실패 시 game:HttpGet으로 폴백.
    end

    if not hasHttpGet then
        return nil, "no HTTP capability"
    end

    local ok, body = pcall(function()
        return game:HttpGet(url, true)
    end)
    if not ok then
        return nil, tostring(body)
    end
    if isErrorBody(body) then
        return nil, "error body: " .. tostring(body):sub(1, 120)
    end
    return body
end

-- ── POST ────────────────────────────────────────────────────────

-- url: string, body: string, options: { headers = { ... } }
-- 반환: body (string) 또는 nil, err
function Http.post(url, body, options)
    if type(url) ~= "string" or url == "" then
        return nil, "invalid url"
    end
    options = type(options) == "table" and options or {}

    if requestFn then
        local payload = {
            Url = url,
            Method = "POST",
            Headers = options.headers or {},
            Body = body or "",
        }
        local ok, res = pcall(requestFn, payload)
        if ok and type(res) == "table" then
            if res.Success == false then
                return nil, res.StatusMessage or "request failed"
            end
            local resBody = res.Body
            if isErrorBody(resBody) then
                return nil, "error body: " .. tostring(resBody):sub(1, 120)
            end
            return resBody
        end
    end

    if not hasHttpPost then
        return nil, "no HTTP POST capability"
    end

    local ok, res = pcall(function()
        return game:HttpPost(url, body or "", true)
    end)
    if not ok then
        return nil, tostring(res)
    end
    if isErrorBody(res) then
        return nil, "error body: " .. tostring(res):sub(1, 120)
    end
    return res
end

-- ── JSON ────────────────────────────────────────────────────────
local HttpService = game:GetService("HttpService")

-- GET 후 JSON 디코드. 실패 시 nil, err.
function Http.getJSON(url, options)
    local body, err = Http.get(url, options)
    if not body then
        return nil, err
    end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, body)
    if not ok or type(data) ~= "table" then
        return nil, "json decode failed"
    end
    return data
end

-- POST JSON. data를 JSON 인코드해 보낸 뒤 응답 JSON을 디코드.
function Http.postJSON(url, data, options)
    if type(data) ~= "table" then
        return nil, "data must be a table"
    end
    local ok, encoded = pcall(HttpService.JSONEncode, HttpService, data)
    if not ok or type(encoded) ~= "string" then
        return nil, "json encode failed"
    end
    local opts = type(options) == "table" and options or {}
    opts.headers = opts.headers or {}
    opts.headers["Content-Type"] = "application/json"
    local body, err = Http.post(url, encoded, opts)
    if not body then
        return nil, err
    end
    local okDec, decoded = pcall(HttpService.JSONDecode, HttpService, body)
    if not okDec or type(decoded) ~= "table" then
        return nil, "json decode failed"
    end
    return decoded
end

-- ── 진단 ────────────────────────────────────────────────────────

-- 현재 백엔드: "request" 또는 "game" 또는 "none".
function Http.backend()
    if requestFn then
        return "request"
    end
    if hasHttpGet or hasHttpPost then
        return "game"
    end
    return "none"
end

return Http