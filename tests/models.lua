-- nvim --headless -u NONE -i NONE -n -l tests/models.lua
vim.env.XDG_STATE_HOME = vim.fn.tempname()
vim.opt.runtimepath:prepend(vim.fn.getcwd())
vim.env.LLM_NVIM_MODEL = nil
vim.env.LLM_NVIM_URL = nil
vim.env.LLM_NVIM_HF_API_TOKEN = "hub-only"
require("llm.language_server").setup = function() end
require("llm").setup({
  backend = "openai",
  url = "https://example.test/proxy/v1/completions",
  profiles = {
    work = { backend = "vllm", api_token = "server-token", url = "https://example.test/v1/" },
    ollama = { backend = "ollama", url = "http://localhost:11434/api/generate" },
    hub = { backend = "huggingface" },
  },
})
local config = require("llm.config")
local startup = config.get()
local calls = {}
vim.fn.executable = function() return 1 end
vim.system = function(args, opts, done)
  table.insert(calls, { url = args[#args], args = args, opts = opts, done = done })
end
local selected, input, items
vim.ui.select = function(names, _, callback)
  items, selected = names, callback
end
vim.ui.input = function(_, callback)
  input = callback
end
local function respond(call, text, code)
  call.done({ code = code or 0, stdout = text })
  vim.wait(100, function() return items ~= nil or input ~= nil end)
end

vim.cmd("LLMModel")
assert(calls[1].url == "https://example.test/proxy/v1/models")
assert(calls[1].opts.stdin == nil)
respond(calls[1], '{"data":[{"id":"z"},{"id":"a/b"},{"id":"z"},{},{"id":1}]}')
assert(#items == 3 and items[1] == "a/b" and items[2] == "z")
selected(nil)
assert(config.get() == startup)
vim.cmd("LLMModel a/b")
assert(config.get().model == "a/b" and #calls == 1)
vim.cmd("LLMConfig default")
assert(vim.deep_equal(config.get(), startup))

items = nil
vim.cmd("LLMConfig work")
vim.cmd("LLMModel")
assert(calls[2].url == "https://example.test/v1/models")
assert(calls[2].opts.stdin == "Authorization: Bearer server-token\n")
assert(not table.concat(calls[2].args, " "):find("server-token", 1, true))
vim.cmd("LLMConfig ollama")
respond(calls[2], '{"data":[{"id":"stale"}]}')
assert(not items and not input)
vim.cmd("LLMModel")
assert(calls[3].url == "http://localhost:11434/api/tags")
respond(calls[3], '{"models":[{"name":"local:7b"}]}')
selected(items[1], 1)
assert(config.get().model == "local:7b")

items = nil
vim.cmd("LLMConfig custom")
input("http://localhost:1234")
input = nil
assert(calls[4].url == "http://localhost:1234/v1/models")
respond(calls[4], '{"data":[{"id":"custom-model"}]}')
selected(items[1], 1)
assert(config.get().model == "custom-model" and config.get().url == "http://localhost:1234")
items = nil
for _, response in ipairs({ "{}", "bad json", '{"data":[]}', "timeout" }) do
  input = nil
  vim.cmd("LLMModel")
  respond(calls[#calls], response, response == "timeout" and 28 or 0)
  assert(input and not items)
  input(nil)
  assert(config.get().model == "custom-model")
end
local count = #calls
vim.cmd("LLMConfig hub")
input = nil
vim.cmd("LLMModel")
assert(input and #calls == count)
input("manual")
assert(config.get().model == "manual")
print("Model discovery tests passed")
