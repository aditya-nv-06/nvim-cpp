local M = {}

local function entries()
  local runner = require("nvim-cpp.runner")
  local templates = require("nvim-cpp.templates")
  local platforms = require("nvim-cpp.platforms")
  local test_groups = require("nvim-cpp.test_groups")
  return {
    { title = "Run with fixture or terminal", keymap = "<leader>rr (C++ buffer)", command = ":NvimCppRun", description = "Compile and run using embedded input or input.txt. Opens an interactive terminal when no fixture exists.", action = runner.run },
    { title = "Run interactively", keymap = "<leader>ro (C++ buffer)", command = ":NvimCppRunOutput", description = "Compile and run in a terminal with live stdin and stdout. Press q in the terminal to stop and close it.", action = runner.run_output },
    { title = "Run sample tests", keymap = "<leader>rt (C++ buffer)", command = ":NvimCppTest", description = "Run available input and expected-output fixtures, then show comparison results.", action = runner.test },
    { title = "Manage sample groups", keymap = "<leader>rC (C++ buffer)", command = ":NvimCppCases", description = "Create, rename, or delete test groups under tests/<group>.", action = test_groups.manage },
    { title = "Choose C++ template", keymap = "—", command = ":NvimCppTemplate", description = "Choose the built-in, Codeforces, LeetCode, or a configured starter template.", action = templates.choose_template },
    { title = "Create platform workspace", keymap = "<leader>rp (C++ buffer)", command = ":NvimCppWorkspace {leetcode|codeforces} {URL or ID}", description = "Create and open a problem workspace. The picker asks for platform and problem URL or ID.", action = platforms.workspace_prompt },
    { title = "Import platform examples", keymap = "<leader>ri (C++ buffer)", command = ":NvimCppImportSamples [URL]", description = "Import Codeforces samples as runnable test groups. LeetCode examples are saved to examples.txt for adapting to a local harness. Requires curl.", action = platforms.import_samples },
    { title = "Copy submission and open problem", keymap = "<leader>rs (C++ buffer)", command = ":NvimCppSubmit", description = "Copy the current Codeforces source or LeetCode solution.hpp to the clipboard, then open its problem page.", action = platforms.copy_submission },
    { title = "Open problem page", keymap = "—", command = ":NvimCppOpenProblem", description = "Open the current workspace's problem page in the system browser.", action = platforms.open_problem },
    { title = "Stop program", keymap = "—", command = ":NvimCppStop", description = "Stop a running program or cancel the remaining sample tests.", action = runner.stop },
    { title = "Plugin help", keymap = "—", command = ":NvimCppHelp", description = "Open the nvim-cpp Neovim help page.", action = function() vim.cmd("help nvim-cpp") end },
  }
end

local function wrap(text, width)
  local lines = {}
  for paragraph in text:gmatch("[^\n]+") do
    local line = ""
    for word in paragraph:gmatch("%S+") do
      if line ~= "" and #line + #word + 1 > width then
        lines[#lines + 1] = line
        line = word
      else
        line = line == "" and word or (line .. " " .. word)
      end
    end
    if line ~= "" then lines[#lines + 1] = line end
  end
  return lines
end

local function reference_lines(item)
  local lines = {
    "# " .. item.title,
    "",
    "## Keymap",
    item.keymap or "—",
    "",
    "## Command",
    item.command or "—",
    "",
    "## What it does",
  }
  vim.list_extend(lines, wrap(item.description or "", 56))
  if item.note then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## Note"
    vim.list_extend(lines, wrap(item.note, 56))
  end
  return lines
end

local function native_select(items)
  local ok, err = pcall(vim.ui.select, items, {
    prompt = "nvim-cpp actions:",
    format_item = function(item) return item.title end,
  }, function(item)
    if item then item.action() end
  end)
  if not ok then
    local labels = { "nvim-cpp actions:" }
    for index, item in ipairs(items) do labels[#labels + 1] = string.format("%d. %s", index, item.title) end
    local choice = vim.fn.inputlist(labels)
    if choice > 0 and items[choice] then items[choice].action() end
  end
end

local function telescope_select(items)
  local pickers = require("telescope.pickers")
  local finders = require("telescope.finders")
  local conf = require("telescope.config").values
  local previewers = require("telescope.previewers")
  local actions = require("telescope.actions")
  local action_state = require("telescope.actions.state")

  pickers.new({}, {
    prompt_title = "nvim-cpp",
    finder = finders.new_table({
      results = items,
      entry_maker = function(item)
        return { value = item, display = item.title, ordinal = item.title }
      end,
    }),
    sorter = conf.generic_sorter({}),
    previewer = previewers.new_buffer_previewer({
      title = "Reference",
      define_preview = function(self, entry)
        local bufnr = self.state.bufnr
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, reference_lines(entry.value))
        vim.bo[bufnr].filetype = "markdown"
      end,
    }),
    attach_mappings = function(prompt_bufnr)
      actions.select_default:replace(function()
        local selected = action_state.get_selected_entry()
        actions.close(prompt_bufnr)
        if selected and selected.value and selected.value.action then
          vim.schedule(selected.value.action)
        end
      end)
      return true
    end,
  }):find()
end

function M.open()
  local items = entries()
  local ok, err = pcall(telescope_select, items)
  if ok then return end
  if package.loaded["telescope"] or package.loaded["telescope.pickers"] then
    vim.notify("Telescope dashboard failed: " .. tostring(err), vim.log.levels.WARN, { title = "nvim-cpp" })
  end
  native_select(items)
end

return M
