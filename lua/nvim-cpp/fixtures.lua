local M = {}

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

  input, expected = clean(input), clean(expected)
  if input == "" and expected == "" then
    return nil
  end
  return input, expected
end

M.read_for_source = read_for_source
M.split_input_cases = split_input_cases
M.split_expected_cases = split_expected_cases
M.test_cases = test_cases
M.source_fixture = source_fixture

return M
