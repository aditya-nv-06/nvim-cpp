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

  local command = { compiler, "-std=" .. (config.standard or "c++17"), config.optimization or "-O2" }
  vim.list_extend(command, config.extra_flags or { "-pipe", "-Wall", "-Wextra" })
  local source_path = vim.fn.fnamemodify(source, ":p")
  local source_contents = table.concat(vim.fn.readfile(source_path, "b"), "\n")
  local cache_key = table.concat({ source_path, source_contents, table.concat(command, "\0") }, "\0")
  local cache = vim.fn.stdpath("cache") .. "/nvim-cpp"
  vim.fn.mkdir(cache, "p")
  local binary = cache .. "/" .. vim.fn.sha256(cache_key)

  if vim.fn.executable(binary) == 1 then
    vim.schedule(function()
      callback(binary, vim.fn.fnamemodify(source, ":h"))
    end)
    return
  end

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
