# librs232 with CMake Support

librs232 is a multiplatform library for serial communications over RS-232 using Lua.

## History

- **Original development** until 2018, repository now in archive mode: https://github.com/ynezz/librs232

- **Improvements for Windows** and further development until 2021: https://github.com/srdgame/librs232

  * Windows. Use overlapped IO model.

  * Windows. Support detect break/parity error.

  * Windows. Implement `rs232_in_queue_clear`.

  * Windows. Fix using static variables to support multithreading.

  * Windows. `rs232_read` wait at least one byte (like in POSIX version).

  * Basic tests on Travis/Appveyor.

  * Lua. Export `rs232_in_queue_clear` / `rs232_in_queue` functions.

  * Lua. Add more Lua way module.

- **This repository**: Based on srdgame's repository, with CMake build infrastructure on top, own fixes and version numbers and focus on Windows builds.

## Lua binding

```Lua
local rs232 = require "rs232"

local p, e = rs232.port('COM1',{
  baud         = '_9600';
  data_bits    = '_8';
  parity       = 'NONE';
  stop_bits    = '_1';
  flow_control = 'OFF';
  rts          = 'ON';
})

p:open()
print(p:write('AT\r\n'))
print(p:read(64, 5000))
p:close()
```

## Building and Installing librs232

### Prerequisites

librs232 with CMake Support relies on an installation of [Lua with CMake Support](https://github.com/OneLuaPro/lua#readme). The same toolchain which has been used with *Lua with CMake Support* is required. librs232 gets all necessary path, header and library information from CMake `liblua` package data and will be installed automatically into the right directory locations - no hassle with `package.path` settings anymore.

**Notice:** Present GNU `autoconf` build structure originates from original librs232 source code and is not used within the context of the CMake-based build infrastructure. Simply ignore it.

### Build and Install

Open `Developer Command Prompt for VS 2022` and change drive and directory. Download and unpack sources or simply clone this repository:

```cmd
c:
cd c:\Temp
git clone https://github.com/OneLuaPro/librs232
cd librs232
```

CMake strongly encourages out-of-source builds.

```cmd
mkdir build
cd build
cmake .. -G "Visual Studio 17 2022" -A <arch>
cmake --build . --config Release
cmake --install . --config Release
```

Replace `<arch>` with your desired architecture. Available architectures with selected `Visual Studio 17 2022` generator are `Win32`, `x64`, `ARM` and `ARM64`. A librs232 example file is available in `<lua_install_dir>/share/doc/librs232` after install.

### LuaRocks

On Linux LuaRocks can build and install librs232. The directory `rockspecs` has a rockspec for the latest release and one for the current state of the repository, one of them is enough:

```bash
luarocks install rockspecs/rs232-1.0.6-1.rockspec
luarocks install rockspecs/rs232-scm-0.rockspec
```

A release changes the version number in `bindings/lua/luars232.c`, `bindings/lua/rs232.lua`, `src/resource.rc`, `src/resource_lua.rc` and in the name and content of the rockspec.

## Tests

The test suite `bindings/lua/test/run_tests.lua` tests the installed module and needs no other Lua packages. It expects two serial ports that are connected by a null modem cable or adapter, for example the two ports of a dual USB adapter:

```cmd
lua bindings\lua\test\run_tests.lua COM3 COM4
```

On Linux the ports are called `/dev/ttyUSB0` and `/dev/ttyUSB1`, for example. The suite takes about 20 seconds, prints one line per test and ends with the exit code 0 if no test has failed. Without ports it only runs the tests that need no hardware.

The suite covers the baud rates up to 460800, data formats, timeouts, the input queue, flow control, closed ports and line errors (Windows only). Virtual ports such as the pseudo terminals of `socat` do not support all data formats, so some tests fail there.

The script `bindings/lua/test/test_unplug.lua` checks that a port is released after its USB adapter was unplugged. It asks to unplug the adapter and to plug it in again:

```cmd
lua bindings\lua\test\test_unplug.lua COM3
```

## Changes from upstream

This fork does not merge srdgame's repository as a whole any more, but picks single commits:

```bash
git remote add upstream https://github.com/srdgame/librs232.git
git fetch upstream
git log --oneline master..upstream/master
git cherry-pick -x <commit>
```

The script `fork-tracker.lua` lists the new commits in upstream and all other forks. It needs a GitHub token in the environment variable `GITHUB_TOKEN`. The token needs no permissions, because the script only reads public data:

```cmd
set GITHUB_TOKEN=<token>
lua fork-tracker.lua
```

The script reports changes since the date `REVIEWED` in its source, the option `--since <YYYY-MM-DD>` takes another one. After a review of the result set `REVIEWED` to the current date.

These commits are left out on purpose. They are of use on Linux only, and the first one adds the new baud rates neither to the Windows code nor to the names in `rs232_strbaud()`:

- `e14f270` support more baudrates
- `35de908` added stdbool.h includes for older gcc
- `64d1af8` fix: prevent endless block in read when tty is shared by multiple openers

## Improvements and open points

Over the years librs232 has seen a larger [number of forks](https://github.com/ynezz/librs232/network/members) of which only a few where merged back into ynezz's or srdgame's repository. The following list suggests changes to be implemented into this repository. All list items were collected during a manual [compare-across-forks analysis](https://github.com/srdgame/librs232/compare/master...srdgame:librs232:master). Some of them might address the same type of improvement, but from a different perspective.

- **Implemented:** Add baud rate 230400 as of https://github.com/srdgame/librs232/compare/master...GerHobbelt:librs232:master
- **Implemented:** Posix: Implement send break using tcsendbreak() as of https://github.com/srdgame/librs232/compare/master...urutva:librs232:master
- **Implemented:** posix: add missing free in rs232_init as of https://github.com/srdgame/librs232/compare/master...speakinghedge:librs232:master
- **Implemented:**`luaL_reg` vs. `luaL_Reg` in `bindings/lua/luars232.c` as of https://github.com/srdgame/librs232/compare/master...jjonethal:librs232:master

