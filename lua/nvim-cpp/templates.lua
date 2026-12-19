local M = { config = {} }

function M.setup(config)
  M.config = config
end

local function template_lines(name)
  if name == "Built-in" or name == "Codeforces" then
    return {
      "#include <bits/stdc++.h>", "", "using namespace std;", "", "int main() {",
      "    ios::sync_with_stdio(false);", "    cin.tie(nullptr);", "", "    return 0;", "}", "",
      "/* nvim-cpp:input", " *", " * nvim-cpp:output", " *", " */",
    }
  end
  if name == "LeetCode Solution" then
    return {
      "#pragma once", "", "#include <bits/stdc++.h>", "using namespace std;", "", "class Solution {", "public:",
      "    // Add the method required by the problem here.", "};",
    }
  end
  local configured = name == "Configured" and M.config.cpp_template_path or M.config.cpp_templates[name]
  local path = type(configured) == "table" and configured.path or configured
  if not path then return nil, "No template configured for " .. name end
  path = vim.fn.expand(path)
  if vim.fn.filereadable(path) ~= 1 then return nil, "C++ template file not found: " .. path end
  return vim.fn.readfile(path)
end

function M.template_lines(name)
  return template_lines(name)
end

function M.choose_template(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local choices = { "Built-in", "Codeforces", "LeetCode Solution" }
  if M.config.cpp_template_path then table.insert(choices, "Configured") end
  for name in pairs(M.config.cpp_templates or {}) do table.insert(choices, name) end
  table.sort(choices, function(a, b)
    if a == "Built-in" then return true end
    if b == "Built-in" then return false end
    return a < b
  end)
  vim.ui.select(choices, { prompt = "Choose C++ template:" }, function(choice)
    if not choice or not vim.api.nvim_buf_is_valid(bufnr) then return end
    local lines, err = template_lines(choice)
    if not lines then
      vim.notify(err, vim.log.levels.ERROR, { title = "C++ practice" })
      return
    end
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
    vim.bo[bufnr].modified = true
  end)
end

function M.on_new_file(event)
  if not M.config.cpp_boilerplate or not require("nvim-cpp.runner").in_dsa_folder(event.file) then
    return
  end
  if next(M.config.cpp_templates or {}) then
    vim.schedule(function() M.choose_template(event.buf) end)
    return
  end
  local template = template_lines("Built-in")
  local template_path = M.config.cpp_template_path
  if template_path then
    template_path = vim.fn.expand(template_path)
    if vim.fn.filereadable(template_path) == 1 then
      template = vim.fn.readfile(template_path)
    else
      vim.notify("C++ template file not found: " .. template_path, vim.log.levels.WARN, { title = "C++ practice" })
    end
  end
  vim.api.nvim_buf_set_lines(event.buf, 0, -1, false, template)
end

return M
