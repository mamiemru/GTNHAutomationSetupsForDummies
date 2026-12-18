-- Local OpenComputers bootstrap. This folder can be installed anywhere.
local component = require("component")
local filesystem = require("filesystem")
local folder, program, mode = ...
assert(folder and program, "Usage: lua start.lua [--check]")

local function download(url)
  if not component.isAvailable("internet") then return nil, "internet component unavailable" end
  local response, reason = component.internet.request(url)
  if not response then return nil, reason or "request failed" end
  local chunks = {}
  for chunk in response do chunks[#chunks + 1] = chunk end
  return table.concat(chunks)
end

local url = "https://raw.githubusercontent.com/mamiemru/GTNHAutomationSetupsForDummies/main/gorge/"
  .. folder .. "/" .. program
local content, reason = download(url)
if content then
  if #content < 100 then
    print("[update] refused empty/invalid main.lua (" .. #content .. " bytes)")
    content = nil
  end
  local syntax, syntaxReason = content and load(content, "main.lua")
  if content and not syntax then
    print("[update] refused invalid main.lua: " .. tostring(syntaxReason))
    content = nil
  end
end
if content then
  local temporary = program .. ".update"
  local file = assert(io.open(temporary, "w"), "cannot write " .. temporary)
  file:write(content)
  file:close()
  local source = assert(io.open(temporary, "r"), "cannot read " .. temporary)
  local updated = source:read("*a")
  source:close()
  local target = assert(io.open(program, "w"), "cannot write " .. program)
  target:write(updated)
  target:close()
  filesystem.remove(temporary)
  print("[update] updated " .. program .. " (" .. #updated .. " bytes)")
else
  print("[update] offline: " .. tostring(reason))
end

local runner = assert(loadfile(program))
local ok, failure
if mode == nil then ok, failure = pcall(runner) else ok, failure = pcall(runner, mode) end
if not ok then print("[update] program failed: " .. tostring(failure)) end
