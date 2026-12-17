# Integration guide

This guide covers loading `nvim-cpp` from a Neovim configuration and connecting
its commands, templates, fixtures, result views, and timer to your workflow.
The plugin requires Neovim 0.10 or newer and `g++` or `clang++` on `$PATH`.

## Loading the plugin

Call `require("nvim-cpp").setup(opts)` once during startup, after the plugin
directory has been added to `'runtimepath'`. Setup registers commands and
autocommands, applies buffer-local mappings, and installs the new-file template
handler.

### lazy.nvim

Use `BufNewFile` as a load event so the template handler is installed when a
new C++ file is first created. `BufReadPre` loads the plugin before opening an
existing file:

```lua
return {
  {
    "aditya-nv-06/nvim-cpp",
    name = "nvim-cpp",
    event = { "BufReadPre", "BufNewFile" },
    opts = { dsa_directory_pattern = "^dsa" },
    config = function(_, opts)
      require("nvim-cpp").setup(opts)
    end,
  },
}
```

The `opts` table is passed to `setup()` by the config callback. The event field
supports one or more Neovim events; see the [lazy.nvim plugin
specification](https://lazy.folke.io/spec). If your statusline calls
`require("nvim-cpp")` during startup, use `lazy = false` or guard that call
until the module is available.

### packer.nvim

```lua
use {
  "aditya-nv-06/nvim-cpp",
  config = function()
    require("nvim-cpp").setup({
      dsa_directory_pattern = "^dsa",
    })
  end,
}
```

### vim-plug

In `init.vim`:

```vim
Plug 'aditya-nv-06/nvim-cpp'
```

Then call setup from your Lua configuration after plugin initialization:

```lua
require("nvim-cpp").setup()
```

### Native package or local checkout

Add the plugin directory to `'runtimepath'` before requiring it. For a local
checkout placed at `~/.config/nvim/nvim-cpp`:

```lua
vim.opt.rtp:prepend(vim.fn.stdpath("config") .. "/nvim-cpp")
require("nvim-cpp").setup()
```

The same setup call works in NvChad, LazyVim, AstroNvim, kickstart.nvim, and
other configurations. Put it in that configuration's normal plugin setup
location.

## Scope, commands, and mappings

By default, commands and buffer-local mappings apply to `.cpp` buffers under
any ancestor directory whose name starts with `dsa`, case-insensitively. For
example, `~/code/dsa/arrays/two_sum.cpp` qualifies. Set
`dsa_directory_pattern = false` to enable the runner in every C++ directory, or
use another Lua pattern such as `"^practice"`.

| Mapping | Command | Action |
| --- | --- | --- |
| `<leader>rr` | `:NvimCppRun` | Compile and run the current file |
| `<leader>rt` | `:NvimCppTest` | Run its sample tests |
| `<leader>rC` | `:NvimCppCases` | Manage test groups beside the current source |
| — | `:NvimCppStop` | Stop the active run or test suite |
| — | `:NvimCppTemplate` | Choose a template for the current buffer |
| `<leader>cpw` | `:NvimCppStopwatch` | Start or stop the stopwatch |
| `<leader>cpt` | `:NvimCppTimer` | Start the countdown timer |
| `<leader>cpr` | `:NvimCppResetTimer` | Reset it to its original duration |

All mappings are buffer-local. Set `keymaps = false` to disable them, or set
`cases_keymap` to a different key (for example, `"<leader>ct"`) or `false` to
disable only the test-group mapping. The commands remain available when
mappings are disabled. The older `:CPRun`, `:CPTest`, `:CPStop`, `:CPStopwatch`,
`:CPTimer`, and `:CPResetTimer` names are aliases.

## Input, expected output, and test groups

`:NvimCppRun` uses the embedded source comment when present, otherwise a nearby
`input.txt` when present. If neither exists, it opens an interactive terminal.
`:NvimCppTest` uses that embedded comment as its fixture, otherwise it reads the
nearby input/output files or test-group directories. If at least one group
directory exists under `tests/`, those groups are used instead of the root
`input.txt` and `output.txt` pair.

Embedded fixture example:

```cpp
/* nvim-cpp:input
 * 2 3
 * nvim-cpp:output
 * 5
 */
```

For named cases, put matching `[test_case1]`, `[test_case2]`, and so on sections
in the input and expected-output portions. File fixtures use the same section
format. A source section such as `[sum.cpp]` can select cases for one source
when sharing fixture files among several programs.

The test-group manager operates on directories in `tests/` beside the current
source. `:NvimCppCases` can create, rename, or delete groups. Creating a group
adds empty `input.txt` and `output.txt` files; edit those files to add the
case's values. Once at least one group directory exists, the test command runs
the groups it finds there. Each group can contain multiple named test cases.

### Example: test a sum program

Suppose `sum.cpp` reads two integers and prints their sum. From `sum.cpp`, run
`:NvimCppCases`, choose **Add group**, and create `basic`. Add a second group
named `zero`. The resulting layout is:

```text
Arrays/
├── sum.cpp
└── tests/
    ├── basic/
    │   ├── input.txt
    │   └── output.txt
    └── zero/
        ├── input.txt
        └── output.txt
```

Put two cases in `tests/basic/input.txt`:

```text
[test_case1]
2 3
[test_case2]
10 20
```

Put the expected answers in the matching order in `tests/basic/output.txt`:

```text
[test_case1]
5
[test_case2]
30
```

Use one case for the boundary group. In `tests/zero/input.txt`:

```text
0 9
```

And in `tests/zero/output.txt`:

```text
9
```

Save the four fixture files, return to `sum.cpp`, and run `:NvimCppTest` (or
`<leader>rt`). The plugin runs both groups, then compares each program result
with the corresponding expected output. Group directories are run by name;
named cases within each group are run in numeric order. The result panes show
the group and test-case names for failures.

Because the `tests/` directory now contains groups, the root `input.txt` and
`output.txt` files are not used by `:NvimCppTest`. `:NvimCppRun` still uses an
embedded source fixture or the root `input.txt`; it does not run the group
suite. To return to a single fixture, remove or rename all subdirectories under
`tests/` and put `input.txt` and `output.txt` beside `sum.cpp`.

## Starter templates

New `.cpp` files under a matching DSA directory receive the built-in
`bits/stdc++.h` and `main()` starter by default. Use `cpp_template_path` to
replace that default with a sample file:

```lua
require("nvim-cpp").setup({
  cpp_template_path = "~/cpp-templates/basic.cpp",
})
```

To select from multiple files when creating a new source, provide a name-to-path
table. The built-in starter remains in the picker:

```lua
require("nvim-cpp").setup({
  cpp_templates = {
    basic = "~/cpp-templates/basic.cpp",
    contest = "~/cpp-templates/contest.cpp",
    graph = "~/cpp-templates/graph.cpp",
  },
})
```

Use `:NvimCppTemplate` to open the same picker in the current buffer. Set
`cpp_boilerplate = false` to disable automatic insertion for new files; the
manual template command remains available.

## Picker UI integrations

The template and test-group commands use Neovim's `vim.ui.select` and
`vim.ui.input` interfaces. They work with Neovim's default UI. A UI plugin that
adapts those interfaces can provide its own picker and input prompt without a
direct dependency from `nvim-cpp`.

## Compiler errors and run controls

Compiler messages and parsed diagnostics appear together in one result panel.
Press Enter on a diagnostic line to jump to its source location. The diagnostics
are also stored in quickfix; use `:cnext` and `:cprev` to move between them.
Failed tests show expected and actual output separately, identify the first
differing line, and highlight it in both panes. Trailing whitespace and extra
blank lines at the end are ignored.

Input-based runs and individual test cases use `run_timeout` seconds, five by
default. Set it to `0` to disable the limit. Interactive terminal runs do not
have a timeout; stop them with `:NvimCppStop`. Stopping during a test run also
skips its remaining cases.

## Statusline integration

`require("nvim-cpp").statusline()` returns a stopwatch or countdown string,
and returns an empty string when neither is active. For lualine:

```lua
sections = {
  lualine_x = {
    function()
      return require("nvim-cpp").statusline()
    end,
  },
}
```

If the plugin is lazy-loaded, guard the call until the module is available:

```lua
function()
  local ok, nvim_cpp = pcall(require, "nvim-cpp")
  return ok and nvim_cpp.statusline() or ""
end
```

## Health and integration checks

Run `:checkhealth nvim-cpp` to check Neovim and compiler availability. From a
plugin checkout, run this headless check for output comparison, command setup,
and starter-template insertion:

```sh
nvim --headless -u NONE -l tests/integration.lua
```
