---@class llm_config
local default_config = {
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

local default_request_bodies = {
  llamacpp = {
    max_tokens = 32,
    temperature = 0,
  },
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

function M.setup(opts)
  if M.config then
    vim.notify("[LLM] config is already set", vim.log.levels.WARN)
    return M.config
  end

  local config = vim.tbl_deep_extend("force", default_config, opts or {})

  -- Mellum has no hosted HF Inference deployment. Keep existing custom endpoints and models.
  local model = os.getenv("LLM_NVIM_MODEL") or config.model
  if not (opts and opts.backend) and not config.url and not os.getenv("LLM_NVIM_URL") and model == default_config.model then
    config.backend = "llamacpp"
  end
  if config.backend == "llamacpp" and not config.url then
    config.url = "http://127.0.0.1:8080"
  end

  if config.backend ~= "huggingface" and config.backend ~= "tgi" then
    local def_req_body = default_request_bodies[config.backend] or {}
    if opts and opts.request_body ~= nil then
      config.request_body = vim.tbl_deep_extend("force", def_req_body, opts.request_body)
    else
      config.request_body = def_req_body
    end
  end

  if config.api_token == nil and config.backend ~= "llamacpp" then
    config.api_token = M.get_token()
  end

  M.config = config

  return M.config
end

function M.get()
  if not M.config then
    error("[LLM] not initialized")
  end

  return M.config
end

return M
