local M = {}

local function manage_test_groups()
  local cwd = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":h")
  local root = cwd .. "/tests"
  local function groups()
    local found = {}
    for _, path in ipairs(vim.fn.globpath(root, "*", false, true)) do
      if vim.fn.isdirectory(path) == 1 then table.insert(found, vim.fn.fnamemodify(path, ":t")) end
    end
    table.sort(found)
    return found
  end
  vim.ui.select({ "Add group", "Rename group", "Delete group" }, { prompt = "Manage sample test groups:" }, function(action)
    if not action then return end
    if action == "Add group" then
      vim.ui.input({ prompt = "New group name: " }, function(name)
        if not name or name == "" then return end
        if not name:match("^[%w _%-]+$") then
          vim.notify("Use only letters, numbers, spaces, underscores, or hyphens in group names", vim.log.levels.ERROR, { title = "C++ practice" })
          return
        end
        local path = root .. "/" .. name
        if vim.fn.isdirectory(path) == 1 then
          vim.notify("Test group already exists: " .. name, vim.log.levels.WARN, { title = "C++ practice" })
          return
        end
        vim.fn.mkdir(path, "p")
        vim.fn.writefile({}, path .. "/input.txt")
        vim.fn.writefile({}, path .. "/output.txt")
        vim.notify("Created test group " .. name, vim.log.levels.INFO, { title = "C++ practice" })
      end)
      return
    end
    local available = groups()
    if #available == 0 then
      vim.notify("No test groups to manage", vim.log.levels.INFO, { title = "C++ practice" })
      return
    end
    vim.ui.select(available, { prompt = action .. ":" }, function(name)
      if not name then return end
      local old = root .. "/" .. name
      if action == "Rename group" then
        vim.ui.input({ prompt = "Rename " .. name .. " to: ", default = name }, function(new_name)
          if not new_name or new_name == "" or new_name == name then return end
          if not new_name:match("^[%w _%-]+$") or vim.fn.isdirectory(root .. "/" .. new_name) == 1 then
            vim.notify("Invalid name or destination already exists", vim.log.levels.ERROR, { title = "C++ practice" })
            return
          end
          local ok = vim.fn.rename(old, root .. "/" .. new_name)
          vim.notify(ok == 0 and ("Renamed test group to " .. new_name) or "Could not rename test group",
            ok == 0 and vim.log.levels.INFO or vim.log.levels.ERROR, { title = "C++ practice" })
        end)
      else
        vim.ui.select({ "Cancel", "Delete " .. name }, { prompt = "Delete this test group and its files?" }, function(confirm)
          if confirm ~= "Delete " .. name then return end
          vim.fn.delete(old, "rf")
          vim.notify("Deleted test group " .. name, vim.log.levels.INFO, { title = "C++ practice" })
        end)
      end
    end)
  end)
end

M.manage = manage_test_groups
return M
