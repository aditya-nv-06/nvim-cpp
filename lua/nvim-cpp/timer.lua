local M = {}
local stopwatch_started
local countdown_timer
local countdown_deadline
local countdown_duration_ms
local status_refresh_pending = false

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

return M
