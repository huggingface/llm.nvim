-- Store only the user's selection. Never serialize the resolved Lua configuration.
local uv = vim.uv or vim.loop
local dir = vim.fn.stdpath("state") .. "/llm.nvim"
local path = dir .. "/selection.json"
local M = {}

local function valid(value)
  if type(value) ~= "table" or type(value.profile) ~= "string" then
    return false
  end
  if value.model ~= nil and (type(value.model) ~= "string" or not value.model:find("%S") or value.model:find("%c")) then
    return false
  end
  if value.profile == "custom" then
    -- Userinfo, query strings and fragments can include credentials.
    return (value.backend == nil or value.backend == "openai" or value.backend == "ollama")
      and value.model ~= nil
      and type(value.url) == "string"
      and value.url:match("^https?://[^/]+")
      and not value.url:find("[%s%c@?#]")
  end
  return value.url == nil
end

function M.load()
  if vim.fn.filereadable(path) == 0 then
    return
  end
  local ok, value = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  end)
  if ok and valid(value) then
    return value
  end
  vim.notify("[LLM] Ignoring invalid saved selection in " .. path, vim.log.levels.WARN)
end

function M.save(value)
  if not valid(value) then
    return false, "Cannot save this selection. Use a named Lua profile for URLs with credentials or query parameters."
  end
  local tmp
  local ok, err = pcall(function()
    vim.fn.mkdir(dir, "p", 448)
    local fd, filename = uv.fs_mkstemp(path .. ".XXXXXX")
    assert(fd, filename)
    tmp = filename
    local data = vim.json.encode(value) .. "\n"
    local written, reason = uv.fs_write(fd, data, 0)
    uv.fs_close(fd)
    assert(written == #data, reason or "Incomplete write")
    assert(uv.fs_rename(tmp, path))
  end)
  if not ok and tmp then
    uv.fs_unlink(tmp)
  end
  return ok, err
end

function M.clear()
  local ok, err, code = uv.fs_unlink(path)
  return ok or code == "ENOENT", err
end

return M
