# Contributing

Issues and pull requests are welcome. Keep changes focused on the C++ practice
workflow and avoid adding dependencies unless they are essential for the
feature.

When reporting a problem, include the Neovim version, plugin manager, operating
system, compiler/version, relevant plugin options, and the exact error output.

For code changes:

- Keep plugin modules under `lua/nvim-cpp/` and Neovim help content under `doc/`.
- Preserve the `setup(opts)` API and keep integrations optional.
- Document new commands and options in both `README.md` and `doc/nvim-cpp.txt`.
- Format Lua with StyLua using the included `.stylua.toml`.
- Keep examples generic; do not add machine-specific paths or settings.
