-- OpenComputers bootstrap: update code from the repository main branch, then run it.
local component = require("component")
local computer = require("computer")
local filesystem = require("filesystem")

local folder, program, mode = ...
assert(folder and program, "Usage: lua ../bootstrap.lua <folder> <program>")

local function log(message)
  print("[update] " .. message)
end

local function download(url)
  if not component.isAvailable("internet") then return nil, "internet component unavailable" end
  local internet = component.internet
  local response, reason = internet.request(url)
  if not response then return nil, reason or "request failed" end
  local chunks = {}
  for chunk in response do chunks[#chunks + 1] = chunk end
  return table.concat(chunks)
end

local function updateFile(path)
  local url = "https://raw.githubusercontent.com/mamiemru/GTNHAutomationSetupsForDummies/main/gorge/"
    .. folder .. "/" .. path
  local content, reason = download(url)
  if not content then
    log("offline: " .. tostring(reason))
    return false
  end
  if #content < 100 then
    log("refused empty/invalid " .. path)
    return false
  end
  local syntax, syntaxReason = load(content, path)
  if not syntax then
    log("refused invalid " .. path .. ": " .. tostring(syntaxReason))
    return false
  end
  local temporary = path .. ".update"
  local file, openReason = io.open(temporary, "w")
  if not file then
    log("cannot write " .. temporary .. ": " .. tostring(openReason))
    return false
  end
  file:write(content)
  file:close()
  filesystem.remove(path)
  local ok, renameReason = filesystem.rename(temporary, path)
  if not ok then
    filesystem.remove(temporary)
    log("cannot install " .. path .. ": " .. tostring(renameReason))
    return false
  end
  log("updated " .. path)
  return true
end

updateFile(program)
local ok, reason = pcall(assert(loadfile(program)), mode)
if not ok then
  print("[update] program failed: " .. tostring(reason))
end
if computer and computer.beep then computer.beep(0.05) end
