package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local display = require("nvim-cpp.display")

local identical = display.compare("answer\n", "answer", "", 0)
assert(identical.passed == 1 and identical.total == 1, "equal output should pass")

local mismatch = display.compare("first\nexpected", "first\nactual", "", 0)
assert(mismatch.passed == 0, "different output should fail")
assert(mismatch.failures[1].details.error:match("line 2"), "mismatch should identify its first differing line")

local exit_failure = display.compare("answer", "answer", "", 2)
assert(exit_failure.passed == 0 and exit_failure.failures[1].details.error:match("code 2"),
  "nonzero exit should fail even when stdout matches")

local timeout_failure = display.compare("answer", "", "", -1, true)
assert(timeout_failure.passed == 0 and timeout_failure.failures[1].details.error == "Program timed out",
  "timeout should be reported as a failed test")

local plugin = require("nvim-cpp")
plugin.setup({ dsa_directory_pattern = "^dsa" })
assert(vim.fn.exists(":NvimCppCases") == 2, "test group manager command should be registered")
assert(vim.fn.exists(":NvimCppTemplate") == 2, "template picker command should be registered")
assert(vim.api.nvim_get_commands({}).NvimCppStop, "stop command should be registered")

local temp_root = vim.fn.tempname()
local dsa_dir = temp_root .. "/dsa-practice"
vim.fn.mkdir(dsa_dir, "p")
local new_source = dsa_dir .. "/starter.cpp"
vim.cmd("edit " .. vim.fn.fnameescape(new_source))
local starter = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
assert(starter:match("#include <bits/stdc%+%+%.h>") and starter:match("int main%(%)"),
  "new DSA source should receive the built-in C++ template")

local sample_path = temp_root .. "/sample.cpp"
vim.fn.writefile({ "// selected sample template" }, sample_path)
plugin.setup({ cpp_templates = { sample = sample_path } })
vim.ui.select = function(options, _, callback) callback("sample") end
vim.cmd("edit " .. vim.fn.fnameescape(dsa_dir .. "/selected.cpp"))
vim.wait(200, function()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)[1] == "// selected sample template"
end)
assert(vim.api.nvim_buf_get_lines(0, 0, -1, false)[1] == "// selected sample template",
  "new DSA source should use the selected configured template")
vim.fn.delete(temp_root, "rf")

print("nvim-cpp integration checks passed")
vim.cmd("qa!")
