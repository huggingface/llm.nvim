local M = {}

local function endpoint(profile)
  if profile.backend == "huggingface" or not profile.url then
    return nil
  end
  local base = profile.url:gsub("/+$", "")
  if not base:match("^https?://[^/]+") or base:find("[%s?#]") then
    return nil
  end
  if profile.backend == "ollama" then
    return base:gsub("/api/generate$", ""):gsub("/api$", "") .. "/api/tags"
  end
  return base:gsub("/v1/completions$", ""):gsub("/v1$", "") .. "/v1/models"
end

local function parse(text, ollama)
  local ok, response = pcall(vim.json.decode, text)
  if not ok or type(response) ~= "table" then
    return {}
  end
  local rows = response[ollama and "models" or "data"]
  local names, seen = {}, {}
  if type(rows) == "table" then
    for _, row in ipairs(rows) do
      local name = type(row) == "table" and row[ollama and "name" or "id"]
      if type(name) == "string" and name:find("%S") and not name:find("%c") and not seen[name] then
        seen[name] = true
        table.insert(names, name)
      end
    end
  end
  table.sort(names)
  return names
end

function M.list(profile, callback)
  local url = endpoint(profile)
  if not url or not vim.system or vim.fn.executable("curl") == 0 then
    return callback({})
  end
  local args = { "curl", "-q", "--silent", "--fail", "--globoff", "--max-filesize", "4194304" }
  vim.list_extend(args, { "--max-time", "5" })
  local opts = { text = true }
  if profile.tls_skip_verify_insecure then
    table.insert(args, "--insecure")
  end
  -- Keep the token out of the process arguments. Never follow redirects with credentials.
  if profile.api_token and profile.api_token ~= "" then
    if profile.api_token:find("%c") then
      return callback({}, "Invalid API token")
    end
    vim.list_extend(args, { "--header", "@-" })
    opts.stdin = "Authorization: Bearer " .. profile.api_token .. "\n"
  end
  vim.list_extend(args, { "--url", url })
  local ok = pcall(vim.system, args, opts, vim.schedule_wrap(function(result)
    if result.code ~= 0 then
      return callback({}, "Could not fetch models")
    end
    local text = result.stdout or ""
    local names = parse(text, profile.backend == "ollama")
    callback(names, #names == 0 and "No models returned" or nil)
  end))
  if not ok then
    callback({}, "Could not start curl")
  end
end

return M
