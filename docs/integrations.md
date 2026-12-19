# Integration guide

This guide covers loading `nvim-cpp` from a Neovim configuration and connecting
its commands, templates, fixtures, result views, and timer to your workflow.
The plugin requires Neovim 0.10 or newer and `g++` or `clang++` on `$PATH`.

## Loading the plugin

Call `require("nvim-cpp").setup(opts)` once during startup, after the plugin
directory has been added to `'runtimepath'`. Setup registers commands and
autocommands, applies buffer-local mappings, and installs the new-file template
handler.

### Develop from a local checkout

Lazy.nvim must load the checkout you are editing; `:Lazy sync` does not copy
files from a different directory into the running plugin. Point the plugin
spec at this repository and enable `dev_mode` to reload plugin Lua modules
after you save them:

```lua
{
  dir = "~/nvim-cpp",
  name = "nvim-cpp",
  opts = { dev_mode = true },
  config = function(_, opts)
    require("nvim-cpp").setup(opts)
  end,
}
```

Replace `~/nvim-cpp` with the path to your clone. Lazy.nvim's `dir` option
loads the local plugin directory directly; its `dev.path` and `dev = true`
settings are alternatives when you keep local plugin projects under a shared
development directory. Saving a file under `lua/nvim-cpp/` triggers a module
reload. `:NvimCppReload` reloads manually. An active program is stopped during
reload so it is not left running without a stop handle. `dev_mode` defaults to
false, so normal installs do not watch files.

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
| `<leader>ro` | `:NvimCppRunOutput` | Run in an interactive terminal |
| `<leader>rt` | `:NvimCppTest` | Run its sample tests |
| `<leader>rh` | `:NvimCppHelp` | Open plugin help |
| `<leader>rp` | `:NvimCppWorkspace` | Create a LeetCode or Codeforces workspace |
| `<leader>ri` | `:NvimCppImportSamples` | Import platform examples |
| `<leader>rs` | `:NvimCppSubmit` | Copy source and open the problem page |
| `<leader>rm` | `:NvimCpp` | Open the Telescope action dashboard |
| `<leader>rC` | `:NvimCppCases` | Manage test groups beside the current source |
| — | `:NvimCppStop` | Stop the active run or test suite |
| — | `:NvimCppOpenProblem` | Open the current workspace's problem page |
| — | `:NvimCppTemplate` | Choose a template for the current buffer |
| `<leader>cpw` | `:NvimCppStopwatch` | Start or stop the stopwatch |
| `<leader>cpt` | `:NvimCppTimer` | Start the countdown timer |
| `<leader>cpr` | `:NvimCppResetTimer` | Reset it to its original duration |

Runner mappings are buffer-local; `<leader>rm` is global when keymaps are
enabled. Set `keymaps = false` to disable them, or set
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

## LeetCode and Codeforces workflows

Keep platform work under a directory whose name starts with `dsa` so the
default runner and mappings are enabled. For example:

```text
~/code/dsa/
├── leetcode/
│   └── two-sum.cpp
└── codeforces/
    └── 1845A.cpp
```

### Codeforces

Codeforces C++ submissions normally have a `main()` that reads standard input,
so they work directly with `nvim-cpp`. Put each problem's samples under its
own `tests/` group and use `<leader>rt` to check them:

```text
codeforces/1845A/
├── main.cpp
└── tests/
    └── sample1/
        ├── input.txt
        └── output.txt
```

Copy the sample input into `tests/sample1/input.txt` and its expected output
into `tests/sample1/output.txt`. Add more sample groups as needed. Use
`<leader>rr` to run against the root `input.txt`, or `<leader>ro` to run in an
interactive terminal and type input directly. The sample groups are used by
`<leader>rt`; `:NvimCppCases` can create and manage them.

For example, if `main.cpp` reads two integers and prints their sum, the
Codeforces sample files can contain:

`tests/sample1/input.txt`:

```text
2 3
```

`tests/sample1/output.txt`:

```text
5
```

Each sample group has its own input and expected output, so another statement
sample can go in `tests/sample2/`.

### LeetCode

LeetCode's usual C++ submission is a `Solution` class without `main()`, so it
cannot be compiled and run by this plugin as-is. Add a local `main()` harness
that calls the method you are solving, then use the same input/output fixtures
or test groups to check it. For each problem, adapt the harness to the method's
argument and return types; there is no single harness format that fits every
LeetCode problem. Keep the class and harness in one `.cpp` file while working,
and submit only the required `Solution` class on LeetCode.

For a workflow that keeps the submission class clean, put it in
`solution.hpp` and make a `main.cpp` harness that includes it. Open `main.cpp`
when running the plugin, since the runner compiles the current buffer's file.
Store fixtures beside that harness in its `tests/` directory.

For example, a local `two-sum` harness can read the vector and target from
stdin, call `Solution::twoSum`, and print the returned indices:

```cpp
#include "solution.hpp"
#include <iostream>
#include <vector>

int main() {
    int count, target;
    std::cin >> count;
    std::vector<int> nums(count);
    for (int &num : nums) std::cin >> num;
    std::cin >> target;

    Solution solution;
    const auto answer = solution.twoSum(nums, target);
    std::cout << answer[0] << ' ' << answer[1] << '\n';
}
```

With this harness, `tests/sample1/input.txt` can contain:

```text
4
2 7 11 15
9
```

and `tests/sample1/output.txt` can contain:

```text
0 1
```

The fixture format is chosen by the local harness; LeetCode's displayed
examples such as `nums = [2,7,11,15], target = 9` must be translated into the
stdin format that the harness reads. The expected output should match what the
harness prints.

### Create workspaces and import examples

Use `:NvimCppWorkspace codeforces 1920A` or
`:NvimCppWorkspace leetcode two-sum`. A full problem URL can be used instead
of the ID or slug. The command creates a platform folder under the current
working directory and opens its `main.cpp`. When the current directory is
outside a matching DSA directory, the command places workspaces under a new
`dsa/` directory so the default runner mappings apply. Set `workspace_root`
to choose another root explicitly; that path must match your configured
`dsa_directory_pattern` unless you set the pattern to `false`.

Each workspace contains `.nvim-cpp.json` metadata. For Codeforces, run
`:NvimCppImportSamples` from any file in the workspace to download public
statement samples into `tests/sample1`, `tests/sample2`, and so on. The
importer requires `curl`, matches each input with its expected output, and
refuses to overwrite an existing sample group. You can also provide a problem
URL to import samples from another Codeforces problem.

For LeetCode, `:NvimCppImportSamples` downloads public example blocks to
`examples.txt`. LeetCode examples use typed method arguments rather than a
shared stdin format, so the file is a readable reference; adapt `main.cpp` to
the particular method before using `:NvimCppTest`. The workspace includes a
`solution.hpp` class and a compiling `main.cpp` harness stub.

Use `:NvimCppOpenProblem` to open the workspace's problem page. Use
`:NvimCppSubmit` to copy the current Codeforces source or the LeetCode
`solution.hpp` to the clipboard and open that page. These helpers do not log in
or submit code automatically. If Neovim has no clipboard provider, the source
is copied to the unnamed register instead.

Default mappings also include `<leader>rp` to create a workspace,
`<leader>ri` to import examples, and `<leader>rs` to copy and open the
submission source.

## Picker UI integrations

The template and test-group commands use Neovim's `vim.ui.select` and
`vim.ui.input` interfaces. They work with Neovim's default UI. A UI plugin that
adapts those interfaces can provide its own picker and input prompt without a
direct dependency from `nvim-cpp`.

Run `:NvimCpp` or `<leader>rm` for the action dashboard. It opens a searchable
Telescope picker with a reference preview showing each action's keymap,
command, and behavior when `telescope.nvim` is installed; it
falls back to `vim.ui.select` when Telescope is unavailable. To use Telescope
for template and test-group selection prompts as well, install
`telescope-ui-select.nvim` and load its extension after Telescope setup:

```lua
require("telescope").load_extension("ui-select")
```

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
