-- From qgp: lua tests/run.lua
-- LuaJ 3.x: java -cp <existing-luaj-jse.jar> lua tests/run.lua
-- Pure Lua 5.2; no component, filesystem, modem or network is required.
package.path = "./?.lua;./tests/?.lua;" .. package.path
local T = {count = 0}
function T.test(name, fn)
  local ok, err = pcall(fn)
  if not ok then error("FAIL " .. name .. ": " .. tostring(err), 0) end
  T.count = T.count + 1
  print("PASS " .. name)
end
function T.eq(a, b) assert(a == b, tostring(a) .. " ~= " .. tostring(b)) end
function T.fails(fn, pattern)
  local ok, err = pcall(fn)
  assert(not ok, "expected fail-closed error")
  if pattern then assert(tostring(err):match(pattern), tostring(err)) end
end
function T.copy(t)
  if type(t) ~= "table" then return t end
  local out = {}; for k, v in pairs(t) do out[k] = T.copy(v) end; return out
end
local function encode(v)
  if type(v) == "string" then return string.format("%q", v) end
  if type(v) ~= "table" then return tostring(v) end
  local parts = {}
  for k, value in pairs(v) do parts[#parts + 1] = "[" .. encode(k) .. "]=" .. encode(value) end
  table.sort(parts)
  return "{" .. table.concat(parts, ",") .. "}"
end
T.codec = {serialize = encode, unserialize = function(s)
  return assert(load("return " .. s, "test codec", "t", {}))()
end}
function T.disk()
  local files = {}
  return {
    exists = function(p) return files[p] ~= nil end,
    read = function(p) return assert(files[p]) end,
    write = function(p, s) files[p] = s end,
    rename = function(a, b) files[b], files[a] = files[a], nil; return true end
  }, files
end
T.catalog = {
  plasmas = {p = true}, dustItems = {["dust@0"] = "p"},
  dustOres = {dustIron = "p"}, fluids = {fluid = "p"}
}
require("test_core")(T)
require("test_safety")(T)
require("test_workers")(T)
require("test_regressions")(T)
require("test_async")(T)
require("test_runtime")(T)
print("ALL " .. T.count .. " TESTS PASSED")
