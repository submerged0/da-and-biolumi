-- ZoneBioluminescence 3.0.0 MCM2.x adapter; preserves saved choices.
-- All reflection is called by main.lua on the game thread.
-- MCM-EDIT-SAFE: do not inspect/migrate settings arrays while the menu is open.
local Events=require("zonebio_mcm_events")
local MOD = "ZoneBioluminescence"
local CLASS = "/ModConfigurationMenu/BP_MCM_Manager.BP_MCM_Manager_C"
local FIELDS = {
    header = "ModHeaderTexture_42_C01538A843C60BE6C47FADBFB6BB34F1",
    categoryHeader = "CategoryHeaderTexture_43_30703B2641BF6F0194D7BFA044B78A7B",
    mod = "ModID_19_16F2EB904B3610C78A68FE94C1064C9B",
    id = "SettingID_20_5CDB958A4AF1113D73FA76BF15153E78",
    kind = "SettingType_23_629A87B04F265CA7EDD1F4AB00AAEE7B",
    boolean = "BoolValue_18_561E7B474E51CDC6C657A89251AA5995",
    number = "FloatValue_16_E0EA58D748E2B9B186FCED891767F185",
    category = "Category_22_574B9CD64DB2C582A76FF0B3931B7C75",
    hint = "SettingHoverText_49_D70C549A49F21031F72C20A2897412B5",
}
local VEC = {X = 0, Y = 0, Z = 0}
local ROT = {Pitch = 0, Yaw = 0, Roll = 0}
local TRANSFORM = {
    Rotation = {X = 0, Y = 0, Z = 0, W = 1},
    Translation = {X = 0, Y = 0, Z = 0},
    Scale3D = {X = 1, Y = 1, Z = 1},
}

local function valid(object)
    local ok, result = pcall(function() return object ~= nil and object:IsValid() end)
    return ok and result == true
end

-- Native per-mod MCM textures; only this mod's row metadata is changed.
local THEME_PATHS = {
    header = "/ModConfigurationMenu/Widgets/UITextures/MCM_DefaultModHeader.MCM_DefaultModHeader",
    category = "/ModConfigurationMenu/Widgets/UITextures/MCM_CatHeader02.MCM_CatHeader02",
}
local themeCache = {}
local function themedTexture(which)
    if valid(themeCache[which]) then return themeCache[which] end
    local ok, texture = pcall(StaticFindObject, THEME_PATHS[which])
    if ok and valid(texture) then
        themeCache[which] = texture
        return texture
    end
    themeCache[which] = nil
    return nil
end

local function text(value)
    if type(value) == "string" then return value end
    if value == nil then return "" end
    return value:ToString()
end

local function finite(value)
    return type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
end

local function realManager(object)
    if not valid(object) then return false end
    return not object:GetFullName():find("Default__", 1, true)
end

local function menuClosed(object)
    -- Verified primitive bool in BP_MCM_Manager, not a settings-array read.
    local visible = object["UI Visible?"]
    if type(visible) ~= "boolean" then error("Unsupported MCM menu visibility flag") end
    return not visible
end

local function registerSetting(object, spec, defaults, fallback)
    local initial = spec.default
    if not defaults and fallback and fallback[spec.key] ~= nil then initial = fallback[spec.key] end
    local method = defaults and object.RegisterDefaultModSetting or object.RegisterModSetting
    method(object, MOD, spec.id, spec.hint, themedTexture("header"), "ZoneBioluminescence", spec.category, themedTexture("category"),
        spec.kind, spec.kind == 0 and initial or false,
        0, spec.kind == 2 and initial or 0, spec.step or 0.05,
        "", TRANSFORM, VEC, ROT, {}, 0, "", "")
end

local function collectRows(object, arrayName, byID)
    local array = object[arrayName]
    local count = array:GetArrayNum()
    if count < 0 or count > 4096 then error("Unsupported MCM settings array") end
    local rows, indices = {}, {}
    -- Do not read index 0 or Num+1: UE4SS out-of-bounds access can grow arrays.
    for index = 1, count do
        local row = array[index]
        if text(row[FIELDS.mod]) == MOD then
            local id = text(row[FIELDS.id])
            local spec = byID[id]
            if spec then
                id = spec.id -- Exact current IDs only.
                if rows[id] then error("Duplicate current MCM setting: " .. id) end
                if tonumber(row[FIELDS.kind]) ~= spec.kind then
                    error("Unsupported MCM control type: " .. id)
                end
                rows[id], indices[id] = row, index
            end
        end
    end
    return rows, indices, count
end


-- Keep exact-name rows; mark obsolete rows inactive without deleting save data.
-- Never rebuild Unreal setting structs or translate old setting values.
local RETIRED_MOD = "__ZoneBioluminescenceRetired"
local OBSOLETE_MODS = {}
local function retireObsoleteRows(self, object)
    local plan = {}
    for _, arrayName in ipairs({"AllSettings", "DefaultSettings", "PendingSettings"}) do
        local array = object[arrayName]
        local count = array:GetArrayNum()
        if count < 0 or count > 4096 then error("Unsupported MCM settings array") end
        local winners = {}
        for index = 1, count do
            local row = array[index]
            local mod, id = text(row[FIELDS.mod]), text(row[FIELDS.id])
            if mod == MOD or OBSOLETE_MODS[mod] then
                local entry = {array = arrayName, index = index, count = count, mod = mod, id = id}
                local spec = mod==MOD and self.byID[id] or nil
                if spec then
                    if tonumber(row[FIELDS.kind]) ~= spec.kind then
                        error("Unsupported MCM control type: " .. id)
                    end
                    local previous = winners[spec.id]
                    if not previous then
                        winners[spec.id] = entry
                    else
                        entry.retire = true
                    end
                else
                    entry.retire = true
                end
                plan[#plan + 1] = entry
            end
        end
    end
    -- Validate every source before retiring obsolete rows.
    for _, entry in ipairs(plan) do
        local array = object[entry.array]
        if array:GetArrayNum() ~= entry.count then error("MCM array changed during retirement") end
        local row = array[entry.index]
        if text(row[FIELDS.mod]) ~= entry.mod or text(row[FIELDS.id]) ~= entry.id then
            error("MCM row changed during retirement")
        end
    end
    for _, entry in ipairs(plan) do
        local row = object[entry.array][entry.index]
        if entry.retire then
            row[FIELDS.mod] = RETIRED_MOD
        end
    end

end

-- Reorder only this mod's visible rows, preserving exact-name saved scalars.
-- Renamed/old fields are not mapped or copied into new settings.
local function prepareModeOrder(self,object)
    if self.orderValues then return self.orderValues end
    local saved,sequence={},{}
    local all=object.AllSettings;local count=all:GetArrayNum()
    if count<0 or count>4096 then error("Unsupported MCM settings array") end
    for index=1,count do
        local row=all[index]
        if text(row[FIELDS.mod])==MOD then
            local id=text(row[FIELDS.id]);sequence[#sequence+1]=id
            local spec=self.byID[id]
            if spec and saved[id]==nil then
                local kind=tonumber(row[FIELDS.kind])
                if kind~=spec.kind then error("Unsupported saved MCM control type: "..id) end
                local value=row[kind==0 and FIELDS.boolean or FIELDS.number]
                if not ((kind==0 and type(value)=="boolean") or (kind==2 and type(value)=="number")) then
                    error("Unreadable saved MCM value: "..id)
                end
                saved[id]=value
            end
        end
    end
    local ordered=#sequence==#self.specs
    if ordered then for i,spec in ipairs(self.specs)do if sequence[i]~=spec.id then ordered=false;break end end end
    if ordered then return self.fallback end
    local initial={}
    for _,spec in ipairs(self.specs)do
        local value=saved[spec.id]
        if value==nil then value=self.fallback[spec.key] end
        initial[spec.key]=value
    end
    local plan={}
    for _,name in ipairs({"AllSettings","DefaultSettings","PendingSettings"})do
        local array=object[name];local size=array:GetArrayNum()
        if size<0 or size>4096 then error("Unsupported MCM settings array")end
        for index=1,size do
            local row=array[index];local mod,id=text(row[FIELDS.mod]),text(row[FIELDS.id])
            if mod==MOD or OBSOLETE_MODS[mod]then plan[#plan+1]={array=name,index=index,count=size,mod=mod,id=id}end
        end
    end
    for _,entry in ipairs(plan)do
        local array=object[entry.array]
        if array:GetArrayNum()~=entry.count then error("MCM array changed before ordering")end
        local row=array[entry.index]
        if text(row[FIELDS.mod])~=entry.mod or text(row[FIELDS.id])~=entry.id then error("MCM row changed before ordering")end
    end
    self.orderValues=initial;self.values=initial
    for _,entry in ipairs(plan)do object[entry.array][entry.index][FIELDS.mod]=RETIRED_MOD end
    return initial
end

local function updateMetadata(rows, specs, resetDefaults)
    local header, category = themedTexture("header"), themedTexture("category")
    for _, spec in ipairs(specs) do
        local row = rows[spec.id]
        if row then
            if resetDefaults then
                local field = spec.kind == 0 and FIELDS.boolean or FIELDS.number
                if row[field] ~= spec.default then row[field] = spec.default end
            end
            -- Header textures also migrate existing saved/default/pending rows.
            for _, pair in ipairs({{FIELDS.header, header}, {FIELDS.categoryHeader, category}}) do
                local field, texture = pair[1], pair[2]
                if valid(texture) then
                    local current = row[field]
                    if not valid(current) or current:GetAddress() ~= texture:GetAddress() then
                        row[field] = texture
                    end
                end
            end
            -- Rename the existing row; never create another copy of a legacy entry.
            -- Committed values stay intact; requested reset defaults were updated above.
            for field, value in pairs({[FIELDS.id] = spec.id,
                [FIELDS.category] = spec.category, [FIELDS.hint] = spec.hint}) do
                if text(row[field]) ~= value then row[field] = value end
            end
        end
    end
end

local function refreshMetadataAfterRegistration(self, object)
    -- Inspect all three arrays before changing metadata, including pending edits.
    local rows, indices, count = collectRows(object, "AllSettings", self.byID)
    local defaults = collectRows(object, "DefaultSettings", self.byID)
    local pending = collectRows(object, "PendingSettings", self.byID)
    updateMetadata(rows, self.specs)
    updateMetadata(defaults, self.specs, true)
    updateMetadata(pending, self.specs)
    self.indices, self.count = indices, count
    return rows
end

local function ensureSettings(self, object)
    local initial = prepareModeOrder(self, object)
    retireObsoleteRows(self, object)
    local rows = collectRows(object, "AllSettings", self.byID)
    local defaults = collectRows(object, "DefaultSettings", self.byID)
    for _, spec in ipairs(self.specs) do
        if not defaults[spec.id] then registerSetting(object, spec, true) end
        if not rows[spec.id] then registerSetting(object, spec, false, initial) end
    end
    -- Keep committed choices; reset defaults use the currently requested preset.
    object:AddUniqueModID(MOD)
    self.themeReady = themedTexture("header") ~= nil and themedTexture("category") ~= nil
    -- Rows were migrated above. Re-read after registration to validate/cache
    -- new entries without repeating migration of all three arrays.
    local result = refreshMetadataAfterRegistration(self, object)
    self.orderValues = nil
    return result
end

local function refreshMetadata(self, object)
    -- Also repairs old row order after a save load or confirmed menu edits.
    return ensureSettings(self, object)
end

local function currentRows(self)
    -- Routine synchronization is read-only. Migrate only at registration,
    -- after menu close, or when replaced rows invalidate the index cache.
    local array = self.manager.AllSettings
    local count = array:GetArrayNum()
    if count < 0 or count > 4096 then error("Unsupported MCM settings array") end
    local rows, cacheValid = {}, self.indices ~= nil and self.count == count
    if cacheValid then
        for _, spec in ipairs(self.specs) do
            local index = self.indices[spec.id]
            if not index or index < 1 or index > count then cacheValid = false; break end
            local row = array[index]
            if text(row[FIELDS.mod]) ~= MOD or text(row[FIELDS.id]) ~= spec.id
                or tonumber(row[FIELDS.kind]) ~= spec.kind then
                cacheValid = false; break
            end
            rows[spec.id] = row
        end
    end
    if not cacheValid then
        rows = refreshMetadata(self, self.manager)
        local missing = false
        for _, spec in ipairs(self.specs) do
            if not rows[spec.id] then missing = true; break end
        end
        if missing then
            -- A loaded save can replace AllSettings after initial registration.
            rows = ensureSettings(self, self.manager)
        end
    end
    if not self.themeReady and themedTexture("header") and themedTexture("category") then
        -- Textures can finish loading after settings registration. Migrate all
        -- three arrays once at that point, so a pending edit cannot restore white.
        rows = refreshMetadata(self, self.manager)
        self.themeReady = true
    end
    return rows
end

local function adoptValues(self)
    local rows = currentRows(self)
    local values = {}
    for _, spec in ipairs(self.specs) do
        local row = rows[spec.id]
        if not row then error("Missing MCM setting: " .. spec.id) end
        local value = row[spec.kind == 0 and FIELDS.boolean or FIELDS.number]
        if (spec.kind==0 and type(value)=="boolean") or (spec.kind==2 and type(value)=="number") then
            values[spec.key]=value -- Preserve the saved scalar; Modes.resolve guards execution.
        else
            error("Unreadable committed MCM value: "..spec.id)
        end
    end
    local changed=not self.loaded
    for _,spec in ipairs(self.specs)do
        local a,b=self.values[spec.key],values[spec.key]
        if a~=b and not(type(a)=="number"and type(b)=="number"and a~=a and b~=b)then changed=true end
    end
    if changed then self.values=values;self.revision=self.revision+1 end
    self.loaded=true
end

local M = {}
function M.new(specs, fallback)
    local self = {specs = specs, values = {}, fallback = {}, byID = {},
        observed = {}, searches = 0, nextSearch = 0,revision=0,pending=true,
        settleRemaining=16,retries=6}
    for _, spec in ipairs(specs) do
        self.byID[spec.id] = spec
        local initial = fallback and fallback[spec.key]
        if initial == nil then initial = spec.default end
        self.fallback[spec.key], self.values[spec.key] = initial, initial
    end
    function self:request(kind)
        if self.synchronizing then return end
        self.pending=true;self.retries=6;self.reason=kind
        if kind=="load"or kind=="player"then
            self.settleRemaining=16;self.loaded=false;self.closedSamples=0;self.hooksAttempted=false
        end
    end
    self.events=Events.new(function(kind)self:request(kind)end)
    pcall(function()
        NotifyOnNewObject(CLASS,function(object)
            self.observed[#self.observed+1]={object=object,after=os.time()+1}
            self:request("load")
        end)
    end)
    function self:watchMenu()
        -- This is a dynamic visibility/lifetime signal, not a settings-array read.
        -- A scalar watch avoids modifying/intercepting the MCM Blueprint execution path.
        if not self.manager or not self.ready then return end
        if not valid(self.manager)then self:request("load");return end
        local visible=not menuClosed(self.manager)
        if self.visibility~=visible then
            self.visibility=visible;self:request("menu")
            if visible then self.closedSamples=0 end
        end
    end
    function self:needsSync()
        return self.pending or #self.observed>0 or self.settleRemaining>0
    end
    local function synchronize()
        local now=os.time();local candidate
        for index=#self.observed,1,-1 do
            local entry=self.observed[index]
            if now>=entry.after then
                table.remove(self.observed,index)
                if not candidate and realManager(entry.object)then candidate=entry.object end
            end
        end
        if candidate then
            self.orderValues=nil;self.manager=candidate;self.managerName=candidate:GetFullName()
            self.ready,self.closedSamples,self.loaded=false,0,false
            self.indices=nil;self.settleRemaining=16
        end
        if self.settleRemaining>0 then self.settleRemaining=self.settleRemaining-1 end
        if not valid(self.manager)then
            self.orderValues=nil;self.manager,self.indices=nil,nil
            self.ready,self.closedSamples,self.loaded=false,0,false
            if self.searches>=3 or now<self.nextSearch then self.pending=false;return end
            self.searches,self.nextSearch=self.searches+1,now+2
            local class=StaticFindObject(CLASS)
            if not valid(class)then self.pending=false;return end
            for _,object in ipairs(FindAllOf("BP_MCM_Manager_C")or{})do
                if realManager(object)then self.manager,self.managerName=object,object:GetFullName();break end
            end
            if not self.manager then self.pending=false;return end
        end
        if not self.hooksAttempted then self.events:install();self.hooksAttempted=true end
        if self.manager:GetFullName()~=self.managerName then
            self.orderValues=nil;self.manager,self.indices=nil,nil;self.ready,self.closedSamples=false,0
            self.pending=false;return
        end
        local visible=not menuClosed(self.manager)
        self.visibility=visible
        if visible then
            self.closedSamples=0;self.pending=false;self.waitingMenu=true
            return -- do not retain/edit/read Unreal setting row views while controls are open
        end
        self.closedSamples=(self.closedSamples or 0)+1
        if self.closedSamples<2 then self.pending=true;return end
        if not self.ready then
            ensureSettings(self,self.manager);self.ready=true
        end
        -- currentRows validates/rebuilds only when an event or bounded load settle requests it.
        adoptValues(self)
        self.waitingMenu=false;self.pending=false;self.lastReason=self.reason;self.reason=nil
    end
    function self:tick()
        if not self:needsSync()then return end
        self.synchronizing=true
        local ok,message=pcall(synchronize)
        self.synchronizing=false
        if not ok then
            self.retries=self.retries-1
            self.pending=self.retries>0
            if not self.pending then self.settleRemaining=0 end
            error(message)
        end
    end
    return self
end
return M






