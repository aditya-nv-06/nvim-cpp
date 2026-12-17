# nvim-cpp release notes

**Version:** assign when tagging this release

`nvim-cpp` provides a C++ practice workflow inside Neovim: compile and run
programs, check sample cases, manage starter templates, and track practice time.

## Highlights

- Compile and run C++ programs with `g++` or `clang++`, using a cached
  executable for unchanged source and compiler settings.
- Keep input and expected output beside a problem in a C++ comment, or use
  `input.txt` and `output.txt` fixtures.
- Run multiple named test cases and organize them into `tests/<group>` fixture
  directories. `:NvimCppCases` creates, renames, or deletes groups.
- Compare expected and actual output in separate panes. Failures identify and
  highlight the first differing line.
- View compiler messages and parsed diagnostics together in one panel. Press
  Enter on a diagnostic to jump to its source location; diagnostics are also
  available through quickfix navigation.
- Set a run timeout and stop active runs or test suites with `:NvimCppStop`.
- Start new DSA files from the built-in C++ template, a configured sample file,
  or a selection from `cpp_templates`.
- Use the practice stopwatch, countdown timer, and statusline function.

## Requirements

- Neovim 0.10 or newer
- `g++` or `clang++` available on `$PATH`

## Install and configure

For lazy.nvim, save this as a plugin spec:

```lua
return {
  {
    "aditya-nv-06/nvim-cpp",
    name = "nvim-cpp",
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      dsa_directory_pattern = "^dsa",
      cases_keymap = "<leader>rC",
      run_timeout = 5,
    },
    config = function(_, opts)
      require("nvim-cpp").setup(opts)
    end,
  },
}
```

The runner is enabled under directories whose names start with `dsa` by
default. Set `dsa_directory_pattern = false` to enable it in every C++
directory. See [docs/integrations.md](docs/integrations.md) for other plugin
managers, fixture examples, template setup, picker UI, and statusline use.

## Commands

| Command | Action |
| --- | --- |
| `:NvimCppRun` | Compile and run the current C++ file |
| `:NvimCppTest` | Run sample tests for the current file |
| `:NvimCppCases` | Manage `tests/<group>` fixture directories |
| `:NvimCppStop` | Stop the active run or test suite |
| `:NvimCppTemplate` | Choose a starter template for the current buffer |
| `:NvimCppStopwatch` | Toggle the stopwatch |
| `:NvimCppTimer` | Start a countdown |
| `:NvimCppResetTimer` | Reset the countdown |

Default buffer-local mappings include `<leader>rr` for run, `<leader>rt` for
test, and `<leader>rC` for test-group management. Set `cases_keymap` to another
key or `false` to change or disable that mapping.

## Release notes

There were no pull requests associated with the commits included in this release.

The sample test-group mapping defaults to `<leader>rC` to avoid common
`<leader>rc` mappings. Existing configurations can set `cases_keymap` to their
preferred key.

Input-based runs and each test case use a five-second timeout by default. Set
`run_timeout = 0` to disable it. Interactive terminal runs have no timeout and
can be stopped with `:NvimCppStop`.

## Verification

From the repository root:

```sh
nvim --headless -u NONE -l tests/integration.lua
```
