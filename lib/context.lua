--// RepV4 — lib/context.lua
--// Per-module context. Holds shimmed services, connection/destroyer tracking,
--// control registration hooks, and the shared Loading state across forks.

local Context = {}
local MT = {}

function Context.new(shims, parent, key)
    local self = setmetatable({}, MT)

    self._shims      = shims
    self.key         = key or "root"
    self.connections = {}
    self.destroyers  = {}
    self.controls    = {}
    self.Dead        = false

    if parent then
        self._root     = parent._root
        self.getui     = parent.getui
        self.notify    = parent.notify
        self.onControl = parent.onControl
        self.onSave    = parent.onSave
        self.game      = parent.game
    else
        self._root     = self
        self._state    = { Loading = false }
        self.getui     = shims.getui
        self.notify    = function() end
        self.onControl = function() end
        self.onSave    = function() end
        self.game      = nil
    end

    self.players          = shims.cloneref(game:GetService("Players"))
    self.RunService       = shims.cloneref(game:GetService("RunService"))
    self.UserInputService = shims.cloneref(game:GetService("UserInputService"))
    self.HttpService      = shims.cloneref(game:GetService("HttpService"))
    self.workspace        = workspace
    self.localPlayer      = self.players.LocalPlayer

    return self
end

MT.__index = function(self, key)
    if key == "Loading" then
        return self._root._state.Loading
    end
    return MT[key]
end

MT.__newindex = function(self, key, value)
    if key == "Loading" then
        self._root._state.Loading = value
        return
    end
    rawset(self, key, value)
end

function MT:addConn(conn)
    if not conn then return nil end
    table.insert(self.connections, conn)
    return conn
end

function MT:addDestroy(fn)
    if type(fn) ~= "function" then return fn end
    table.insert(self.destroyers, fn)
    return fn
end

function MT:Save()
    self.onSave()
end

function MT:fork(key)
    return Context.new(self._shims, self, key)
end

function MT:Destroy()
    if self.Dead then return end
    self.Dead = true
    for i = #self.destroyers, 1, -1 do
        pcall(self.destroyers[i])
    end
    table.clear(self.destroyers)
    for _, c in ipairs(self.connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(self.connections)
end

function MT:BuildControls(mod, window)
    local controls = {}
    if type(window) ~= "table" then
        self.notify("Invalid window", mod.Name .. ": window is nil")
        return controls
    end
    for _, spec in ipairs(mod.Settings or {}) do
        local kind = spec.Kind
        if not kind then
            self.notify("Invalid widget", mod.Name .. ": missing Kind")
        else
            local fn = window["Create" .. kind]
            if type(fn) ~= "function" then
                self.notify("Unknown widget", mod.Name .. ": " .. tostring(kind))
            else
                local ok, ctrl = pcall(fn, window, spec)
                if ok and ctrl then
                    controls[spec.Name] = ctrl
                    self.onControl(ctrl)
                elseif not ok then
                    self.notify("Widget error", mod.Name .. "/" .. tostring(spec.Name) .. ": " .. tostring(ctrl))
                elseif not ctrl then
                    self.notify("Widget nil", mod.Name .. "/" .. tostring(spec.Name))
                end
            end
        end
    end
    self.controls = controls
    return controls
end

function MT:MakeSettingsProxy(controls)
    local proxy = {}
    function proxy:Get(name)
        local c = controls[name]
        return c and c:Get()
    end
    function proxy:Set(name, v)
        local c = controls[name]
        if c then c:Set(v) end
    end
    function proxy:On(name, fn)
        local c = controls[name]
        if c and c.OnChange then c:OnChange(fn) end
    end
    function proxy:Raw(name)
        return controls[name]
    end
    return proxy
end

return Context