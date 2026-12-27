local MCM = require("zonebio_mcm")
local SPECS = {
  { key = "Enabled", id = "Enable Zone Bioluminescence", category = "General", kind = 0, default = true, hint = "Enable Alien Zone bioluminescence across all regions." },
  { key = "CoveragePct", id = "Bioluminescent Coverage % (0-100)", category = "General", kind = 2, default = 15.0, min = 0.0, max = 100.0, step = 1.0, hint = "Percentage of eligible trees, stumps, logs, and mushrooms that glow (0% to 100%)." },
  { key = "GlowIntensity", id = "Bioluminescent Brightness", category = "General", kind = 2, default = 3.2, min = 0.0, max = 10.0, step = 0.2, hint = "HDR emissive brightness for Lumen bounce and long-range visibility." },
  { key = "TreeFungi", id = "Tree Trunk Bioluminescence", category = "Flora", kind = 0, default = true, hint = "Enable bioluminescent glow on eligible tree trunks." },
  { key = "FoxfireLogs", id = "Foxfire Stumps and Logs", category = "Flora", kind = 0, default = true, hint = "Enable cyan-emerald foxfire glow on rotting stumps and logs." },
  { key = "Fireflies", id = "Night Firefly Swarms", category = "Flora", kind = 0, default = true, hint = "Enable bioluminescent firefly swarms at night." },
  { key = "DaytimeVisible", id = "Allow Faint Daytime Glow", category = "General", kind = 0, default = false, hint = "Keep a subtle bioluminescent shimmer during daylight hours." },
}
local function clamp(x, lo, hi)
  if type(x) ~= "number" then return lo end
  if x < lo then return lo end
  if x > hi then return hi end
  return x
end
local adapter = MCM.new(SPECS)
local lastRev = -1
local cfgPath = "ue4ss/Mods/ZoneBioluminescence/config.ini"
local function writeConfig(v)
  local cov = clamp(v.CoveragePct, 0.0, 100.0)
  local inten = clamp(v.GlowIntensity, 0.0, 10.0)
  local f = io.open(cfgPath, "w")
  if not f then return false end
  f:write("Enabled=" .. tostring(v.Enabled) .. "\nDaytimeVisible=" .. tostring(v.DaytimeVisible) .. "\n")
  f:write(string.format("CoveragePct=%.1f\nGlowIntensity=%.2f\n", cov, inten))
  f:write("TreeFungi=" .. tostring(v.TreeFungi) .. "\nFoxfireLogs=" .. tostring(v.FoxfireLogs) .. "\nFireflies=" .. tostring(v.Fireflies) .. "\n")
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
