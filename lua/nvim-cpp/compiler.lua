local M = {}
local config = {}

function M.setup(opts)
  config = opts or {}
end

function M.build(source, callback)
  local compiler = config.compiler or (vim.fn.executable("g++") == 1 and "g++" or "clang++")
  if vim.fn.executable(compiler) ~= 1 then
    vim.notify("Install g++ or clang++ to use the C++ runner", vim.log.levels.ERROR, { title = "C++ practice" })
    return
  end

  local cache = vim.fn.stdpath("cache") .. "/nvim-cpp"
  vim.fn.mkdir(cache, "p")
  local binary = cache .. "/" .. vim.fn.sha256(vim.fn.fnamemodify(source, ":p"))
  vim.notify("Compiling with " .. compiler .. "…", vim.log.levels.INFO, { title = "C++ practice" })

  local command = { compiler, "-std=" .. (config.standard or "c++17"), config.optimization or "-O2" }
  vim.list_extend(command, config.extra_flags or { "-pipe", "-Wall", "-Wextra" })
  vim.list_extend(command, { source, "-o", binary })
  vim.system(command, { text = true, cwd = vim.fn.fnamemodify(source, ":h") }, function(result)
    vim.schedule(function()
      if result.code ~= 0 then
        vim.notify(result.stderr ~= "" and result.stderr or "Compilation failed", vim.log.levels.ERROR, { title = "C++ practice" })
        return
      end
      callback(binary, vim.fn.fnamemodify(source, ":h"))
    end)
  end)
end

return M
