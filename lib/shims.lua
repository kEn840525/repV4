--// RepV4 — lib/shims.lua
--// Executor compatibility layer. Every external function the rest of the project
--// touches goes through this table. No other file calls executor globals directly.

local Shims = {}

--// getgenv / shared
Shims.genv = (type(getgenv) == "function" and getgenv()) or shared

--// cloneref
Shims.cloneref = cloneref or function(v) return v end

--// file system
Shims.readfile   = readfile   or function() return "" end
Shims.writefile  = writefile  or function() end
Shims.isfile     = isfile     or function() return false end
Shims.isfolder   = isfolder   or function() return false end
Shims.makefolder = makefolder or function() end
Shims.listfiles  = listfiles  or function() return {} end
Shims.delfile    = delfile    or function() end

--// newcclosure (identity wrapper)
Shims.newcclosure = newcclosure or function(fn)
    return function(...) return fn(...) end
end

--// setthreadidentity
Shims.setidentity = setthreadidentity or function() end

--// gethui → protectgui → CoreGui → PlayerGui
--// Each step is validated before moving on so a nil-returning stage does not
--// skip the later stages.
local function resolveUi()
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and hui then return hui end
    end
    if type(syn) == "table" and syn.protect_gui then
        return game:GetService("CoreGui")
    end
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok and cg then return cg end
    return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
end

Shims.getui = resolveUi

--// queue_on_teleport aliases
Shims.queue_on_teleport = queue_on_teleport
    or queueonteleport
    or queueteleport
    or function() end

--// custom asset (fonts, images)
Shims.getcustomasset = getcustomasset
    or getsynasset
    or function() return "" end

--// isfilelike: exists and non-empty
function Shims.isfilelike(path)
    if not Shims.isfile(path) then return false end
    local ok, data = pcall(Shims.readfile, path)
    return ok and type(data) == "string" and data ~= ""
end

return Shims