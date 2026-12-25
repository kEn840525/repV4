--// RepV4 — lib/shims.lua
--// Executor compatibility layer. Every external function the rest of the project
--// touches goes through this table. No other file calls executor globals directly.

local Shims = {}

--// getgenv / shared
Shims.genv = (type(getgenv) == "function" and getgenv()) or shared

--// cloneref
Shims.cloneref = cloneref or function(v) return v end

--// file system
--// hasFS = false means writes are discarded; the save layer must check it.
local synTbl = type(syn) == "table" and syn or nil

Shims.hasFS = (type(readfile) == "function" or (synTbl and type(synTbl.readfile) == "function"))
    and (type(writefile) == "function" or (synTbl and type(synTbl.writefile) == "function"))
    and (type(isfile) == "function" or (synTbl and type(synTbl.isfile) == "function"))
    and (type(isfolder) == "function" or (synTbl and type(synTbl.isfolder) == "function"))
    and (type(makefolder) == "function" or (synTbl and type(synTbl.makefolder) == "function"))

Shims.readfile   = readfile   or (synTbl and synTbl.readfile)   or function() return "" end
Shims.writefile  = writefile  or (synTbl and synTbl.writefile)  or function() end
Shims.isfile     = isfile     or (synTbl and synTbl.isfile)     or function() return false end
Shims.isfolder   = isfolder   or (synTbl and synTbl.isfolder)   or function() return false end
Shims.makefolder = makefolder or (synTbl and synTbl.makefolder) or function() end
Shims.listfiles  = listfiles  or (synTbl and synTbl.listfiles)  or function() return {} end
Shims.delfile    = delfile    or (synTbl and synTbl.delfile)    or function() end

--// newcclosure (identity wrapper)
Shims.newcclosure = newcclosure or function(fn)
    return function(...) return fn(...) end
end

--// setthreadidentity
Shims.setidentity = setthreadidentity
    or setidentity
    or setthreadcontext
    or (synTbl and synTbl.set_thread_identity)
    or function() end

--// must be called on a ScreenGui before it is parented
Shims.protectgui = (synTbl and synTbl.protect_gui)
    or protectgui
    or function() end

local function service(name)
    return Shims.cloneref(game:GetService(name))
end

--// GetService succeeds even when parenting is denied, so probe the parent itself
local function canParent(target)
    return (pcall(function()
        local probe = Instance.new("Folder")
        probe.Parent = target
        probe:Destroy()
    end))
end

--// gethui → CoreGui → PlayerGui
local function resolveUi()
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and typeof(hui) == "Instance" and canParent(hui) then return hui end
    end

    local ok, coreGui = pcall(service, "CoreGui")
    if ok and coreGui and canParent(coreGui) then return coreGui end

    local players = service("Players")
    local player = players.LocalPlayer
    if not player then
        local start = os.clock()
        while not player and os.clock() - start < 15 do
            task.wait(0.05)
            player = players.LocalPlayer
        end
    end
    assert(player, "RepV4: LocalPlayer never loaded")

    local playerGui = player:WaitForChild("PlayerGui", 10)
    assert(playerGui, "RepV4: no UI parent available")
    return playerGui
end

Shims.getui = resolveUi

--// queue_on_teleport aliases
Shims.queue_on_teleport = queue_on_teleport
    or queueonteleport
    or queueteleport
    or (synTbl and synTbl.queue_on_teleport)
    or (type(fluxus) == "table" and fluxus.queue_on_teleport)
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