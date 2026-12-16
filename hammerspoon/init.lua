require("hs.ipc") -- TEMP: debugging
-- ⌃⌥⌘ instead of fewer modifiers: ⌘ alone collides with app shortcuts (⌘K clear, ⌘L address
-- bar) and ⌃⌥ alone is taken by Rectangle (⌃⌥J/⌃⌥K are its quarter-snaps). Apps sit on the
-- right-hand home row so the left hand can stay on the modifiers. If Caps Lock is ever remapped
-- to a real Hyper key (e.g. with Karabiner), change this to { "ctrl", "alt", "shift", "cmd" }.
local hyper = { "ctrl", "alt", "cmd" }

-- Ghostty where it's installed (it passes clipboard copies back over ssh); Terminal otherwise.
local terminalBundleID = "com.apple.Terminal"
-- pathForBundleID returns "" (truthy in Lua), not nil, for an app that isn't installed.
local ghosttyPath = hs.application.pathForBundleID("com.mitchellh.ghostty")
if ghosttyPath and ghosttyPath ~= "" then
  terminalBundleID = "com.mitchellh.ghostty"
end

local apps = {
  { key = "h", bundleID = "com.jetbrains.rider" },
  { key = "j", bundleID = terminalBundleID },
  { key = "k", bundleID = "com.anthropic.claudefordesktop" },
  { key = "l", bundleID = "com.google.Chrome" },
  { key = ";", bundleID = "md.obsidian" },
  { key = "n", bundleID = "com.spotify.client" },
  { key = "m", bundleID = "com.microsoft.teams2" },
  { key = ",", bundleID = "com.microsoft.Outlook" },
  { key = ".", bundleID = "com.apple.finder" },
}

-- Pressing the shortcut for the app that's already in front hides it, so the same key
-- flips back to whatever you were doing.
local function toggleApp(bundleID)
  local frontmost = hs.application.frontmostApplication()
  if frontmost and frontmost:bundleID() == bundleID then
    frontmost:hide()
  else
    hs.application.launchOrFocusByBundleID(bundleID)
  end
end

for _, app in ipairs(apps) do
  hs.hotkey.bind(hyper, app.key, function()
    toggleApp(app.bundleID)
  end)
end

hs.hotkey.bind(hyper, "r", hs.reload)

local function reloadOnLuaChange(paths)
  for _, path in ipairs(paths) do
    if path:sub(-4) == ".lua" then
      hs.reload()
      return
    end
  end
end

-- init.lua is a symlink into ~/dotfiles, and edits land there, not in hs.configdir: watch the
-- folder the link points to. Global so the watcher isn't garbage-collected.
local configFolder = hs.fs.pathToAbsolute(hs.configdir .. "/init.lua"):match("(.*)/")
configWatcher = hs.pathwatcher.new(configFolder, reloadOnLuaChange):start()

hs.alert.show("Hammerspoon config loaded")
