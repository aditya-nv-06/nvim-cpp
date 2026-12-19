local templates = require("nvim-cpp.templates")
local runner = require("nvim-cpp.runner")
local M = { config = {} }
local pending_imports = {}

function M.setup(config)
  M.config = config or {}
end

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "C++ platforms" })
end

local function normalize_problem(platform, value)
  if type(value) ~= "string" or value == "" then return nil, "Provide a problem URL or identifier" end
  value = value:gsub("^%s+", ""):gsub("%s+$", "")
  value = value:gsub("^([Hh][Tt][Tt][Pp][Ss]?://)", function(scheme) return scheme:lower() end)
  value = value:gsub("^(https?://[^/]+)", function(authority) return authority:lower() end)
  if value:match("^https?://") then
    local host = (value:match("^https?://([^/%?#]+)") or ""):lower():gsub(":%d+$", "")
    local allowed = (platform == "codeforces" and (host == "codeforces.com" or host == "www.codeforces.com" or host == "m1.codeforces.com"))
      or (platform == "leetcode" and (host == "leetcode.com" or host == "www.leetcode.com"))
    if not allowed then return nil, "Problem URL must use the matching official platform domain" end
  end
  if platform == "codeforces" then
    local contest, letter = value:match("https?://[^/]*codeforces%.com/problemset/problem/(%d+)/([%w]+)")
    if not contest then contest, letter = value:match("https?://[^/]*codeforces%.com/contest/(%d+)/problem/([%w]+)") end
    if not contest then contest, letter = value:match("https?://[^/]*codeforces%.com/gym/(%d+)/problem/([%w]+)") end
    if not contest then
      contest, letter = value:match("^(%d+)([%a])$")
    end
    if not contest then return nil, "Use a Codeforces problem URL or an id such as 1920A" end
    letter = letter:upper()
    local route = value:match("^https?://[^/]*codeforces%.com/gym/")
      and ("gym/" .. contest .. "/problem/" .. letter)
      or ("problemset/problem/" .. contest .. "/" .. letter)
    local url = "https://codeforces.com/" .. route
    return contest .. letter, url
  elseif platform == "leetcode" then
    local slug = value:match("https?://[^/]*leetcode%.com/problems/([%w%-_]+)") or value
    if not slug:match("^[%w%-_]+$") then return nil, "Use a LeetCode problem URL or slug such as two-sum" end
    slug = slug:lower()
    return slug, "https://leetcode.com/problems/" .. slug .. "/"
  end
  return nil, "Platform must be 'leetcode' or 'codeforces'"
end

local function write_new_file(path, lines)
  if vim.fn.filereadable(path) == 1 or vim.fn.isdirectory(path) == 1 then
    return nil, "Refusing to overwrite existing path: " .. path
  end
  local result = vim.fn.writefile(lines, path)
  if result ~= 0 then return nil, "Could not write: " .. path end
  return true
end

function M.workspace(args)
  if not args or #args.fargs ~= 2 then
    notify("Usage: :NvimCppWorkspace {leetcode|codeforces} {problem URL or ID}", vim.log.levels.ERROR)
    return
  end
  local platform = (args.fargs[1] or ""):lower()
  local problem, url_or_error = normalize_problem(platform, args.fargs[2])
  if not problem then notify(url_or_error, vim.log.levels.ERROR); return end

  local root = M.config.workspace_root and vim.fn.expand(M.config.workspace_root) or vim.fn.getcwd()
  root = vim.fn.fnamemodify(root, ":p"):gsub("/$", "")
  if M.config.dsa_directory_pattern and not runner.in_dsa_folder(root .. "/workspace.cpp") then
    local fallback = root .. "/dsa"
    if not M.config.workspace_root and runner.in_dsa_folder(fallback .. "/workspace.cpp") then
      root = fallback
    else
      notify("Choose a workspace_root inside a matching DSA folder, or set dsa_directory_pattern = false", vim.log.levels.ERROR)
      return
    end
  end
  local path = root .. "/" .. platform .. "/" .. problem
  if vim.fn.filereadable(path) == 1 or vim.fn.isdirectory(path) == 1 then
    notify("Workspace already exists: " .. path, vim.log.levels.ERROR)
    return
  end
  local parent = root .. "/" .. platform
  if vim.fn.mkdir(parent, "p") == 0 and vim.fn.isdirectory(parent) ~= 1 then
    notify("Could not create workspace directory: " .. parent, vim.log.levels.ERROR)
    return
  end
  if vim.fn.mkdir(path, "") == 0 then
    notify("Could not create workspace directory: " .. path, vim.log.levels.ERROR)
    return
  end

  local metadata = vim.json.encode({ platform = platform, problem = problem, url = url_or_error })
  local files = {
    { ".nvim-cpp.json", vim.split(metadata, "\n", { plain = true }) },
  }
  if platform == "codeforces" then
    files[#files + 1] = { "main.cpp", templates.template_lines("Codeforces") }
  else
    files[#files + 1] = { "solution.hpp", templates.template_lines("LeetCode Solution") }
    files[#files + 1] = { "main.cpp", {
      '#include "solution.hpp"', "", "int main() {", "    // Build a problem-specific harness that calls Solution here.",
      "    // LeetCode examples use typed arguments, not a universal stdin format.", "    return 0;", "}", "",
      "/* nvim-cpp:input", " *", " * nvim-cpp:output", " *", " */",
    } }
  end

  local written = {}
  for _, file in ipairs(files) do
    local ok, err = write_new_file(path .. "/" .. file[1], file[2])
    if not ok then
      for _, filename in ipairs(written) do vim.fn.delete(filename) end
      vim.fn.delete(path, "d")
      notify(err, vim.log.levels.ERROR)
      return
    end
    written[#written + 1] = path .. "/" .. file[1]
  end
  notify("Created " .. platform .. " workspace: " .. path)
  if vim.bo.modified then
    notify("Save or close the current buffer, then edit " .. path .. "/main.cpp")
    return
  end
  vim.cmd("edit " .. vim.fn.fnameescape(path .. "/main.cpp"))
end

function M.workspace_prompt()
  vim.ui.select({ "codeforces", "leetcode" }, { prompt = "Choose platform:" }, function(platform)
    if not platform then return end
    vim.ui.input({ prompt = platform .. " problem URL or ID: " }, function(problem)
      if problem and problem ~= "" then M.workspace({ fargs = { platform, problem } }) end
    end)
  end)
end

local function workspace_metadata(source)
  local dir = vim.fn.fnamemodify(source, ":p:h")
  while dir and dir ~= "" do
    local metadata_path = dir .. "/.nvim-cpp.json"
    if vim.fn.filereadable(metadata_path) == 1 then
      local ok, metadata = pcall(vim.json.decode, table.concat(vim.fn.readfile(metadata_path), "\n"))
      if ok and type(metadata) == "table" and metadata.platform and metadata.url then
        local problem, canonical = normalize_problem(metadata.platform, metadata.url)
        if problem then
          metadata.url = canonical
          metadata.problem = metadata.problem or problem
          return metadata, dir
        end
      end
      return nil, nil, "Invalid workspace metadata: " .. metadata_path
    end
    local parent = vim.fn.fnamemodify(dir, ":h")
    if parent == dir then break end
    dir = parent
  end
  return nil
end

function M.open_problem()
  local source = vim.api.nvim_buf_get_name(0)
  local metadata, _, err = workspace_metadata(source)
  if err then notify(err, vim.log.levels.ERROR); return end
  if not metadata then notify("No platform workspace found; use :NvimCppWorkspace first", vim.log.levels.ERROR); return end
  local opener
  if vim.fn.has("win32") == 1 then
    opener = { "rundll32", "url.dll,FileProtocolHandler", metadata.url }
  elseif vim.fn.has("mac") == 1 then
    opener = { "open", metadata.url }
  else
    opener = { "xdg-open", metadata.url }
  end
  if vim.fn.executable(opener[1]) ~= 1 then
    notify("No system URL opener found (expected " .. opener[1] .. ")", vim.log.levels.ERROR)
    return
  end
  local job = vim.fn.jobstart(opener, { detach = true, on_exit = function(_, code)
    if code ~= 0 then vim.schedule(function() notify("Could not open problem URL", vim.log.levels.ERROR) end) end
  end })
  if job <= 0 then notify("Could not start the system URL opener", vim.log.levels.ERROR) end
end

function M.copy_submission()
  local source = vim.api.nvim_buf_get_name(0)
  if source == "" then notify("Save the source file before copying a submission", vim.log.levels.ERROR); return end
  local metadata, dir, err = workspace_metadata(source)
  if err then notify(err, vim.log.levels.ERROR); return end
  if not metadata then notify("No platform workspace found; use :NvimCppWorkspace first", vim.log.levels.ERROR); return end
  local submit_path = metadata.platform == "leetcode" and (dir .. "/solution.hpp") or source
  if vim.fn.filereadable(submit_path) ~= 1 then
    notify("Submission source not found: " .. submit_path, vim.log.levels.ERROR)
    return
  end
  local submit_buf = vim.fn.bufnr(submit_path)
  local contents
  if submit_buf ~= -1 and vim.api.nvim_buf_is_loaded(submit_buf) then
    contents = table.concat(vim.api.nvim_buf_get_lines(submit_buf, 0, -1, false), "\n")
  else
    contents = table.concat(vim.fn.readfile(submit_path, "b"), "\n")
  end
  local ok = pcall(vim.fn.setreg, "+", contents)
  if ok then
    notify("Copied " .. vim.fn.fnamemodify(submit_path, ":t") .. " to the clipboard. Opening problem page.")
    M.open_problem()
  else
    vim.fn.setreg('"', contents)
    notify("Clipboard provider unavailable; submission copied to the unnamed register", vim.log.levels.WARN)
  end
end

local function html_decode(value)
  value = value:gsub("<br%s*/?>", "\n"):gsub("</div%s*>", "\n"):gsub("</p%s*>", "\n")
    :gsub("</strong%s*>", "\n"):gsub("<strong[^>]*>", "")
  value = value:gsub("<[^>]->", "")
  local entities = {
    ["&lt;"] = "<", ["&gt;"] = ">", ["&quot;"] = '"', ["&#39;"] = "'", ["&apos;"] = "'", ["&nbsp;"] = " ", ["&amp;"] = "&",
    ["&ndash;"] = "–", ["&mdash;"] = "—", ["&hellip;"] = "…", ["&times;"] = "×", ["&divide;"] = "÷",
    ["&le;"] = "≤", ["&ge;"] = "≥", ["&ne;"] = "≠", ["&rarr;"] = "→", ["&larr;"] = "←", ["&minus;"] = "−",
  }
  value = value:gsub("&[%w#]+;", function(entity)
    if entities[entity] then return entities[entity] end
    local decimal = entity:match("^&#(%d+);$")
    local hex = entity:match("^&#x([%da-fA-F]+);$")
    local code = decimal and tonumber(decimal) or hex and tonumber(hex, 16)
    if code and code >= 0 and code <= 0x10ffff and not (code >= 0xd800 and code <= 0xdfff) then
      return vim.fn.nr2char(code)
    end
    return entity
  end)
  return value:gsub("\r\n", "\n"):gsub("\r", "\n")
end

local function codeforces_samples(html)
  local inputs, outputs = {}, {}
  for body in html:gmatch('<div%s+class="[^"]*input[^"]*"[^>]*>.-<pre[^>]*>(.-)</pre>') do
    inputs[#inputs + 1] = html_decode(body)
  end
  for body in html:gmatch('<div%s+class="[^"]*output[^"]*"[^>]*>.-<pre[^>]*>(.-)</pre>') do
    outputs[#outputs + 1] = html_decode(body)
  end
  if #inputs == 0 or #inputs ~= #outputs then return nil, "Could not find matching Codeforces sample input/output blocks" end
  return inputs, outputs
end

local function curl(args, callback)
  if vim.fn.executable("curl") ~= 1 then
    vim.schedule(function() callback(nil, "Sample import requires curl on PATH") end)
    return
  end
  vim.system(args, { text = true }, function(result)
    vim.schedule(function()
      if result.code ~= 0 then
        callback(nil, "Sample download failed: " .. ((result.stderr or "download command failed"):gsub("%s+$", "")))
      else callback(result.stdout or "") end
    end)
  end)
end

local function save_codeforces_samples(dir, inputs, outputs)
  local tests = dir .. "/tests"
  if vim.fn.mkdir(tests, "p") == 0 and vim.fn.isdirectory(tests) ~= 1 then
    notify("Could not create test directory", vim.log.levels.ERROR); return
  end
  for i = 1, #inputs do
    local group = tests .. "/sample" .. i
    if vim.fn.filereadable(group) == 1 or vim.fn.isdirectory(group) == 1 then
      notify("Sample import would overwrite existing group: " .. group, vim.log.levels.ERROR); return
    end
  end
  local created = {}
  for i, input in ipairs(inputs) do
    local group = tests .. "/sample" .. i
    if vim.fn.mkdir(group, "") == 0 then
      for _, path in ipairs(created) do vim.fn.delete(path, "rf") end
      notify("Could not create sample group: " .. group, vim.log.levels.ERROR); return
    end
    created[#created + 1] = group
    for filename, contents in pairs({ ["input.txt"] = input, ["output.txt"] = outputs[i] }) do
      local lines = vim.split(contents, "\n", { plain = true })
      if vim.fn.writefile(lines, group .. "/" .. filename) ~= 0 then
        for _, path in ipairs(created) do vim.fn.delete(path, "rf") end
        notify("Could not write imported sample files", vim.log.levels.ERROR); return
      end
    end
  end
  notify("Imported " .. #inputs .. " Codeforces sample group(s)")
end

local function leetcode_import(url, dir, finish)
  local slug, canonical = normalize_problem("leetcode", url)
  if not slug then finish(); notify(canonical, vim.log.levels.ERROR); return end
  local query = [[{"query":"query questionData($titleSlug: String!) { question(titleSlug: $titleSlug) { content sampleTestCase } }","variables":{"titleSlug":]] .. vim.json.encode(slug) .. "}}"
  local path = dir .. "/examples.txt"
  if vim.fn.filereadable(path) == 1 then finish(); notify("Refusing to overwrite existing file: " .. path, vim.log.levels.ERROR); return end
  curl({ "curl", "-L", "--fail", "--silent", "--show-error", "--max-time", "25", "--max-filesize", "5000000", "-H", "Content-Type: application/json", "-H", "Origin: https://leetcode.com", "-H", "Referer: https://leetcode.com/", "-H", "User-Agent: nvim-cpp", "--data-binary", query, "https://leetcode.com/graphql/" }, function(body, download_error)
    if download_error then finish(); notify(download_error, vim.log.levels.ERROR); return end
    local ok, decoded = pcall(vim.json.decode, body)
    local question = ok and decoded and decoded.data and decoded.data.question
    if not question then finish(); notify("LeetCode returned no public examples (the problem may be premium or unavailable)", vim.log.levels.ERROR); return end
    local content = question.content or ""
    if content == "" then finish(); notify("LeetCode returned no problem examples", vim.log.levels.ERROR); return end
    local examples = { "LeetCode examples for " .. slug, "", "Convert each example's typed arguments into the local main.cpp harness before using :NvimCppTest.", "" }
    local index = 0
    for block in content:gmatch("<pre[^>]*>(.-)</pre>") do
      index = index + 1
      examples[#examples + 1] = "Example " .. index .. ":"
      examples[#examples + 1] = html_decode(block)
      examples[#examples + 1] = ""
    end
    if index == 0 and question.sampleTestCase and question.sampleTestCase ~= "" then
      examples[#examples + 1] = "Sample input data (LeetCode encoding):"
      examples[#examples + 1] = question.sampleTestCase
      index = 1
    end
    if index == 0 then finish(); notify("Could not parse LeetCode example blocks", vim.log.levels.ERROR); return end
    if vim.fn.filereadable(path) == 1 then finish(); notify("Refusing to overwrite existing file: " .. path, vim.log.levels.ERROR); return end
    if vim.fn.writefile(examples, path) ~= 0 then finish(); notify("Could not write LeetCode examples", vim.log.levels.ERROR); return end
    finish()
    notify("Imported " .. index .. " LeetCode example block(s) to " .. path)
  end)
end

function M.import_samples(args)
  args = args or { args = "" }
  local source = vim.api.nvim_buf_get_name(0)
  if source == "" then notify("Open a saved platform workspace file first", vim.log.levels.ERROR); return end
  local metadata, dir, err = workspace_metadata(source)
  if err then notify(err, vim.log.levels.ERROR); return end
  if not metadata then notify("No platform workspace found; use :NvimCppWorkspace first", vim.log.levels.ERROR); return end
  local url = args.args ~= "" and args.args or metadata.url
  local problem, canonical = normalize_problem(metadata.platform, url)
  if not problem then notify(canonical, vim.log.levels.ERROR); return end
  if pending_imports[dir] then notify("A sample import is already running for this workspace", vim.log.levels.WARN); return end
  pending_imports[dir] = true
  local function finish() pending_imports[dir] = nil end
  if metadata.platform == "leetcode" then leetcode_import(canonical, dir, finish); return end
  curl({ "curl", "-L", "--fail", "--silent", "--show-error", "--max-time", "25", "--max-filesize", "5000000", "-H", "User-Agent: nvim-cpp", canonical }, function(html, download_error)
    if download_error then finish(); notify(download_error, vim.log.levels.ERROR); return end
    local inputs, outputs_or_error = codeforces_samples(html)
    if not inputs then finish(); notify(outputs_or_error, vim.log.levels.ERROR); return end
    save_codeforces_samples(dir, inputs, outputs_or_error)
    finish()
  end)
end

return M
