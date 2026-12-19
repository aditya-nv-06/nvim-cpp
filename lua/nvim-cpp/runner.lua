local compiler = require("nvim-cpp.compiler")
local display = require("nvim-cpp.display")
local fixtures = require("nvim-cpp.fixtures")
local M = { config = {} }
local active_process
local active_terminal
local active_is_test = false
local stop_requested = false

function M.setup(config)
  M.config = config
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

local read_for_source = fixtures.read_for_source
local split_input_cases = fixtures.split_input_cases
local split_expected_cases = fixtures.split_expected_cases
local test_cases = fixtures.test_cases
local source_fixture = fixtures.source_fixture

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

-- Compile and run with empty stdin, always showing captured stdout and stderr.
-- This is useful for programs that do not use the sample input/output fixture.
function M.run_output()
  if active_process or active_terminal then
    vim.notify("A C++ program is already running; stop it before starting another", vim.log.levels.WARN, { title = "C++ practice" })
    return
  end
  stop_requested = false
  local source = source_path()
  if not source then return end

  local cwd = vim.fn.fnamemodify(source, ":h")
  compiler.build(source, function(binary, build_cwd)
    run_with_input(binary, build_cwd or cwd, "", function(result)
      display.output(result.stdout, result.stderr, result.code, result.timed_out)
    end)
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

M.in_dsa_folder = in_dsa_folder
return M
