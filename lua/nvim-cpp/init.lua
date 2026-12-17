local compiler = require("nvim-cpp.compiler")
local display = require("nvim-cpp.display")
local M = {}
M.config = {
  dsa_directory_pattern = "^dsa",
  keymaps = true,
  cases_keymap = "<leader>rC",
  cpp_boilerplate = true,
  cpp_template_path = nil,
  cpp_templates = {},
  run_timeout = 5,
  compiler = nil,
  standard = "c++17",
  optimization = "-O2",
  extra_flags = { "-pipe", "-Wall", "-Wextra" },
}
local stopwatch_started
local countdown_timer
local countdown_deadline
local countdown_duration_ms
local status_refresh_pending = false
local active_process
local active_terminal
local active_is_test = false
local stop_requested = false

local function refresh_statusline()
  vim.cmd("redrawstatus")
  if status_refresh_pending or (not stopwatch_started and not countdown_deadline) then
    return
  end
  status_refresh_pending = true
  vim.defer_fn(function()
    status_refresh_pending = false
    refresh_statusline()
  end, 1000)
end

function M.statusline()
  if countdown_deadline then
    local remaining = math.max(0, math.ceil((countdown_deadline - vim.uv.hrtime()) / 1000000000))
    return string.format("󱎫 %02d:%02d", math.floor(remaining / 60), remaining % 60)
  end
  if stopwatch_started then
    local elapsed = math.floor((vim.uv.hrtime() - stopwatch_started) / 1000000000)
    return string.format("󱎫 %02d:%02d:%02d", math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, elapsed % 60)
  end
  return ""
end

function M.stopwatch()
  if stopwatch_started then
    local elapsed = math.floor((vim.uv.hrtime() - stopwatch_started) / 1000000000)
    stopwatch_started = nil
    vim.notify(string.format("Stopwatch: %02d:%02d:%02d", math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, elapsed % 60), vim.log.levels.INFO, { title = "DSA" })
    refresh_statusline()
  else
    stopwatch_started = vim.uv.hrtime()
    vim.notify("Stopwatch started", vim.log.levels.INFO, { title = "DSA" })
    refresh_statusline()
  end
end

function M.timer()
  local answer = vim.fn.input("Timer duration in minutes: ")
  local minutes = tonumber(answer)
  if not minutes or minutes <= 0 then
    vim.notify("Enter a positive number of minutes (decimals are allowed)", vim.log.levels.WARN, { title = "DSA timer" })
    return
  end
  if countdown_timer then
    countdown_timer:stop()
    countdown_timer:close()
  end
  local duration_ms = math.max(1, math.floor(minutes * 60 * 1000))
  countdown_duration_ms = duration_ms
  countdown_deadline = vim.uv.hrtime() + duration_ms * 1000000
  countdown_timer = vim.uv.new_timer()
  countdown_timer:start(duration_ms, 0, function()
    countdown_timer:close()
    countdown_timer = nil
    countdown_deadline = nil
    vim.schedule(function()
      vim.notify("Time is up!", vim.log.levels.WARN, { title = "DSA timer", timeout = 0 })
      refresh_statusline()
    end)
  end)
  vim.notify(string.format("Timer started for %.2g minute(s)", minutes), vim.log.levels.INFO, { title = "DSA timer" })
  refresh_statusline()
end

function M.reset_timer()
  if not countdown_duration_ms then
    vim.notify("Start a DSA timer first", vim.log.levels.WARN, { title = "DSA timer" })
    return
  end
  if countdown_timer then
    countdown_timer:stop()
    countdown_timer:close()
  end
  countdown_deadline = vim.uv.hrtime() + countdown_duration_ms * 1000000
  countdown_timer = vim.uv.new_timer()
  countdown_timer:start(countdown_duration_ms, 0, function()
    countdown_timer:close()
    countdown_timer = nil
    countdown_deadline = nil
    vim.schedule(function()
      vim.notify("Time is up!", vim.log.levels.WARN, { title = "DSA timer", timeout = 0 })
      refresh_statusline()
    end)
  end)
  vim.notify("Timer reset", vim.log.levels.INFO, { title = "DSA timer" })
  refresh_statusline()
end

local function in_dsa_folder(path)
  if not M.config.dsa_directory_pattern then
    return true
  end
  local dir = vim.fn.fnamemodify(path, ":p:h")
  while dir and dir ~= "" do
    if vim.fn.fnamemodify(dir, ":t"):lower():match(M.config.dsa_directory_pattern) then
      return true
    end
    local parent = vim.fn.fnamemodify(dir, ":h")
    if parent == dir then
      break
    end
    dir = parent
  end
  return false
end

local function source_path()
  local path = vim.api.nvim_buf_get_name(0)
  if path == "" or vim.bo.filetype ~= "cpp" then
    vim.notify("Open a saved C++ file first", vim.log.levels.ERROR, { title = "C++ practice" })
    return nil
  end
  if not in_dsa_folder(path) then
    vim.notify("The C++ practice runner is disabled outside the configured practice folders", vim.log.levels.ERROR, { title = "C++ practice" })
    return nil
  end
  vim.cmd("silent update")
  return path
end

local function read_for_source(path, source_name)
  local lines = vim.fn.readfile(path, "b")
  local has_source_sections = false
  for _, line in ipairs(lines) do
    local section = line:match("^%[([^%]]+)%]$")
    if section and section:lower():match("%.cpp$") then
      has_source_sections = true
      break
    end
  end
  if not has_source_sections then
    return table.concat(lines, "\n"), true
  end

  local collecting, found, selected = false, false, {}
  for _, line in ipairs(lines) do
    local section = line:match("^%[([^%]]+)%]$")
    if section then
      if section:lower():match("%.cpp$") then
        collecting = section == source_name
        found = found or collecting
      elseif collecting then
        table.insert(selected, line)
      end
    elseif collecting then
      table.insert(selected, line)
    end
  end
  return table.concat(selected, "\n"), found
end

local function named_case_sections(content)
  local cases, current, found, errors = {}, nil, false, {}
  for _, line in ipairs(vim.split(content, "\n", { plain = true })) do
    local section = line:match("^%[([^%]]+)%]$")
    if section and section:lower():match("^test_case%d+$") then
      current = section:lower()
      if cases[current] then
        errors[current] = "Duplicate [" .. current .. "] section"
      end
      cases[current] = {}
      found = true
    elseif current then
      table.insert(cases[current], line)
    end
  end
  if not found then
    return nil
  end

  local result = {}
  for name, lines in pairs(cases) do
    while #lines > 0 and lines[1] == "" do
      table.remove(lines, 1)
    end
    while #lines > 0 and lines[#lines] == "" do
      table.remove(lines)
    end
    result[name] = table.concat(lines, "\n")
  end
  return result, errors
end

local function split_input_cases(input)
  input = input:gsub("\r\n", "\n"):gsub("\r", "\n")
  local named, errors = named_case_sections(input)
  if named then
    local cases = {}
    for name, value in pairs(named) do
      table.insert(cases, { name = name, input = value, error = errors[name] })
    end
    table.sort(cases, function(a, b)
      return tonumber(a.name:match("(%d+)$")) < tonumber(b.name:match("(%d+)$"))
    end)
    return cases
  end

  local lines = vim.split(input, "\n", { plain = true })
  local has_delimiter = vim.tbl_contains(lines, "---")
  local cases, current = {}, {}
  if has_delimiter then
    for _, line in ipairs(lines) do
      if line == "---" then
        table.insert(cases, { name = "test_case" .. (#cases + 1), input = table.concat(current, "\n") })
        current = {}
      else
        table.insert(current, line)
      end
    end
    if #current > 0 then
      table.insert(cases, { name = "test_case" .. (#cases + 1), input = table.concat(current, "\n") })
    end
  else
    local input = table.concat(lines, "\n")
    if input:match("%S") then
      cases[1] = { name = "test_case1", input = input }
    end
  end
  if #cases == 0 then
    cases[1] = { name = "test_case1", input = "" }
  end
  return cases
end

local function split_expected_cases(expected, input_cases)
  expected = expected:gsub("\r\n", "\n"):gsub("\r", "\n")
  local named, errors = named_case_sections(expected)
  if named then
    local cases, extras, input_names = {}, {}, {}
    for _, input_case in ipairs(input_cases) do
      cases[input_case.name] = named[input_case.name]
      input_names[input_case.name] = true
    end
    for name, value in pairs(named) do
      if not input_names[name] then
        table.insert(extras, { name = name, expected = value })
      end
    end
    return cases, extras, errors
  end
  if #input_cases == 1 then
    return { [input_cases[1].name] = expected }, {}, {}
  end

  local lines = vim.split(expected, "\n", { plain = true })
  local explicit = vim.tbl_contains(lines, "---")
  local blocks, current = {}, {}
  for _, line in ipairs(lines) do
    local separator = explicit and line == "---" or (not explicit and not line:match("%S"))
    if separator then
      if #current > 0 then
        table.insert(blocks, table.concat(current, "\n"))
        current = {}
      end
    else
      table.insert(current, line)
    end
  end
  if #current > 0 then
    table.insert(blocks, table.concat(current, "\n"))
  end

  if #blocks == 1 then
    local output_lines = vim.split(blocks[1], "\n", { plain = true })
    if #output_lines == #input_cases then
      blocks = output_lines
    end
  end
  local result, extras = {}, {}
  for index, input_case in ipairs(input_cases) do
    result[input_case.name] = blocks[index]
  end
  for index = #input_cases + 1, #blocks do
    table.insert(extras, { name = "test_case" .. index, expected = blocks[index] })
  end
  return result, extras, {}
end

local function test_cases(cwd)
  local cases, test_dir = {}, cwd .. "/tests"
  if vim.fn.isdirectory(test_dir) == 1 then
    for _, path in ipairs(vim.fn.globpath(test_dir, "*", false, true)) do
      if vim.fn.isdirectory(path) == 1 then
        local name = vim.fn.fnamemodify(path, ":t")
        table.insert(cases, {
          name = name,
          input = path .. "/input.txt",
          expected = path .. "/output.txt",
        })
      end
    end
    table.sort(cases, function(a, b)
      return a.name < b.name
    end)
  end

  if #cases == 0 then
    cases[1] = { name = "default", input = cwd .. "/input.txt", expected = cwd .. "/output.txt" }
  end
  return cases
end

-- Keep a compact fixture beside the code it belongs to. The markers live inside
-- a block comment, so the fixture remains valid C++ and can be copied verbatim.
local function source_fixture(source)
  local bufnr = vim.fn.bufnr(source)
  local lines = bufnr ~= -1 and vim.api.nvim_buf_is_loaded(bufnr)
      and vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    or vim.fn.readfile(source)
  local contents = table.concat(lines, "\n")
  local input, expected = contents:match("/%*%s*nvim%-cpp:input(.-)nvim%-cpp:output(.-)%*/")
  if not input or not expected then
    return nil
  end

  local function clean(section)
    local lines = vim.split(section:gsub("\r\n", "\n"), "\n", { plain = true })
    for index, line in ipairs(lines) do
      lines[index] = line:gsub("^%s*%* ?", "")
    end
    while #lines > 0 and lines[1] == "" do table.remove(lines, 1) end
    while #lines > 0 and lines[#lines] == "" do table.remove(lines) end

    local indent
    for _, line in ipairs(lines) do
      if line:match("%S") then
        local leading = #(line:match("^( *)") or "")
        indent = indent and math.min(indent, leading) or leading
      end
    end
    if indent and indent > 0 then
      for index, line in ipairs(lines) do
        lines[index] = line:sub(indent + 1)
      end
    end
    return table.concat(lines, "\n")
  end

  return clean(input), clean(expected)
end

local function run_with_input(binary, cwd, input, callback)
  local timed_out = false
  local process
  process = vim.system({ binary }, { cwd = cwd, stdin = input, text = true }, function(result)
    vim.schedule(function()
      if active_process == process then active_process = nil end
      result.timed_out = timed_out
      vim.fn.delete(binary)
      callback(result)
    end)
  end)
  active_process = process
  active_is_test = false
  local timeout = tonumber(M.config.run_timeout) or 0
  if timeout > 0 then
    vim.defer_fn(function()
      if active_process == process then
        timed_out = true
        process:kill(15)
        vim.defer_fn(function()
          if active_process == process then process:kill(9) end
        end, 150)
      end
    end, timeout * 1000)
  end
end

local function execute_test(binary, cwd, input, callback)
  local timed_out = false
  local process
  process = vim.system({ binary }, { cwd = cwd, stdin = input, text = true }, function(result)
    vim.schedule(function()
      if active_process == process then active_process = nil end
      result.timed_out = timed_out
      callback(result)
    end)
  end)
  active_process = process
  active_is_test = true
  local timeout = tonumber(M.config.run_timeout) or 0
  if timeout > 0 then
    vim.defer_fn(function()
      if active_process == process then
        timed_out = true
        process:kill(15)
        vim.defer_fn(function()
          if active_process == process then process:kill(9) end
        end, 150)
      end
    end, timeout * 1000)
  end
end

function M.stop()
  if active_process then
    if active_is_test then stop_requested = true end
    active_process:kill(15)
    vim.notify("Stopped the running C++ program", vim.log.levels.INFO, { title = "C++ practice" })
  elseif active_terminal then
    vim.fn.jobstop(active_terminal)
    vim.notify("Stopped the running C++ program", vim.log.levels.INFO, { title = "C++ practice" })
  else
    vim.notify("No C++ program is running", vim.log.levels.INFO, { title = "C++ practice" })
  end
end

local function template_lines(name)
  if name == "Built-in" then
    return {
      "#include <bits/stdc++.h>", "", "using namespace std;", "", "int main() {",
      "    ios::sync_with_stdio(false);", "    cin.tie(nullptr);", "", "    return 0;", "}",
    }
  end
  local configured = name == "Configured" and M.config.cpp_template_path or M.config.cpp_templates[name]
  local path = type(configured) == "table" and configured.path or configured
  if not path then return nil, "No template configured for " .. name end
  path = vim.fn.expand(path)
  if vim.fn.filereadable(path) ~= 1 then return nil, "C++ template file not found: " .. path end
  return vim.fn.readfile(path)
end

function M.choose_template(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local choices = { "Built-in" }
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

function M.run()
  if active_process or active_terminal then
    vim.notify("A C++ program is already running; stop it before starting another", vim.log.levels.WARN, { title = "C++ practice" })
    return
  end
  stop_requested = false
  local source = source_path()
  if not source then
    return
  end

  local cwd = vim.fn.fnamemodify(source, ":h")
  local input_path = cwd .. "/input.txt"
  local source_name = vim.fn.fnamemodify(source, ":t")
  local embedded_input = source_fixture(source)
  compiler.build(source, function(binary, cwd)
    if embedded_input then
      run_with_input(binary, cwd, embedded_input, function(result) display.output(result.stdout, result.stderr, result.code, result.timed_out) end)
    elseif vim.fn.filereadable(input_path) == 1 then
      local input, found = read_for_source(input_path, source_name)
      if not found then
        vim.fn.delete(binary)
        vim.notify("No [" .. source_name .. "] section in input.txt", vim.log.levels.ERROR, { title = "C++ practice" })
        return
      end
      run_with_input(binary, cwd, input, function(result) display.output(result.stdout, result.stderr, result.code, result.timed_out) end)
    else
      local job = display.interactive(binary, cwd, function() active_terminal = nil end)
      active_terminal = job
    end
  end)
end

function M.test()
  if active_process or active_terminal then
    vim.notify("A C++ program is already running; stop it before starting tests", vim.log.levels.WARN, { title = "C++ practice" })
    return
  end
  stop_requested = false
  local source = source_path()
  if not source then
    return
  end
  local cwd = vim.fn.fnamemodify(source, ":h")
  local fixture_cases = test_cases(cwd)
  local source_name = vim.fn.fnamemodify(source, ":t")
  local tests = {}
  local embedded_input, embedded_expected = source_fixture(source)

  if embedded_input and embedded_expected then
    local inputs = split_input_cases(embedded_input)
    local outputs, extra_outputs, output_errors = split_expected_cases(embedded_expected, inputs)
    for _, case_input in ipairs(inputs) do
      table.insert(tests, {
        name = "source comment / " .. case_input.name,
        input = case_input.input,
        expected = outputs[case_input.name],
        error = case_input.error or output_errors[case_input.name]
          or (outputs[case_input.name] == nil and "Missing matching output section" or nil),
      })
    end
    for _, extra in ipairs(extra_outputs) do
      table.insert(tests, { name = "source comment / unexpected " .. extra.name, expected = extra.expected, error = "No matching input test case" })
    end
  else
    for _, fixture in ipairs(fixture_cases) do
      if vim.fn.filereadable(fixture.input) ~= 1 or vim.fn.filereadable(fixture.expected) ~= 1 then
        table.insert(tests, {
          name = fixture.name .. " / test case 1",
          error = "Missing " .. (vim.fn.filereadable(fixture.input) ~= 1 and "input.txt" or "output.txt"),
        })
      else
        local input, has_input = read_for_source(fixture.input, source_name)
        local expected, has_expected = read_for_source(fixture.expected, source_name)
        if not has_input or not has_expected then
          table.insert(tests, {
            name = fixture.name .. " / test case 1",
            error = "Missing [" .. source_name .. "] section in " .. (not has_input and fixture.input or fixture.expected),
            expected = "Section [" .. source_name .. "]",
          })
        else
          local inputs = split_input_cases(input)
          local outputs, extra_outputs, output_errors = split_expected_cases(expected, inputs)
          for _, case_input in ipairs(inputs) do
            table.insert(tests, {
              name = fixture.name .. " / " .. case_input.name,
              input = case_input.input,
              expected = outputs[case_input.name],
              error = case_input.error
                or output_errors[case_input.name]
                or (outputs[case_input.name] == nil and "Missing matching output section" or nil),
            })
          end
          for _, extra in ipairs(extra_outputs) do
            table.insert(tests, {
              name = fixture.name .. " / unexpected " .. extra.name,
              expected = extra.expected,
              error = "No matching input test case",
            })
          end
        end
      end
    end
  end

  compiler.build(source, function(binary, cwd)
    local passed, total, failures, results, index = 0, 0, {}, {}, 1
    local function run_next()
      local test_case = tests[index]
      if stop_requested then
        stop_requested = false
        active_is_test = false
        vim.fn.delete(binary)
        display.test_summary(passed, total, failures, results, source_name)
        return
      end
      if not test_case then
        active_is_test = false
        vim.fn.delete(binary)
        display.test_summary(passed, total, failures, results, source_name)
        return
      end
      index = index + 1

      if test_case.error then
        total = total + 1
        table.insert(results, {
          name = test_case.name,
          expected = test_case.expected or "<missing expected output>",
          actual = "<not run>",
          error = test_case.error,
          passed = false,
        })
        table.insert(failures, {
          name = test_case.name,
          details = {
            expected = test_case.expected or "<missing expected output>",
            error = test_case.error,
            actual = "<not run>",
          },
        })
        run_next()
        return
      end

      execute_test(binary, cwd, test_case.input, function(result)
          local comparison = display.compare(test_case.expected, result.stdout or "", result.stderr, result.code, result.timed_out)
          passed = passed + comparison.passed
          total = total + comparison.total
          local runtime_error = comparison.failures[1] and comparison.failures[1].details.error
          table.insert(results, {
            name = test_case.name,
            expected = test_case.expected,
            actual = result.stdout or "",
            stderr = result.stderr or "",
            error = runtime_error,
            passed = comparison.passed == 1,
          })
          for _, failure in ipairs(comparison.failures) do
            table.insert(failures, {
              name = test_case.name,
              details = failure.details,
            })
          end
          run_next()
      end)
    end
    run_next()
  end)
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
  compiler.setup(M.config)
  local commands = {
    { "NvimCppRun", M.run, "Compile and run the current C++ file" },
    { "NvimCppTest", M.test, "Run sample tests for the current C++ file" },
    { "NvimCppStopwatch", M.stopwatch, "Start or stop the C++ practice stopwatch" },
    { "NvimCppTimer", M.timer, "Start a C++ practice countdown timer" },
    { "NvimCppResetTimer", M.reset_timer, "Reset the C++ practice countdown timer" },
    { "NvimCppStop", M.stop, "Stop the running C++ program" },
    { "NvimCppCases", manage_test_groups, "Create, rename, or delete sample test groups" },
    { "NvimCppTemplate", M.choose_template, "Choose a C++ starter template" },
    -- Keep the original command names as compatibility aliases.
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
      vim.api.nvim_create_user_command(command[1], command[2], { desc = command[3] })
    end
  end
  local group = vim.api.nvim_create_augroup("NvimCpp", { clear = true })
  local function update_buffer_maps(event)
    local bufnr = event and event.buf or vim.api.nvim_get_current_buf()
    if not vim.api.nvim_buf_is_valid(bufnr) then
      return
    end
    local path = vim.api.nvim_buf_get_name(bufnr)
    local enabled = vim.bo[bufnr].filetype == "cpp" and path ~= "" and in_dsa_folder(path)
    if enabled and M.config.keymaps then
      vim.keymap.set("n", "<leader>rr", M.run, { buffer = bufnr, desc = "Run C++ with input file or interactively" })
      vim.keymap.set("n", "<leader>rt", M.test, { buffer = bufnr, desc = "Run C++ sample test" })
      if M.config.cases_keymap then
        vim.keymap.set("n", M.config.cases_keymap, manage_test_groups, { buffer = bufnr, desc = "Manage C++ sample tests" })
      end
      vim.keymap.set("n", "<leader>cpw", M.stopwatch, { buffer = bufnr, desc = "Start/stop DSA stopwatch" })
      vim.keymap.set("n", "<leader>cpt", M.timer, { buffer = bufnr, desc = "Start DSA countdown timer" })
      vim.keymap.set("n", "<leader>cpr", M.reset_timer, { buffer = bufnr, desc = "Reset DSA countdown timer" })
    else
      pcall(vim.keymap.del, "n", "<leader>rr", { buffer = bufnr })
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
    callback = function(event)
      if not M.config.cpp_boilerplate or not in_dsa_folder(event.file) then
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
    end,
  })
  update_buffer_maps()
end

return M
