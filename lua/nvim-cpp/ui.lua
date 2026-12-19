local M = {}

local function entries()
  local runner = require("nvim-cpp.runner")
  local templates = require("nvim-cpp.templates")
  local platforms = require("nvim-cpp.platforms")
  local test_groups = require("nvim-cpp.test_groups")
  return {
    { title = "Run with fixture or terminal", details = "Compile and run using embedded input or input.txt. Opens a terminal when no fixture exists.", action = runner.run },
    { title = "Run interactively", details = "Compile and open a terminal for live stdin and stdout. Press q to stop and close it.", action = runner.run_output },
    { title = "Run sample tests", details = "Run the available input/output fixtures and compare expected output.", action = runner.test },
    { title = "Manage sample groups", details = "Create, rename, or delete tests/<group> directories.", action = test_groups.manage },
    { title = "Choose C++ template", details = "Choose the built-in, Codeforces, LeetCode, or a configured starter template.", action = templates.choose_template },
    { title = "Create platform workspace", details = "Create a LeetCode or Codeforces workspace from a problem URL or ID.", action = platforms.workspace_prompt },
    { title = "Import platform examples", details = "Import Codeforces sample tests or save LeetCode examples for a local harness.", action = platforms.import_samples },
    { title = "Copy submission and open problem", details = "Copy the platform submission source to the clipboard and open its problem page.", action = platforms.copy_submission },
    { title = "Open problem page", details = "Open the problem page associated with this workspace.", action = platforms.open_problem },
    { title = "Stop program", details = "Stop a running program or sample test suite.", action = runner.stop },
    { title = "Plugin help", details = "Open the nvim-cpp Neovim help page.", action = function() vim.cmd("help nvim-cpp") end },
  }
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
      title = "Action details",
      define_preview = function(self, entry)
        vim.api.nvim_buf_set_lines(self.state.bufnr, 0, -1, false, vim.split(entry.value.details, "\n", { plain = true }))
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
