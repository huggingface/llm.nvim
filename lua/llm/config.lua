local selection = require("llm.selection")

---@class llm_config
local default_config = {
  discover_local = true,
  api_token = nil,
  model = "JetBrains/Mellum-4b-base",
  backend = "huggingface",
  url = nil,
  tokens_to_clear = { "<|endoftext|>" },
  ---@class llm_config_request_body
  request_body = {
    parameters = {
      max_new_tokens = 60,
      temperature = 0.2,
      top_p = 0.95,
    },
  },
  ---@class llm_config_fim
  fim = {
    enabled = true,
    prefix = "<fim_prefix>",
    middle = "<fim_middle>",
    suffix = "<fim_suffix>",
  },
  debounce_ms = 150,
  accept_keymap = "<Tab>",
  dismiss_keymap = "<S-Tab>",
  tls_skip_verify_insecure = false,
  ---@class llm_config_lsp
  lsp = {
    bin_path = nil,
    host = nil,
    port = nil,
    cmd_env = nil,
    version = "0.5.3",
  },
  tokenizer = nil,
  context_window = 1024,
  enable_suggestions_on_startup = true,
  ---@type string|table
  enable_suggestions_on_files = "*",
  disable_url_path_completion = false,
}

local local_servers = {
  llamacpp = "http://127.0.0.1:8080",
  vllm = "http://127.0.0.1:8000",
  sglang = "http://127.0.0.1:30000",
}

local default_request_bodies = {
  ollama = {
    options = {
      temperature = 0.2,
      top_p = 0.95,
    },
  },
  openai = {
    temperature = 0.2,
    top_p = 0.95,
  },
}

local M = {
  config = nil,
}

function M.get_tokenizer(model)
  local tokenizer = M.get().tokenizer
  if tokenizer == nil and model == default_config.model then
    return { repository = model }
  end
  return tokenizer or nil
end

function M.get_token()
  local api_token = os.getenv("LLM_NVIM_HF_API_TOKEN")
  if api_token == nil then
    local default_home = ""
    if vim.fn.has("win32") == 1 then
      default_home = os.getenv("USERPROFILE") .. "/.cache"
    else
      default_home = os.getenv("HOME") .. "/.cache"
    end
    local hf_cache_home = os.getenv("HF_HOME") or (default_home .. "/huggingface")
    local f = io.open(hf_cache_home .. "/token", "r")
    if not f then
      api_token = nil
    else
      api_token = string.gsub(f:read("*a"), "[\n\r]", "")
      f:close()
    end
  end
  return api_token
end

local profiles = {}
local active = "default"

local function resolve(opts, startup)
  local config = vim.tbl_deep_extend("force", default_config, opts)

  -- Mellum has no hosted HF Inference deployment. Keep existing custom endpoints and models.
  if startup then
    config.model = os.getenv("LLM_NVIM_MODEL") or config.model
    config.url = os.getenv("LLM_NVIM_URL") or config.url
  end
  if not opts.backend and not config.url and config.model == default_config.model then
    config.backend = "llamacpp"
  end
  local local_url = local_servers[config.backend]
  if local_url then
    config.url = config.url or local_url
    local defaults = { max_tokens = 32, temperature = 0 }
    config.request_body = vim.tbl_deep_extend("force", defaults, opts.request_body or {})
  elseif config.backend ~= "huggingface" then
    local defaults = default_request_bodies[config.backend]
    if not defaults then
      error("[LLM] Unsupported backend: " .. tostring(config.backend))
    end
    config.request_body = vim.tbl_deep_extend("force", defaults, opts.request_body or {})
  end

  if config.api_token == nil and config.backend == "huggingface" and (startup or not config.url) then
    config.api_token = M.get_token()
  end

  return config
end

-- Keep editor and LSP settings fixed while replacing the entire inference configuration.
local inference_keys = {
  "backend", "model", "url", "request_body", "api_token", "tokenizer", "fim", "tokens_to_clear",
  "context_window", "tls_skip_verify_insecure", "disable_url_path_completion",
}

function M.setup(opts)
  if M.config then
    vim.notify("[LLM] config is already set", vim.log.levels.WARN)
    return M.config
  end
  opts = opts or {}
  profiles.default = resolve(opts, true)
  for backend in pairs(local_servers) do
    profiles[backend] = resolve({ backend = backend })
  end
  for name, profile in pairs(opts.profiles or {}) do
    assert(name:match("^[%w_-]+$") and name ~= "default" and name ~= "custom", "[LLM] Invalid profile name: " .. name)
    local resolved = resolve(profile)
    assert(resolved.url or resolved.backend == "huggingface", "[LLM] Missing URL for profile " .. name)
    profiles[name] = resolved
  end
  M.config = profiles.default
  local saved = selection.load()
  if saved then
    if saved.profile == "custom" then
      M.activate("custom", { backend = saved.backend or "openai", url = saved.url, model = saved.model })
    elseif profiles[saved.profile] then
      M.activate(saved.profile)
      if saved.model then
        M.set_model(saved.model)
      end
    else
      vim.notify("[LLM] Saved profile no longer exists. Using startup settings.", vim.log.levels.WARN)
    end
  end
  return M.config
end

function M.profile_names()
  local names = vim.tbl_keys(profiles)
  table.sort(names)
  table.insert(names, "custom")
  return names
end

function M.describe(name)
  name = name or active
  local profile = name == active and M.config or profiles[name]
  if not profile then
    return "custom  ·  Enter an OpenAI-compatible URL and model"
  end
  local label = name == profile.backend and name or name .. " (" .. profile.backend .. ")"
  return label .. "  ·  " .. profile.model
end

function M.activate(name, custom)
  local profile = custom and resolve(custom) or profiles[name]
  if not profile then
    vim.notify("[LLM] Unknown profile: " .. name, vim.log.levels.ERROR)
    return false
  end
  local next_config = vim.tbl_extend("force", {}, profiles.default)
  for _, key in ipairs(inference_keys) do
    next_config[key] = profile[key]
  end
  M.config = next_config
  active = name
  return true
end

function M.save()
  local value = { profile = active }
  if active == "custom" then
    value.backend = M.config.backend
    value.url = M.config.url
    value.model = M.config.model
  elseif M.config.model ~= profiles[active].model then
    value.model = M.config.model
  end
  return selection.save(value)
end

function M.set_model(model)
  -- A session override must never mutate the saved startup profile.
  M.config = vim.tbl_extend("force", M.get(), { model = model })
end

function M.get()
  if not M.config then
    error("[LLM] not initialized")
  end

  return M.config
end

return M
