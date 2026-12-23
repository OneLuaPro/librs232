package = "rs232"
version = "1.0.6-1"

source = {
  url = "git+https://github.com/OneLuaPro/librs232.git",
  tag = "v1.0.6-0",
}

description = {
  summary    = "Serial port communication library",
  homepage   = "https://github.com/OneLuaPro/librs232",
  license    = "MIT/X11",
  maintainer = "The OneLuaPro project authors",
  detailed   = [[
  Serial communication over RS-232. The module `rs232.core` is the binding of
  the C library `librs232`, the module `rs232` provides an OO API for it.
  ]],
}

dependencies = {
  "lua >= 5.1, < 5.6"
}

build = {
  copy_directories = {'doc', 'bindings/lua/examples'},

  type = "builtin",

  platforms = {
    windows = { modules = {
      ['rs232.core'] = {
        sources = {
          'src/rs232.c',
          'src/rs232_windows.c',
          'bindings/lua/luars232.c',
        },
      }
    }},

    unix    = { modules = {
      ['rs232.core'] = {
        sources = {
          'src/rs232.c',
          'src/rs232_posix.c',
          'bindings/lua/luars232.c',
        },
      }
    }},

  },

  modules = {
    ['rs232.core'] = {
      incdirs   = { 'include' },
      defines   = { 'RS232_EXPORT' },
    },
    rs232 = 'bindings/lua/rs232.lua',
  }
}
