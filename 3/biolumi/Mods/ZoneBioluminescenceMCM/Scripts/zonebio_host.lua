-- One gameplay instance per game process, shared by the UE4SS and ASI editions.
local M = {}
function M.claim()
    local source=debug.getinfo(1,"S").source:gsub("^@","")
    local directory=assert(source:match("^(.*[/\\])"),"Host script directory unavailable")
    local claim,error=package.loadlib(directory.."improved_autolean_host.dll","claim_autolean_host")
    assert(claim,error)
    return claim(false,true)==true
end
-- Same post-restart lifecycle contract through either host. ASI observes the
-- completed native body; UE4SS uses its regular UFunction subscription API.
function M.observeRestart(callback)
    local post=rawget(_G,"RegisterClientRestartPostHook")
    if type(post)=="function"then return post(callback)end
    return RegisterHook("/Script/Engine.PlayerController:ClientRestart",function()end,callback)
end
return M
