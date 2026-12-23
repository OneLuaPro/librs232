-- Test suite for librs232 on Windows and Linux, needs no other Lua packages.
--
-- Usage: lua run_tests.lua [<port> <port>]
--
--   lua run_tests.lua COM3 COM4
--   lua run_tests.lua /dev/ttyUSB0 /dev/ttyUSB1
--
-- The two ports have to be connected by a null modem cable or adapter, both
-- can belong to the same USB adapter. Nothing else may be connected to them.
-- Without ports only the tests run that need no hardware.
--
-- Prints one line per test, the exit code is 0 if no test has failed.

local core = require "rs232.core"
local rs232 = require "rs232"

local NAME_A, NAME_B = arg[1], arg[2]
local WINDOWS = package.config:sub(1, 1) == "\\"
local NOERROR, TIMEOUT = core.RS232_ERR_NOERROR, core.RS232_ERR_TIMEOUT

-- Every byte value once, so that lost and changed bits are noticed.
local ALL_BYTES = {}
for i = 0, 255 do ALL_BYTES[#ALL_BYTES + 1] = string.char(i) end
ALL_BYTES = table.concat(ALL_BYTES)

if NAME_A and not NAME_B then
   io.stderr:write("usage: lua run_tests.lua [<port> <port>]\n")
   os.exit(2)
end

-- ---------------------------------------------------------------------------
-- Framework

local tests = {}

-- <needs> is "ports" for tests that need the two connected ports.
local function test(name, needs, run)
   tests[#tests + 1] = {name = name, needs = needs, run = run}
end

local function fail(...)
   error({failure = string.format(...)}, 0)
end

local function skip(...)
   error({skipped = string.format(...)}, 0)
end

-- Checks the error code of a call and returns its other results.
local function ok(what, err, ...)
   if err ~= NOERROR then
      fail("%s: %s", what, tostring(core.error_tostring(err)))
   end
   return ...
end

local function equal(what, expected, value)
   if expected ~= value then
      fail("%s is %s instead of %s", what, tostring(value), tostring(expected))
   end
end

-- Seconds. On Windows os.clock is the elapsed time, elsewhere it is the used
-- CPU time, so only the full seconds of os.time remain without a package.
local clock = WINDOWS and os.clock or os.time

-- ---------------------------------------------------------------------------
-- Helpers for the ports

local opened = {}

-- Without a connection all other tests would only wait for their timeouts.
local connected = true

local function open(name)
   local port = ok("open " .. name, core.open(name))
   opened[#opened + 1] = port
   return port
end

local function setup(port, baud, data, parity, stop)
   ok("baud rate", port:set_baud_rate(core["RS232_BAUD_" .. baud]))
   ok("data bits", port:set_data_bits(core["RS232_DATA_" .. data]))
   ok("parity", port:set_parity(core["RS232_PARITY_" .. parity]))
   ok("stop bits", port:set_stop_bits(core["RS232_STOP_" .. stop]))
   ok("flow control", port:set_flow_control(core.RS232_FLOW_OFF))
end

-- Reads until nothing arrives any more and forgets old line errors.
local function drain(port)
   for _ = 1, 100 do
      if port:read(1024, 50) == TIMEOUT then return end
   end
   fail("%s receives data all the time", port:device())
end

-- Opens both ports with the same settings and nothing left in the buffers.
local function openPair(baud)
   local a, b = open(NAME_A), open(NAME_B)
   for _, port in ipairs {a, b} do setup(port, baud or 115200, 8, "NONE", 1) end
   drain(a)
   drain(b)
   return a, b
end

local function closeAll()
   for _, port in ipairs(opened) do port:close() end
   opened = {}
   collectgarbage()
end

local function write(port, data)
   local pos = 1
   while pos <= #data do
      local count = ok("write", port:write(data:sub(pos), 3000))
      if count == 0 then fail("write: nothing was sent") end
      pos = pos + count
   end
end

local function compare(expected, data)
   data = data or ""
   for i = 1, math.min(#data, #expected) do
      if data:byte(i) ~= expected:byte(i) then
         fail("byte %d is %02X instead of %02X", i, data:byte(i),
              expected:byte(i))
      end
   end
   if #data ~= #expected then
      fail("%d instead of %d bytes arrived", #data, #expected)
   end
end

local function transfer(from, to, data)
   write(from, data)
   local err, received = to:read(#data, 5000, 1)
   if err ~= TIMEOUT then ok("read", err) end
   compare(data, received)
end

local function waitFor(port, count)
   local stop = os.time() + 3
   repeat
      if ok("in_queue", port:in_queue()) >= count then return end
   until os.time() > stop
   fail("%d bytes did not arrive", count)
end

-- ---------------------------------------------------------------------------
-- Tests without hardware

test("every error code has its own text", nil, function()
   local seen = {}
   for name, code in pairs(core) do
      if name:find("^RS232_ERR_") then
         local text = core.error_tostring(code)
         if not text or not text:find("^%a") then
            fail("%s has the text %s", name, tostring(text))
         elseif seen[text] then
            fail("%s and %s have the same text", name, seen[text])
         end
         seen[text] = name
      end
   end
   equal("text of an unknown code", nil, core.error_tostring(1000))
end)

test("a missing port is reported", nil, function()
   local err, port = core.open("no-such-port")
   equal("error", core.RS232_ERR_OPEN, err)
   equal("port", nil, port)
   local object, reason = rs232.port("no-such-port"):open()
   equal("object", nil, object)
   equal("name of the error", "OPEN", reason:name())
end)

test("both modules have the same version", nil, function()
   equal("version of rs232", core._VERSION, rs232._VERSION)
end)

-- ---------------------------------------------------------------------------
-- Tests with two connected ports

test("connection in both directions", "ports", function()
   local a, b = openPair(9600)
   for _, way in ipairs {{a, b}, {b, a}} do
      local from, to = way[1], way[2]
      local called, reason = pcall(transfer, from, to, "hello")
      if not called then
         connected = false
         fail("%s -> %s: %s", from:device(), to:device(), reason.failure)
      end
   end
end)

for _, baud in ipairs {1200, 2400, 4800, 9600, 19200, 38400, 57600, 115200,
                       230400, 460800} do
   test(baud .. " baud", "ports", function()
      local a, b = openPair(baud)
      local data = baud < 9600 and ALL_BYTES:sub(-64) or ALL_BYTES
      transfer(a, b, data)
      transfer(b, a, data)
   end)
end

for _, format in ipairs {{8, "EVEN", 1}, {8, "ODD", 1}, {8, "NONE", 2},
                         {7, "EVEN", 1}, {7, "ODD", 1}, {7, "NONE", 2}} do
   local bits, parity, stop = format[1], format[2], format[3]
   local name = ("format %d%s%d"):format(bits, parity:sub(1, 1), stop)
   test(name, "ports", function()
      local a, b = openPair()
      setup(a, 115200, bits, parity, stop)
      setup(b, 115200, bits, parity, stop)
      local data = bits == 7 and ALL_BYTES:sub(1, 128) or ALL_BYTES
      transfer(a, b, data)
      transfer(b, a, data)
   end)
end

test("a new port has the default settings", "ports", function()
   local a, b = openPair(9600)
   ok("close", a:close())
   a = open(NAME_A)
   equal("baud rate", core.RS232_BAUD_115200, a:baud_rate())
   setup(b, 115200, 8, "NONE", 1)
   drain(a)
   drain(b)
   transfer(a, b, "hello")
   transfer(b, a, "hello")
end)

test("settings can be read back", "ports", function()
   local a = openPair()
   local settings = {
      {"baud_rate", core.RS232_BAUD_19200, "19200"},
      {"data_bits", core.RS232_DATA_7, "7"},
      {"parity", core.RS232_PARITY_EVEN, "even"},
      {"stop_bits", core.RS232_STOP_2, "2"},
      {"flow_control", core.RS232_FLOW_XON_XOFF, "xon/xoff"},
   }
   for _, setting in ipairs(settings) do
      local name, value, text = setting[1], setting[2], setting[3]
      ok(name, a["set_" .. name](a, value))
      equal(name, value, a[name](a))
      equal("text of " .. name, text, a[name .. "_tostring"](a))
   end
   equal("device", NAME_A, a:device())
   equal("unknown baud rate", core.RS232_ERR_UNKNOWN, a:set_baud_rate(1000))
   equal("baud rate after an error", core.RS232_BAUD_19200, a:baud_rate())
end)

test("DTR and RTS", "ports", function()
   local a = openPair()
   for _, line in ipairs {"dtr", "rts"} do
      for _, state in ipairs {"ON", "OFF"} do
         local value = core["RS232_" .. line:upper() .. "_" .. state]
         local err = a["set_" .. line](a, value)
         if err == core.RS232_ERR_IOCTL then
            skip("the port has no control lines")
         end
         ok(line, err)
         equal(line, value, a[line](a))
      end
   end
end)

test("hardware flow control", "ports", function()
   local a, b = openPair()
   ok("flow control", a:set_flow_control(core.RS232_FLOW_HW))
   ok("flow control", b:set_flow_control(core.RS232_FLOW_HW))
   local err, count = a:write("x", 1000)
   if err ~= NOERROR or count ~= 1 or b:read(1, 1000) ~= NOERROR then
      a:flush()
      skip("RTS and CTS are not connected")
   end
   transfer(a, b, ALL_BYTES)
   transfer(b, a, ALL_BYTES)
end)

test("16 KB in both directions at once", "ports", function()
   local a, b = openPair()
   local block = ALL_BYTES:rep(2)
   for _ = 1, 32 do
      write(a, block)
      write(b, block:reverse())
      compare(block, ok("read", b:read(#block, 5000, 1)))
      compare(block:reverse(), ok("read", a:read(#block, 5000, 1)))
   end
end)

test("read without data ends after the timeout", "ports", function()
   local a = openPair()
   for forced = 0, 1 do
      local start = clock()
      local err, data, count = a:read(10, 2000, forced)
      local elapsed = clock() - start
      equal("error", TIMEOUT, err)
      equal("data", nil, data)
      equal("count", 0, count)
      if elapsed < 1.8 or elapsed > 4 then
         fail("waited %.1f s instead of 2 s", elapsed)
      end
   end
end)

test("read returns a part of the data", "ports", function()
   local a, b = openPair()
   write(a, "abc")
   local start = clock()
   compare("abc", ok("read", b:read(10, 5000)))
   if clock() - start > 3 then fail("read has waited for the timeout") end

   write(a, "abc")
   start = clock()
   compare("abc", ok("forced read", b:read(10, 2000, 1)))
   if clock() - start < 1.8 then fail("forced read has not waited") end

   write(a, "abc")
   start = clock()
   compare("abc", ok("forced read", b:read(3, 5000, 1)))
   if clock() - start > 3 then fail("forced read has waited too long") end
end)

test("input queue", "ports", function()
   local a, b = openPair()
   equal("empty queue", 0, ok("in_queue", b:in_queue()))
   write(a, "hello")
   waitFor(b, 5)
   compare("he", ok("read", b:read(2, 1000)))
   equal("rest of the queue", 3, ok("in_queue", b:in_queue()))
   ok("in_queue_clear", b:in_queue_clear())
   equal("cleared queue", 0, ok("in_queue", b:in_queue()))

   write(a, "hello")
   waitFor(b, 5)
   ok("flush", b:flush())
   equal("flushed queue", 0, ok("in_queue", b:in_queue()))
   transfer(a, b, "world")
end)

test("a closed port reports that it is closed", "ports", function()
   local a = openPair()
   ok("close", a:close())
   local closed = core.RS232_ERR_PORT_CLOSED
   equal("close", closed, (a:close()))
   equal("read", closed, (a:read(1, 100)))
   equal("write", closed, (a:write("x", 100)))
   equal("in_queue", closed, (a:in_queue()))
   equal("flush", closed, (a:flush()))
   equal("sendbrk", closed, (a:sendbrk()))
   equal("set_baud_rate", closed, a:set_baud_rate(core.RS232_BAUD_9600))
end)

test("collecting a closed port leaves the next one alone", "ports", function()
   for _ = 1, 5 do
      -- not in the list of open ports, so that it can be collected
      local old = ok("open", core.open(NAME_A))
      ok("close", old:close())
      local a, b = openPair()
      old = nil
      collectgarbage()
      collectgarbage()
      transfer(a, b, "hello")
      closeAll()
   end
end)

test("line errors do not discard data", "ports", function()
   if not WINDOWS then skip("line errors are reported on Windows only") end
   local a, b = openPair(9600)
   write(a, "hello")
   -- a break would destroy bytes that are still on the line
   waitFor(b, 5)
   ok("sendbrk", a:sendbrk())
   local err, data = b:read(100, 1000)
   if err == NOERROR or err == TIMEOUT then
      skip("the driver does not report a break")
   end
   -- a break is a framing error as well, so both codes are right
   if err ~= core.RS232_ERR_BREAK and err ~= core.RS232_ERR_FRAME then
      ok("read", err)
   end
   compare("hello", (data or ""):sub(1, 5))
   drain(b)
   transfer(a, b, "world")
end)

test("module rs232 with options", "ports", function()
   local options = {baud = "_115200", data_bits = "_8", parity = "NONE",
                    stop_bits = "_1", flow_control = "OFF"}
   local a = assert(rs232.port(NAME_A, options):open())
   opened[#opened + 1] = a
   local b = assert(rs232.port(NAME_B, options):open())
   opened[#opened + 1] = b
   equal("written bytes", 5, a:write("hello"))
   equal("data", "hello", b:read(5, 1000, 1))
   equal("data without sender", "", b:read(5, 100))
   equal("close", NOERROR, a:close())
   equal("second close", nil, (a:close()))
end)

-- ---------------------------------------------------------------------------
-- Run

local passed, failed, skipped = 0, 0, 0
print(("librs232 %s, %s"):format(tostring(core._VERSION), _VERSION))
for _, case in ipairs(tests) do
   local called, reason = true, nil
   if case.needs and not NAME_A then
      called, reason = false, {skipped = "no ports given"}
   elseif case.needs and not connected then
      called, reason = false, {skipped = "no connection between the ports"}
   else
      called, reason = pcall(case.run)
   end
   local closed, closeReason = pcall(closeAll)
   if called and not closed then called, reason = false, closeReason end

   if called then
      passed = passed + 1
      print("[OK]   " .. case.name)
   elseif type(reason) == "table" and reason.skipped then
      skipped = skipped + 1
      print(("[SKIP] %s: %s"):format(case.name, reason.skipped))
   else
      failed = failed + 1
      reason = type(reason) == "table" and reason.failure or tostring(reason)
      print(("[FAIL] %s: %s"):format(case.name, reason))
   end
end
print(("%d passed, %d failed, %d skipped"):format(passed, failed, skipped))
os.exit(failed == 0 and 0 or 1)
