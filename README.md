# nvim-cpp

`nvim-cpp` is a Neovim distribution and plugin-manager independent C++ practice
plugin. It packages the runner, sample checker, and practice timer as a regular
Lua module with no NvChad, lazy.nvim, or third-party Lua dependencies.

See the [integration guide](docs/integrations.md) for detailed setup examples,
fixture workflows, template selection, UI pickers, and statusline integration.
It also covers Codeforces sample tests and LeetCode solution harnesses.

## Requirements

- Neovim 0.10 or newer (`vim.system` is used to run compiled programs)
- `g++` or `clang++` on `$PATH`

Run `:checkhealth nvim-cpp` to check the Neovim version and compiler setup.

## Install

Install `aditya-nv-06/nvim-cpp` with your plugin manager, or copy this directory
into your Neovim config as `~/.config/nvim/nvim-cpp`.

### lazy.nvim (including NvChad)

Create `lua/plugins/nvim-cpp.lua` in your Neovim config and add this spec. NvChad
users can use the same `lua/plugins/` location:

```lua
return {
  {
    "aditya-nv-06/nvim-cpp",
    name = "nvim-cpp",
    event = { "BufReadPre", "BufNewFile" },
    opts = {},
    config = function(_, opts)
      require("nvim-cpp").setup(opts)
    end,
  },
}
```

The same spec is in [`examples/lazy.nvim.lua`](examples/lazy.nvim.lua).

For a local copy at `~/.config/nvim/nvim-cpp`, replace the repository string
with `dir = vim.fn.stdpath("config") .. "/nvim-cpp"`. If another plugin uses
`require("nvim-cpp").statusline()` during startup, set `lazy = false` so the
module is available before the statusline is configured; your current config
uses this eager loading option.

### packer.nvim

```lua
use {
  "aditya-nv-06/nvim-cpp",
  ft = "cpp",
  config = function()
    require("nvim-cpp").setup()
  end,
}
```

### vim-plug

```vim
Plug 'aditya-nv-06/nvim-cpp'
```

Then configure it in `init.lua`:

```lua
require("nvim-cpp").setup()
```

### Native packages or other managers

Install the directory on Neovim's `runtimepath` (for example, under
`pack/plugins/start/nvim-cpp`), then call `require("nvim-cpp").setup()` from
your `init.lua`. The same module setup works in NvChad, LazyVim, AstroNvim,
kickstart.nvim, and other configs; use the plugin manager's usual Lua plugin
spec and call `setup()` from its config hook.

## Features

The defaults enable the runner only for C++ files under a directory whose name
starts with `dsa` (case-insensitive). Runner mappings are buffer-local; the
dashboard mapping is global when `keymaps = true`:

| Mapping / command | Action |
| --- | --- |
| `<leader>rr` / `:NvimCppRun` | Compile and run; use embedded or nearby input if present, otherwise open an interactive terminal |
| `<leader>ro` / `:NvimCppRunOutput` | Compile and run interactively in a terminal, accepting input and showing output |
| `<leader>rh` / `:NvimCppHelp` | Open the nvim-cpp help page |
| `<leader>rp` / `:NvimCppWorkspace` | Create a LeetCode or Codeforces workspace |
| `<leader>ri` / `:NvimCppImportSamples` | Import platform examples into the current workspace |
| `<leader>rs` / `:NvimCppSubmit` | Copy submission source and open its problem page |
| `<leader>rm` / `:NvimCpp` | Open the action dashboard (Telescope when installed) |
| `:NvimCppReload` | Reload plugin Lua modules after local changes |
| `<leader>rt` / `:NvimCppTest` | Run sample tests and compare output |
| `<leader>rC` / `:NvimCppCases` | Create, rename, or delete `tests/<group>` sample groups |
| `:NvimCppStop` | Stop a running input-based or interactive program |
| `:NvimCppTemplate` | Choose a configured starter template for the current buffer |
| `<leader>cpw` / `:NvimCppStopwatch` | Toggle stopwatch |
| `<leader>cpt` / `:NvimCppTimer` | Start countdown in minutes |
| `<leader>cpr` / `:NvimCppResetTimer` | Reset countdown |

The shorter `:CPRun`, `:CPTest`, `:CPStopwatch`, `:CPTimer`, `:CPResetTimer`,
and `:CPStop` names remain available as aliases. The `NvimCpp` names avoid
conflicts with commands from other plugins.

The compiler uses C++17, `-O2`, `-pipe`, `-Wall`, and `-Wextra` by default.
Executables are stored in Neovim's cache directory, not beside source files.
Unchanged source files are reused from the build cache, so repeated runs skip
compilation; edits or compiler setting changes trigger a fresh build.
Test failures identify the first differing output line. Compiler errors are
shown with their diagnostics in one panel; press Enter on a diagnostic to jump
to its source location. They are also added to quickfix for `:cnext` navigation.
Input-based runs and tests stop after `run_timeout` seconds by default; set it
to `0` to disable the limit. Interactive terminal runs can be stopped with
`:NvimCppStop`. Stopping a test also cancels the remaining cases.

### Sample input and expected output

Put `input.txt` and `output.txt` beside the source file. By default, all of
`input.txt` is sent to the program as one test case, including multi-line input.
For a fixture that stays with one C++ file, add this block comment to the source:

```cpp
/* nvim-cpp:input
 * 2 3
 * nvim-cpp:output
 * 5
 */
```

The comment fixture takes precedence over nearby fixture files for both
`:NvimCppRun` and `:NvimCppTest`. It supports the same named test case sections
as the files below.

To run multiple cases, use named sections in both files:

```text
[test_case1]
2 3
[test_case2]
4 5
```

```text
[test_case1]
5
[test_case2]
9
```

```text
[program.cpp]
[test_case1]
5
[test_case2]
3
[progam1.cpp]
[test_case1]
5
[test_case2]
3
```

You can share input/output files across source files by adding a section named
after each source file (such as `[sum.cpp]`) around that file's test cases.
Alternatively, create `tests/<case-name>/input.txt` and
`tests/<case-name>/output.txt`; each directory becomes a test group. Comparison
ignores trailing whitespace and extra blank lines at the end of output.

For example, `tests/basic/input.txt` can hold `[test_case1]` with `2 3` and
`[test_case2]` with `10 20`; its `output.txt` holds `5` and `30` under the same
case names. A separate `tests/zero/` directory can hold a boundary case. Run
`:NvimCppCases` to create/manage these groups and `:NvimCppTest` to run all
group directories. When at least one group directory exists, the group suite is
used instead of root-level `input.txt` and `output.txt`. See the
[group walkthrough](docs/integrations.md#example-test-a-sum-program) for the
complete directory tree and fixture contents.

## Options

```lua
require("nvim-cpp").setup({
  dsa_directory_pattern = "^dsa", -- Lua pattern matched against directory names
  workspace_root = nil, -- platform workspaces default to ./dsa when needed
  dev_mode = false, -- reload local Lua modules after saving them
  keymaps = true,
  cases_keymap = "<leader>rC",
  cpp_boilerplate = true,
  cpp_template_path = nil,
  cpp_templates = {}, -- e.g. { contest = "~/templates/contest.cpp" }
  run_timeout = 5, -- seconds; 0 disables timeouts
  compiler = nil, -- auto-select g++, then clang++
  standard = "c++17",
  optimization = "-O2",
  extra_flags = { "-pipe", "-Wall", "-Wextra" },
})
```

Set `keymaps = false` to keep the commands and disable the default mappings.
Set `dsa_directory_pattern = false` to enable the runner in every C++ file.
New `.cpp` files created inside a matching DSA directory start with a basic
`bits/stdc++.h` and `main()` template. Set `cpp_boilerplate = false` to disable
it, or set `cpp_template_path` to a sample `.cpp` file to use its contents as
the default template instead. Set `cpp_templates` to a name-to-path table to
choose among multiple templates when creating a file; `:NvimCppTemplate` lets
you change the template in the current buffer.

Run `nvim --headless -u NONE -l tests/integration.lua` from the repository root
to check output comparison, mismatch reporting, command setup, starter insertion,
exit failures, and timeout result handling.

### Statusline integration

The plugin exposes `statusline()` for statusline plugins such as lualine. Load
the plugin at startup if the statusline evaluates this component immediately:

```lua
sections = {
  lualine_x = {
    function()
      return require("nvim-cpp").statusline()
    end,
  },
}
```

If the plugin is lazy-loaded, guard the component until it is available:

```lua
function()
  local ok, cp = pcall(require, "nvim-cpp")
  return ok and cp.statusline() or ""
end
```

## License

MIT. See [LICENSE](LICENSE).

Neovim help is available with `:help nvim-cpp` after adding the plugin to your
'runtimepath'.

## Project files

- `lua/nvim-cpp/init.lua`: public setup, command registration, and autocmd wiring
- `lua/nvim-cpp/runner.lua`: compile/run/test orchestration and process control
- `lua/nvim-cpp/fixtures.lua`: embedded and file-based fixture parsing
- `lua/nvim-cpp/compiler.lua` and `display.lua`: compilation and result views
- `lua/nvim-cpp/templates.lua` and `test_groups.lua`: starter and fixture management
- `lua/nvim-cpp/timer.lua` and `health.lua`: practice timers and health checks
- `docs/integrations.md`: detailed setup and workflow integration guide
- `doc/nvim-cpp.txt`: Neovim help documentation
- `examples/`: plugin manager setup examples
- `CONTRIBUTING.md`: contribution and style guidance

See [CONTRIBUTING.md](CONTRIBUTING.md) before opening a contribution.
See [RELEASE.md](RELEASE.md) for the current release draft.
