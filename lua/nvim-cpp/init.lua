local runner = require("nvim-cpp.runner")
local timer = require("nvim-cpp.timer")
local templates = require("nvim-cpp.templates")
local test_groups = require("nvim-cpp.test_groups")
local compiler = require("nvim-cpp.compiler")
local platforms = require("nvim-cpp.platforms")
local ui = require("nvim-cpp.ui")
local M = {}
local owned_commands = {}
local init_source = debug.getinfo(1, "S").source:gsub("^@", "")
local plugin_root = vim.fn.fnamemodify(init_source, ":p:h:h:h")

M.config = {
  dsa_directory_pattern = "^dsa",
  keymaps = true,
  cases_keymap = "<leader>rC",
  workspace_root = nil,
  dev_mode = false,
  cpp_boilerplate = true,
  cpp_template_path = nil,
  cpp_templates = {},
  run_timeout = 5,
  compiler = nil,
  standard = "c++17",
  optimization = "-O2",
  extra_flags = { "-pipe", "-Wall", "-Wextra" },
}

M.statusline = timer.statusline
M.stopwatch = timer.stopwatch
M.timer = timer.timer
M.reset_timer = timer.reset_timer
M.run = runner.run
M.run_output = runner.run_output
M.test = runner.test
M.stop = runner.stop
M.choose_template = templates.choose_template
M.help = function() vim.cmd("help nvim-cpp") end

function M.reload()
  local config = vim.deepcopy(M.config)
  pcall(runner.stop, true)
  for _, name in ipairs(owned_commands) do
    pcall(vim.api.nvim_del_user_command, name)
  end
  owned_commands = {}
  pcall(vim.api.nvim_del_augroup_by_name, "NvimCpp")
  for name in pairs(package.loaded) do
    if name:match("^nvim%-cpp%.") then package.loaded[name] = nil end
  end
  package.loaded["nvim-cpp"] = nil
  local reloaded = require("nvim-cpp")
  reloaded.setup(config)
  vim.notify("Reloaded nvim-cpp from " .. plugin_root, vim.log.levels.INFO, { title = "nvim-cpp" })
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
  compiler.setup(M.config)
  runner.setup(M.config)
  templates.setup(M.config)
  platforms.setup(M.config)

  local commands = {
    { "NvimCppRun", M.run, "Compile and run the current C++ file" },
    { "NvimCppRunOutput", M.run_output, "Compile and run interactively in a terminal" },
    { "NvimCppTest", M.test, "Run sample tests for the current C++ file" },
    { "NvimCppStopwatch", M.stopwatch, "Start or stop the C++ practice stopwatch" },
    { "NvimCppTimer", M.timer, "Start a C++ practice countdown timer" },
    { "NvimCppResetTimer", M.reset_timer, "Reset the C++ practice countdown timer" },
    { "NvimCppStop", M.stop, "Stop the running C++ program" },
    { "NvimCppCases", test_groups.manage, "Create, rename, or delete sample test groups" },
    { "NvimCppTemplate", M.choose_template, "Choose a C++ starter template" },
    { "NvimCppHelp", M.help, "Open nvim-cpp help" },
    { "NvimCppWorkspace", platforms.workspace, "Create a LeetCode or Codeforces workspace", "+" },
    { "NvimCppImportSamples", platforms.import_samples, "Import examples for the current platform problem", "?" },
    { "NvimCppSubmit", platforms.copy_submission, "Copy submission source and open its problem page" },
    { "NvimCppOpenProblem", platforms.open_problem, "Open the current problem page" },
    { "NvimCpp", ui.open, "Open the nvim-cpp action dashboard" },
    { "NvimCppReload", M.reload, "Reload nvim-cpp Lua modules" },
    { "CPRun", M.run, "Compile and run the current C++ file" },
    { "CPTest", M.test, "Run sample tests for the current C++ file" },
    { "CPStopwatch", M.stopwatch, "Start or stop the C++ practice stopwatch" },
    { "CPTimer", M.timer, "Start a C++ practice countdown timer" },
    { "CPResetTimer", M.reset_timer, "Reset the C++ practice countdown timer" },
    { "CPStop", M.stop, "Stop the running C++ program" },
  }
  local existing_commands = vim.api.nvim_get_commands({})
  for _, command in ipairs(commands) do
    if not existing_commands[command[1]] then
      vim.api.nvim_create_user_command(command[1], command[2], { desc = command[3], nargs = command[4] })
      owned_commands[#owned_commands + 1] = command[1]
    end
  end

  if M.config.keymaps then
    vim.keymap.set("n", "<leader>rm", ui.open, { desc = "Open nvim-cpp action dashboard" })
  else
    pcall(vim.keymap.del, "n", "<leader>rm")
  end

  local group = vim.api.nvim_create_augroup("NvimCpp", { clear = true })
  local function update_buffer_maps(event)
    local bufnr = event and event.buf or vim.api.nvim_get_current_buf()
    if not vim.api.nvim_buf_is_valid(bufnr) then
      return
    end
    local path = vim.api.nvim_buf_get_name(bufnr)
    local enabled = vim.bo[bufnr].filetype == "cpp" and path ~= "" and runner.in_dsa_folder(path)
    if enabled and M.config.keymaps then
      vim.keymap.set("n", "<leader>rr", M.run, { buffer = bufnr, desc = "Run C++ with input file or interactively" })
      vim.keymap.set("n", "<leader>ro", M.run_output, { buffer = bufnr, desc = "Run C++ interactively in a terminal" })
      vim.keymap.set("n", "<leader>rh", M.help, { buffer = bufnr, desc = "Open nvim-cpp help" })
      vim.keymap.set("n", "<leader>ri", platforms.import_samples, { buffer = bufnr, desc = "Import platform sample tests" })
      vim.keymap.set("n", "<leader>rs", platforms.copy_submission, { buffer = bufnr, desc = "Copy platform submission" })
      vim.keymap.set("n", "<leader>rp", platforms.workspace_prompt, { buffer = bufnr, desc = "Create a platform problem workspace" })
      vim.keymap.set("n", "<leader>rt", M.test, { buffer = bufnr, desc = "Run C++ sample test" })
      if M.config.cases_keymap then
        vim.keymap.set("n", M.config.cases_keymap, test_groups.manage, { buffer = bufnr, desc = "Manage C++ sample tests" })
      end
      vim.keymap.set("n", "<leader>cpw", M.stopwatch, { buffer = bufnr, desc = "Start/stop DSA stopwatch" })
      vim.keymap.set("n", "<leader>cpt", M.timer, { buffer = bufnr, desc = "Start DSA countdown timer" })
      vim.keymap.set("n", "<leader>cpr", M.reset_timer, { buffer = bufnr, desc = "Reset DSA countdown timer" })
    else
      pcall(vim.keymap.del, "n", "<leader>rr", { buffer = bufnr })
      pcall(vim.keymap.del, "n", "<leader>ro", { buffer = bufnr })
      pcall(vim.keymap.del, "n", "<leader>rh", { buffer = bufnr })
      pcall(vim.keymap.del, "n", "<leader>ri", { buffer = bufnr })
      pcall(vim.keymap.del, "n", "<leader>rs", { buffer = bufnr })
      pcall(vim.keymap.del, "n", "<leader>rp", { buffer = bufnr })
      pcall(vim.keymap.del, "n", "<leader>rt", { buffer = bufnr })
      if M.config.cases_keymap then
        pcall(vim.keymap.del, "n", M.config.cases_keymap, { buffer = bufnr })
      end
      pcall(vim.keymap.del, "n", "<leader>cpw", { buffer = bufnr })
      pcall(vim.keymap.del, "n", "<leader>cpt", { buffer = bufnr })
      pcall(vim.keymap.del, "n", "<leader>cpr", { buffer = bufnr })
    end
  end

  vim.api.nvim_create_autocmd({ "BufEnter", "FileType" }, { group = group, callback = update_buffer_maps })
  vim.api.nvim_create_autocmd("BufNewFile", {
    group = group,
    pattern = "*.cpp",
    callback = templates.on_new_file,
  })
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) then update_buffer_maps({ buf = bufnr }) end
  end

  if M.config.dev_mode then
    vim.api.nvim_create_autocmd("BufWritePost", {
      group = group,
      callback = function(event)
        local file = vim.fn.fnamemodify(event.file, ":p")
        local module_dir = plugin_root .. "/lua/nvim-cpp/"
        if file:sub(1, #module_dir) == module_dir and file:match("%.lua$") then
          vim.schedule(M.reload)
        end
      end,
    })
  end
end

return M
