local M = {}

function M.check()
  local health = vim.health
  health.start("nvim-cpp")

  local version = vim.version()
  if version.major > 0 or version.minor >= 10 then
    health.ok(string.format("Neovim %d.%d.%d", version.major, version.minor, version.patch))
  else
    health.error("Neovim 0.10 or newer is required")
  end

  if type(vim.system) == "function" then
    health.ok("vim.system is available")
  else
    health.error("vim.system is missing; upgrade Neovim to 0.10 or newer")
  end

  local config = require("nvim-cpp").config
  local compiler = config.compiler
  if compiler then
    if vim.fn.executable(compiler) == 1 then
      health.ok("Configured compiler is available: " .. compiler)
    else
      health.error("Configured compiler was not found on PATH: " .. compiler)
    end
  elseif vim.fn.executable("g++") == 1 then
    health.ok("g++ is available")
  elseif vim.fn.executable("clang++") == 1 then
    health.ok("clang++ is available")
  else
    health.error("Install g++ or clang++ and make it available on PATH")
  end

  if config.keymaps then
    health.info("Default mappings are enabled for matching C++ buffers")
  else
    health.info("Default mappings are disabled")
  end
end

return M
