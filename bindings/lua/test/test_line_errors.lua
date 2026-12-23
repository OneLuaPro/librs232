-- Texts of the error codes, and data received together with a line error.
-- Usage: lua test_line_errors.lua [<port> <port>]
-- The second part needs two ports connected by a crossed cable, Windows only.

local name_a, name_b = arg[1], arg[2]

local rs232 = require("rs232.core")

local function check(err, ...)
	assert(err == rs232.RS232_ERR_NOERROR, rs232.error_tostring(err))
	return ...
end

-- every error code has its own text
do
local seen, count = {}, 0
for name, code in pairs(rs232) do
	if string.find(name, '^RS232_ERR_') then
		local text = rs232.error_tostring(code)
		assert(text, name .. ' has no text')
		assert(string.find(text, '^%a'), name .. ' has the text ' .. text)
		assert(not seen[text], name .. ' has the same text as another code')
		seen[text] = true
		count = count + 1
	end
end
print(string.format('[OK] texts of %d error codes', count))
end

if not name_b then
	print('[SKIP] line errors: no ports given')
	return
end

local function open(name)
	local port = check(rs232.open(name))
	check(port:set_baud_rate(rs232.RS232_BAUD_9600))
	check(port:set_data_bits(rs232.RS232_DATA_8))
	check(port:set_parity(rs232.RS232_PARITY_NONE))
	check(port:set_stop_bits(rs232.RS232_STOP_1))
	check(port:set_flow_control(rs232.RS232_FLOW_OFF))
	return port
end

-- reads until nothing arrives any more, ignores old errors
local function drain(port)
	repeat
		local err = port:read(100, 300)
	until err == rs232.RS232_ERR_TIMEOUT
end

local a, b = open(name_a), open(name_b)
drain(b)

-- write() returns before the bytes are on the line, and a break would destroy
-- them there: wait until all of them have arrived
local function wait_for(port, count)
	local stop = os.time() + 3
	repeat
		local waiting = check(port:in_queue())
		if waiting >= count then return end
	until os.time() > stop
	error(count .. ' bytes did not arrive')
end

-- the bytes are waiting in the driver when the break arrives
check(a:write('hello', 1000))
wait_for(b, 5)
check(a:sendbrk())

local err, data = b:read(100, 1000)
local text = tostring(rs232.error_tostring(err))
if err == rs232.RS232_ERR_NOERROR or err == rs232.RS232_ERR_TIMEOUT then
	print('[SKIP] line errors: the driver does not report a break')
else
	-- a break is a framing error as well, so both codes are right
	assert(err == rs232.RS232_ERR_BREAK or err == rs232.RS232_ERR_FRAME, text)
	assert(data, 'data is lost: ' .. text)
	assert(string.sub(data, 1, 5) == 'hello',
		string.format('wrong data: %q, %s', data, text))
	print('[OK] data is returned together with: ' .. text)
end

-- the connection works again
drain(b)
check(a:write('world', 1000))
data = check(b:read(5, 1000, 1))
assert(data == 'world')
print('[OK] next transfer without error')

a:close()
b:close()
