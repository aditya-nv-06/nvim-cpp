local M = {}

local function show(title, lines, filetype)
  vim.cmd("botright 12new")
  vim.bo.buftype = "nofile"
  vim.bo.bufhidden = "wipe"
  vim.bo.swapfile = false
  vim.api.nvim_buf_set_name(0, "C++ " .. title .. " " .. vim.api.nvim_get_current_buf())
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.filetype = filetype or "text"
  vim.bo.modifiable = false
end

local function append_text(lines, value)
  value = value == nil and "" or value
  value = value == "" and "<empty>" or value
  vim.list_extend(lines, vim.split(value, "\n", { plain = true }))
end

local function normalize(output)
  output = output:gsub("\r\n", "\n"):gsub("\r", "\n")
  local lines = vim.split(output, "\n", { plain = true })
  for index, line in ipairs(lines) do
    lines[index] = line:gsub("[ \t]+$", "")
  end
  while #lines > 0 and lines[#lines] == "" do
    table.remove(lines)
  end
  return table.concat(lines, "\n")
end

function M.interactive(binary, cwd)
  vim.cmd("botright 12new")
  vim.bo.bufhidden = "wipe"
  local job = vim.fn.termopen({ binary }, {
    cwd = cwd,
    on_exit = function()
      vim.schedule(function()
        vim.fn.delete(binary)
      end)
    end,
  })
  if job <= 0 then
    vim.fn.delete(binary)
    vim.notify("Could not start the program", vim.log.levels.ERROR, { title = "C++ practice" })
    return
  end
  vim.cmd("startinsert")
end

function M.output(stdout, stderr, code)
  local lines = { "Exit code: " .. code, "", "Output:" }
  append_text(lines, stdout or "")
  if stderr and stderr ~= "" then
    vim.list_extend(lines, { "", "stderr:" })
    append_text(lines, stderr)
  end
  show("run output", lines)
end

function M.compare(expected, actual, stderr, code)
  if code ~= 0 then
    return {
      total = 1,
      passed = 0,
      failures = { {
        details = {
          expected = expected,
          error = "Program exited with code " .. code,
          actual = actual or "",
          stderr = stderr or "",
        },
      } },
    }
  end

  local actual_output = actual or ""
  if normalize(actual_output) == normalize(expected) then
    return { total = 1, passed = 1, failures = {} }
  end
  return {
    total = 1,
    passed = 0,
    failures = { { details = { expected = expected, actual = actual_output } } },
  }
end

local function fill_buffer(bufnr, name, lines)
  vim.bo[bufnr].modifiable = true
  vim.api.nvim_buf_set_name(bufnr, name)
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  vim.bo[bufnr].buftype = "nofile"
  vim.bo[bufnr].bufhidden = "delete"
  vim.bo[bufnr].swapfile = false
  vim.bo[bufnr].filetype = "diff"
  vim.bo[bufnr].modifiable = false
end

local function show_comparison(passed, total, failures, results, source_name)
  local summary = string.format("Test cases: %d | Passed: %d | Failed: %d", total, passed, total - passed)
  local lines = { "Source: " .. (source_name or "unknown"), summary, "" }
  if total > 0 and #failures == 0 then
    table.insert(lines, "All test cases passed.")
  end
  for _, result in ipairs(results or failures) do
    local detail = result.details or result
    local status = result.passed and "PASS" or "FAIL"
    vim.list_extend(lines, { status .. " | Test case: " .. (result.name or "unknown"), string.rep("-", 36), "Expected:" })
    append_text(lines, detail.expected or "<missing expected output>")
    table.insert(lines, "")
    if detail.error then
      table.insert(lines, detail.error)
    end
    table.insert(lines, "Actual:")
    append_text(lines, detail.actual or "<missing actual output>")
    if detail.stderr and detail.stderr ~= "" then
      vim.list_extend(lines, { "", "stderr:" })
      append_text(lines, detail.stderr)
    end
    table.insert(lines, "")
  end

  local name = "C++ test results"
  local bufnr = vim.fn.bufnr(name)
  if bufnr == -1 or not vim.api.nvim_buf_is_valid(bufnr) then
    vim.cmd("botright 16new")
    bufnr = vim.api.nvim_get_current_buf()
  else
    local window = vim.fn.bufwinid(bufnr)
    if window ~= -1 then
      vim.api.nvim_set_current_win(window)
    else
      vim.cmd("botright 16split")
      vim.api.nvim_win_set_buf(0, bufnr)
    end
  end
  fill_buffer(bufnr, name, lines)
end

function M.test_summary(passed, total, failures, results, source_name)
  local failed = total - passed
  local level = failed == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
  vim.notify(string.format("Tests: %d/%d passed, %d failed", passed, total, failed), level, { title = "C++ practice" })
  show_comparison(passed, total, failures, results, source_name)
end

return M
