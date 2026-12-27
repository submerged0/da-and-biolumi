-- No hooks into MCM Blueprint functions. Only native restart and construction notifications.
local M={}
local Host=require("darkadapt_host")
function M.new(notify)
    local self={hooks={},failed={}}
    pcall(function()
        NotifyOnNewObject("/ModConfigurationMenu/SG_MCM_Settings.SG_MCM_Settings_C",function()
            notify("load") -- deserialize/create signal; read only later on the game thread
        end)
    end)
    function self:install()
        local path="/Script/Engine.PlayerController:ClientRestart"
        if self.hooks[path]then return end
        local ok,pre,post=pcall(Host.observeRestart,function()notify("load")end)
        if ok and(pre~=nil or post~=nil)then self.hooks[path]={pre,post};self.failed[path]=nil
        else self.failed[path]=true end
    end
    return self
end
return M
