-- Run off-game from this directory: lua test.lua
local run = assert(loadfile("main.lua"))
local cfg = {greenInterface="green", purpleInterface="purple", outputTransposer="output",
  clearRedstone="redstone", purpleSide=4, outputSide=5, clearRedstoneSide=1,
  retrySeconds=1, pendingFile="memory", debug=false, dustItems={}, dustOres={}, dustLabels={}, fluids={}}
local activeClues, writes, moves, level, plasma, clock, done, fault, tanks = true, 0, 0, 0, nil, 0, false, false, 1
local files, dusts, messages = {}, {}, {}
for i = 1, 7 do
  dusts[i] = {name="test:dust", damage=i, size=1}
  cfg.dustItems["test:dust@" .. i] = "plasma.test" .. i
end
local devices = {
  green={getItemsInNetwork=function() return activeClues and dusts or {} end, getFluidsInNetwork=function() return {} end},
  purple={setFluidInterfaceConfiguration=function(slot, desc) assert(slot == 1); plasma = desc and desc.name; return true end},
  redstone={setOutput=function(_, n) level=n; writes=writes+1; if n == 15 then activeClues=false end end,
    getOutput=function() return level end},
  output={getTankCount=function(side) return side == 4 and tanks or 0 end,
    getFluidInTank=function(side, slot) assert(side == 4 and slot == 1); return {name=plasma, amount=plasma and 16000 or 0} end,
    transferFluid=function(src, dst, count, index)
      assert(src == 4 and dst == 5 and index == 0 and count == 1296)
      assert(files["memory.transfer"])
      moves=moves+1
      if fault then error("lost result") end
      return true, count
    end},
}
package.loaded.component={get=function(a) return a end, proxy=function(a) return devices[a] end,
  methods=function(a) return devices[a] end}
package.loaded.config=cfg
package.loaded.computer={uptime=function() return clock end}
package.loaded.filesystem={exists=function(p) return files[p] ~= nil end,
  remove=function(p) files[p]=nil; return true end}
package.loaded.event={pull=function(seconds)
  clock=clock+seconds
  if done or fault and moves > 0 then return "key_down", nil, nil, 16 end
end}
local originalOpen, originalPrint = io.open, print
io.open=function(path, mode)
  if mode == "w" then files[path]="" elseif files[path] == nil then return nil end
  return {write=function(_, data) files[path]=files[path]..data; return true end,
    flush=function() return true end, close=function() end, read=function() return files[path] end,
    lines=function() return files[path]:gmatch("[^\n]+") end}
end
print=function(line)
  messages[#messages+1]=line
  if line:find("[done]", 1, true) then done=true end
end
local function logged(fragment)
  for _, line in ipairs(messages) do if line:find(fragment, 1, true) then return true end end
  return false
end

run("--check")
assert(logged("API check passed") and writes == 0 and moves == 0)
messages, tanks = {}, 0
run("--check")
assert(logged("Purple tank not visible") and writes == 0 and moves == 0)
tanks=1
run()
assert(done and moves == 7 and not files.memory and not files["memory.transfer"] and level == 0)
activeClues, done, moves, fault = true, false, 0, true
run()
assert(moves == 1 and files.memory and files["memory.transfer"] and level == 0)
messages={}
run()
assert(moves == 1 and logged("uncertain transfer") and level == 0)
io.open, print=originalOpen, originalPrint
print("QGP tests passed: read-only check, no tank, seven doses, uncertain transfer restart")
