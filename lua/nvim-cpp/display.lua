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
  return vim.api.nvim_get_current_buf()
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

function M.interactive(binary, cwd, on_exit)
  vim.cmd("botright 15new")
  local buf = vim.api.nvim_get_current_buf()
  local win = vim.api.nvim_get_current_win()
  vim.bo[buf].bufhidden = "hide"
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = "no"
  vim.wo[win].winfixheight = true
  local source_name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t")
  if source_name ~= "" then
    pcall(vim.api.nvim_buf_set_name, buf, "C++ interactive: " .. source_name)
  end
  vim.keymap.set({ "n", "t" }, "q", function()
    if vim.api.nvim_buf_is_valid(buf) then
      local terminal_job = vim.b[buf].terminal_job_id
      if terminal_job and vim.fn.jobwait({ terminal_job }, 0)[1] == -1 then
        vim.fn.jobstop(terminal_job)
      end
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
  end, { buffer = buf, silent = true, desc = "Stop and close C++ terminal" })
  local job = vim.fn.termopen({ binary }, {
    cwd = cwd,
    on_exit = function()
      vim.schedule(function()
        vim.fn.delete(binary)
        if on_exit then on_exit() end
      end)
    end,
  })
  if job <= 0 then
    vim.fn.delete(binary)
    vim.notify("Could not start the program", vim.log.levels.ERROR, { title = "C++ practice" })
    return
  end
  vim.cmd("startinsert")
  return job
end

function M.output(stdout, stderr, code, timed_out)
  local lines = { "Exit code: " .. code, "", "Output:" }
  if timed_out then table.insert(lines, 1, "Program timed out") end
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

  local diagnostics = {}
  for _, line in ipairs(vim.split((result.stderr or "") .. "\n" .. (result.stdout or ""), "\n", { plain = true })) do
    local path, row, col, message = line:match("^(.+):(%d+):(%d+):%s*(.*)$")
    if path and (message:match("error:") or message:match("warning:")) then
      table.insert(diagnostics, {
        filename = path:sub(1, 1) == "/" and path or (vim.fn.fnamemodify(source, ":h") .. "/" .. path),
        lnum = tonumber(row), col = tonumber(col), text = message,
        type = message:match("error:") and "E" or "W",
      })
    end
  end
  local diagnostic_lines = {}
  if #diagnostics > 0 then
    table.insert(lines, "")
    table.insert(lines, "Compiler diagnostics (press Enter on a line to jump):")
    for index, diagnostic in ipairs(diagnostics) do
      lines[#lines + 1] = string.format("%s:%d:%d: %s", diagnostic.filename, diagnostic.lnum, diagnostic.col, diagnostic.text)
      diagnostic_lines[#lines] = index
    end
  end

  local source_win = vim.fn.bufwinid(vim.fn.bufnr(source))
  vim.notify("Compilation failed; see the compiler and diagnostics panel", vim.log.levels.ERROR, { title = "C++ practice" })
  local panel = show("compiler errors", lines)
  if #diagnostics > 0 then
    vim.fn.setqflist({}, "r", { title = "C++ compiler diagnostics", items = diagnostics })
    vim.keymap.set("n", "<CR>", function()
      local diagnostic_index = diagnostic_lines[vim.api.nvim_win_get_cursor(0)[1]]
      local diagnostic = diagnostic_index and diagnostics[diagnostic_index]
      if not diagnostic then return end
      local target_win = source_win ~= -1 and vim.api.nvim_win_is_valid(source_win) and source_win or vim.api.nvim_get_current_win()
      vim.api.nvim_set_current_win(target_win)
      vim.cmd("edit " .. vim.fn.fnameescape(diagnostic.filename))
      vim.api.nvim_win_set_cursor(target_win, { diagnostic.lnum, math.max(0, diagnostic.col - 1) })
      vim.cmd("normal! zz")
    end, { buffer = panel, silent = true, desc = "Jump to compiler diagnostic" })
  end
end

local function first_difference(expected, actual)
  local expected_lines = vim.split(normalize(expected or ""), "\n", { plain = true })
  local actual_lines = vim.split(normalize(actual or ""), "\n", { plain = true })
  for index = 1, math.max(#expected_lines, #actual_lines) do
    if expected_lines[index] ~= actual_lines[index] then
      return index, expected_lines[index], actual_lines[index]
    end
  end
end

local function highlight_first_difference(expected_buf, actual_buf, expected, actual, expected_start, actual_start)
  local line = first_difference(expected, actual)
  if not line then return end
  local namespace = vim.api.nvim_create_namespace("nvim-cpp-diff")
  local expected_count = #vim.api.nvim_buf_get_lines(expected_buf, 0, -1, false)
  local actual_count = #vim.api.nvim_buf_get_lines(actual_buf, 0, -1, false)
  if expected_start + line - 1 <= expected_count then
    vim.api.nvim_buf_add_highlight(expected_buf, namespace, "DiffDelete", expected_start + line - 2, 0, -1)
  end
  if actual_start + line - 1 <= actual_count then
    vim.api.nvim_buf_add_highlight(actual_buf, namespace, "DiffAdd", actual_start + line - 2, 0, -1)
  end
end

function M.compare(expected, actual, stderr, code, timed_out)
  if timed_out then
    return { total = 1, passed = 0, failures = { { details = {
      expected = expected, actual = actual or "", stderr = stderr or "", error = "Program timed out",
    } } } }
  end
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
  local line, expected_line, actual_line = first_difference(expected, actual_output)
  return {
    total = 1,
    passed = 0,
    failures = { { details = {
      expected = expected,
      actual = actual_output,
      error = string.format("First difference at line %d (expected %s, got %s)", line,
        expected_line == nil and "<end of output>" or string.format("%q", expected_line),
        actual_line == nil and "<end of output>" or string.format("%q", actual_line)),
    } } },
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
  local difference_marks = {}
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
    local expected_start, actual_start = #expected_lines + 1, #actual_lines + 1
    append_text(expected_lines, detail.expected or "<missing expected output>")
    if detail.error then
      table.insert(actual_lines, detail.error)
    end
    append_text(actual_lines, detail.actual or "<missing actual output>")
    if not result.passed and first_difference(detail.expected, detail.actual) then
      table.insert(difference_marks, { expected = detail.expected, actual = detail.actual, expected_start = expected_start, actual_start = actual_start })
    end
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

  vim.cmd("vnew")
  local actual_buf = vim.api.nvim_get_current_buf()
  fill_buffer(actual_buf, "C++ program output", actual_lines)
  for _, mark in ipairs(difference_marks) do
    highlight_first_difference(expected_buf, actual_buf, mark.expected, mark.actual, mark.expected_start, mark.actual_start)
  end
end

function M.test_summary(passed, total, failures, results, source_name)
  local failed = total - passed
  local level = failed == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
  vim.notify(string.format("Tests: %d/%d passed, %d failed", passed, total, failed), level, { title = "C++ practice" })
  show_comparison(passed, total, failures, results, source_name)
end

return M
