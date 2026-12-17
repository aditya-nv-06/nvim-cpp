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

function M.compiler_error(source, compiler, result)
  local lines = {
    "Compilation failed: " .. vim.fn.fnamemodify(source, ":t"),
    "Compiler: " .. compiler,
    "Exit code: " .. tostring(result.code),
    "",
  }
  if result.stderr and result.stderr ~= "" then
    table.insert(lines, "Compiler errors:")
    append_text(lines, result.stderr)
  end
  if result.stdout and result.stdout ~= "" then
    if #lines > 4 then
      table.insert(lines, "")
    end
    table.insert(lines, "Compiler output:")
    append_text(lines, result.stdout)
  end
  if #lines == 4 then
    table.insert(lines, "No compiler output was returned.")
  end

  vim.notify("Compilation failed; see the compiler output window", vim.log.levels.ERROR, { title = "C++ practice" })
  show("compiler errors", lines)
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

local function fill_buffer(bufnr, name, lines, filetype)
  vim.bo[bufnr].modifiable = true
  vim.api.nvim_buf_set_name(bufnr, name)
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  vim.bo[bufnr].buftype = "nofile"
  vim.bo[bufnr].bufhidden = "delete"
  vim.bo[bufnr].swapfile = false
  vim.bo[bufnr].filetype = filetype or "text"
  vim.bo[bufnr].modifiable = false
  vim.keymap.set("n", "q", function()
    for _, result_name in ipairs({ "C++ expected output", "C++ program output" }) do
      local result_buf = vim.fn.bufnr(result_name)
      if result_buf ~= -1 and vim.api.nvim_buf_is_valid(result_buf) then
        local window = vim.fn.bufwinid(result_buf)
        if window ~= -1 and vim.api.nvim_win_is_valid(window) then
          pcall(vim.api.nvim_win_close, window, false)
        else
          pcall(vim.api.nvim_buf_delete, result_buf, { force = true })
        end
      end
    end
  end, { buffer = bufnr, silent = true, desc = "Close C++ test results" })
end

local function close_result_views()
  for _, name in ipairs({ "C++ expected output", "C++ program output" }) do
    local bufnr = vim.fn.bufnr(name)
    if bufnr ~= -1 and vim.api.nvim_buf_is_valid(bufnr) then
      local window = vim.fn.bufwinid(bufnr)
      if window ~= -1 and vim.api.nvim_win_is_valid(window) then
        pcall(vim.api.nvim_win_close, window, false)
      else
        pcall(vim.api.nvim_buf_delete, bufnr, { force = true })
      end
    end
  end
end

local function show_comparison(passed, total, failures, results, source_name)
  local summary = string.format("Test cases: %d | Passed: %d | Failed: %d", total, passed, total - passed)
  local expected_lines = {
    string.format("%s | %s", source_name or "unknown", summary),
    "EXPECTED OUTPUT (from source comment or fixture)",
    "",
  }
  local actual_lines = {
    string.format("%s | %s", source_name or "unknown", summary),
    "ACTUAL PROGRAM OUTPUT (captured stdout)",
    "",
  }
  if total > 0 and #failures == 0 then
    table.insert(expected_lines, "All test cases passed.")
    table.insert(actual_lines, "All test cases passed.")
  end
  for _, result in ipairs(results or failures) do
    local detail = result.details or result
    local status = result.passed and "PASS" or "FAIL"
    local heading = status .. " | Test case: " .. (result.name or "unknown")
    vim.list_extend(expected_lines, { heading, string.rep("-", 36) })
    vim.list_extend(actual_lines, { heading, string.rep("-", 36) })
    table.insert(expected_lines, "EXPECTED VALUE:")
    table.insert(actual_lines, "ACTUAL VALUE:")
    append_text(expected_lines, detail.expected or "<missing expected output>")
    if detail.error then
      table.insert(actual_lines, detail.error)
    end
    append_text(actual_lines, detail.actual or "<missing actual output>")
    if detail.stderr and detail.stderr ~= "" then
      vim.list_extend(actual_lines, { "", "stderr:" })
      append_text(actual_lines, detail.stderr)
    end
    table.insert(expected_lines, "")
    table.insert(actual_lines, "")
  end

  close_result_views()

  vim.cmd("botright 16new")
  local expected_buf = vim.api.nvim_get_current_buf()
  fill_buffer(expected_buf, "C++ expected output", expected_lines)

  vim.cmd("vsplit")
  local actual_buf = vim.api.nvim_get_current_buf()
  fill_buffer(actual_buf, "C++ program output", actual_lines)
end

function M.test_summary(passed, total, failures, results, source_name)
  local failed = total - passed
  local level = failed == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
  vim.notify(string.format("Tests: %d/%d passed, %d failed", passed, total, failed), level, { title = "C++ practice" })
  show_comparison(passed, total, failures, results, source_name)
end

return M
