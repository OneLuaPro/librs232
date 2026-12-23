-- Checks that a port is released when its USB adapter was unplugged and the
-- program did not call close(). Interactive, the adapter has to be unplugged
-- and plugged in again by hand.
--
-- Usage: lua test_unplug.lua <port>

local rs232 = require "rs232.core"

local name = arg[1]
if not name then
   io.stderr:write("usage: lua test_unplug.lua <port>\n")
   os.exit(2)
end
if name:match "^[Cc][Oo][Mm]%d+$" then name = "\\\\.\\" .. name end

local function ask(text)
   io.write(text, ", then press Enter: ")
   io.flush()
   io.read()
end

local function open()
   local err, port = rs232.open(name)
   return err == rs232.RS232_ERR_NOERROR and port,
          rs232.error_tostring(err)
end

local function check(ok, message)
   if ok then return ok end
   print("FAILED: " .. message)
   os.exit(1)
end

local port, err = open()
check(port, "open: " .. err)

ask "Unplug the adapter"
check(port:in_queue() ~= rs232.RS232_ERR_NOERROR, "the port still answers")

port = nil                      -- on purpose without port:close()
collectgarbage()
collectgarbage()

ask "Plug the adapter in again and wait until the system has found it"
port, err = open()
check(port, "the port was not released, open: " .. err)
port:close()
print "OK"
