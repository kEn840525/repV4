-- RepV4 loader.lua
-- Entry point. Fetches init.lua from kEn840525/repV4 and hands off.
-- Only init.lua is fetched here; init.lua resolves every other file
-- by commit SHA, so src/ changes apply immediately.

local BASE = "https://raw.githubusercontent.com/kEn840525/repV4/main"

local src = game:HttpGet(BASE .. "/init.lua", true)
if not src or src == "" then
    error("[RepV4] loader: init.lua is empty or fetch failed")
end

return loadstring(src, "init")(...)