local MCM = require("darkadapt_mcm")
local SPECS = {
  { key = "Enabled", id = "Enable DarkAdapt", category = "General", kind = 0, default = true, hint = "Master ON/OFF switch for DarkAdapt. Numpad 4 toggles 100% night-vision override (night/dusk/indoors only)." },
  { key = "MaxExposureEV", id = "Max Exposure Boost (EV)", category = "General", kind = 2, default = 0.15, min = 0.01, max = 0.32, step = 0.01, hint = "Maximum luminance gain in full darkness (0.01 to 0.32)." },
  { key = "AdaptMinutes", id = "Full Dark Adapt Time (Minutes)", category = "General", kind = 2, default = 8.0, min = 1.0, max = 30.0, step = 0.5, hint = "Real minutes in darkness to reach full night vision (default 8 min)." },
  { key = "AdaptRateLight", id = "Light Bleed Speed", category = "General", kind = 2, default = 0.30, min = 0.05, max = 0.80, step = 0.05, hint = "How quickly bright lights bleach dark adaptation." },
  { key = "TameDoorwayExposure", id = "Tame Doorway Auto-Exposure", category = "General", kind = 0, default = false, hint = "Optional: speeds up dark-to-bright AutoExposureSpeedUp only (leaves other exposure settings untouched)." },
  { key = "DoorwaySpeedMult", id = "Doorway Speed Multiplier", category = "General", kind = 2, default = 3.0, min = 1.0, max = 6.0, step = 0.5, hint = "Multiplies AutoExposureSpeedUp (3.0 = 1/3 as short white-out when stepping outdoors)." },
  { key = "PurkinjeShift", id = "Purkinje Blue-Green Shift", category = "Realism", kind = 0, default = true, hint = "Applies whisper-faint scotopic blue-silver tint in darkness (Numpad +)." },
  { key = "PurkinjeStrength", id = "Purkinje Strength", category = "Realism", kind = 2, default = 0.6, min = 0.0, max = 3.0, step = 0.1, hint = "Scales the scotopic Purkinje blue-green tint (0.6 = subtle default)." },
  { key = "FactorPDA", id = "PDA / Inventory Glare", category = "Realism", kind = 0, default = true, hint = "Bleaches dark vision when opening your PDA or backpack." },
  { key = "FactorNVG", id = "NVG Suppression", category = "Realism", kind = 0, default = true, hint = "Suppresses natural dark adaptation while NVGs are active." },
  { key = "FactorSleepFastTravel", id = "Sleep and Fast Travel Sync", category = "Realism", kind = 0, default = true, hint = "Syncs adaptation level when time jumps during sleep or fast travel." },
  { key = "FactorMuzzleFlash", id = "Muzzle Flash Bleed", category = "Realism", kind = 0, default = true, hint = "Temporarily impairs night vision when firing weapons in the dark." },
}
local function clamp(x, lo, hi)
  if type(x) ~= "number" then return lo end
  if x < lo then return lo end
  if x > hi then return hi end
  return x
end
local adapter = MCM.new(SPECS)
local lastRev = -1
local cfgPath = "ue4ss/Mods/DarkAdapt/config.ini"
local function writeConfig(v)
  local maxEv = clamp(v.MaxExposureEV, 0.01, 0.32)
  local mins = clamp(v.AdaptMinutes, 1.0, 30.0)
  local lightRate = clamp(v.AdaptRateLight, 0.05, 0.80)
  local purkStr = clamp(v.PurkinjeStrength, 0.0, 3.0)
  local doorMult = clamp(v.DoorwaySpeedMult, 1.0, 6.0)
  local darkRate = 3.0 / (mins * 60.0)
  local f = io.open(cfgPath, "w")
  if not f then return false end
  f:write("Enabled=" .. tostring(v.Enabled) .. "\nPurkinjeShift=" .. tostring(v.PurkinjeShift) .. "\n")
  f:write(string.format("MaxExposureEV=%.4f\nAdaptMinutes=%.1f\nAdaptRateDark=%.6f\nAdaptRateLight=%.3f\nPurkinjeStrength=%.2f\n", maxEv, mins, darkRate, lightRate, purkStr))
  f:write("TameDoorwayExposure=" .. tostring(v.TameDoorwayExposure) .. "\n")
  f:write(string.format("DoorwaySpeedMult=%.2f\n", doorMult))
  f:write("FactorPDA=" .. tostring(v.FactorPDA) .. "\nFactorNVG=" .. tostring(v.FactorNVG) .. "\nFactorSleepFastTravel=" .. tostring(v.FactorSleepFastTravel) .. "\nFactorMuzzleFlash=" .. tostring(v.FactorMuzzleFlash) .. "\n")
  f:close()
  return true
end
LoopAsync(250, function()
  ExecuteInGameThread(function()
    pcall(function()
      adapter:watchMenu()
      if adapter:needsSync() then
        adapter:tick()
        if adapter.loaded and adapter.revision ~= lastRev then
          if writeConfig(adapter.values) then
            lastRev = adapter.revision
          end
        end
      end
    end)
  end)
  return false
end)
