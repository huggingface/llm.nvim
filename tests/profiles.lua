-- nvim --headless -u NONE -i NONE -n -l tests/profiles.lua
vim.env.XDG_STATE_HOME = vim.fn.tempname()
vim.opt.runtimepath:prepend(vim.fn.getcwd())
vim.env.LLM_NVIM_MODEL = "startup-model"
vim.env.LLM_NVIM_URL = "http://localhost:9001"
vim.env.LLM_NVIM_HF_API_TOKEN = "test-hub-token"

local config = require("llm.config")
local server = require("llm.language_server")
local completion = require("llm.completion")
local last_message
vim.notify = function(message)
  last_message = message
end
server.setup = function() end
require("llm").setup({
  discover_local = false,
  backend = "openai",
  api_token = "startup-token",
  tokenizer = false,
  debounce_ms = 42,
  profiles = {
    work = { backend = "vllm", api_token = "work-token", request_body = { max_tokens = 12 } },
  },
})

assert(vim.deep_equal(vim.fn.getcompletion("LLMConfig wo", "cmdline"), { "work" }))
local startup = config.get()
assert(startup.model == "startup-model" and startup.url == "http://localhost:9001")
vim.ui.select = function(items, opts, callback)
  assert(vim.tbl_contains(items, "work"))
  assert(not opts.format_item("work"):find("work-token"))
  callback(nil)
end
vim.cmd("LLMConfig")
assert(config.get() == startup)
vim.cmd("LLMConfig missing")
assert(config.get() == startup and last_message:find("Unknown profile"))

local pending, cancelled
server.get_completions = function(cb)
  pending = cb
  return 7
end
server.cancel_request = function(id)
  cancelled = id
end
completion.lsp_suggest()
vim.cmd("LLMConfig work")
assert(cancelled == 7)
pending(nil, { completions = { { generated_text = "stale" } } }, {})
assert(completion.suggestion == nil)
assert(config.get().api_token == "work-token" and config.get().request_body.max_tokens == 12)
assert(config.get().url == "http://127.0.0.1:8000" and config.get().debounce_ms == 42)

vim.ui.select = function(_, _, callback)
  callback("sglang")
end
vim.cmd("LLMConfig")
local selected = config.get()
assert(selected.api_token == nil and selected.request_body.max_tokens == 32)
assert(selected.url == "http://127.0.0.1:30000")
vim.cmd("LLMStatus")
assert(last_message:find("sglang") and not last_message:find("token"))

require("llm.models").list = function(_, callback)
  callback({})
end
local answers = { "http://localhost:9002" }
vim.ui.input = function(_, callback)
  callback(table.remove(answers, 1))
end
vim.cmd("LLMConfig custom")
assert(config.get() == selected)
answers = { "http://localhost:9002", "my-model" }
vim.cmd("LLMConfig custom")
assert(config.get().backend == "openai" and config.get().model == "my-model")
assert(config.get().url == "http://localhost:9002" and config.get().api_token == nil)
vim.cmd("LLMConfig default")
assert(vim.deep_equal(config.get(), startup))
print("Profile tests passed")
