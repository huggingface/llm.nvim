-- nvim --headless -u NONE -i NONE -n -l tests/discovery.lua
vim.env.XDG_STATE_HOME = vim.fn.tempname()
vim.opt.runtimepath:prepend(vim.fn.getcwd())
vim.env.LLM_NVIM_URL = "https://example.test"
vim.env.LLM_NVIM_HF_API_TOKEN = "hub-secret"
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "private code" })
local calls = {}
vim.fn.executable = function() return 1 end
vim.system = function(args, opts, done)
  assert(args[2] == "-q" and not opts.stdin)
  assert(vim.tbl_contains(args, "--noproxy") and vim.tbl_contains(args, "*"))
  assert(not vim.tbl_contains(args, "--location"))
  assert(not vim.tbl_contains(args, "--header"))
  local cmd = table.concat(args, " ")
  assert(not cmd:find("secret") and not cmd:find("private code"))
  assert(args[#args]:match("^http://127%.0%.0%.1:%d+/"))
  calls[args[#args]] = done
end
require("llm.language_server").setup = function() end
require("llm").setup({
  api_token = "startup-secret",
  profiles = { vllm = { backend = "vllm", url = "https://remote.test", api_token = "profile-secret" } },
})
local config = require("llm.config")
local startup = config.get()
local items, choose
vim.ui.select = function(options, opts, callback)
  items, choose = options, callback
  assert(opts.format_item(items[1]):find("127.0.0.1:8000", 1, true))
end
assert(vim.tbl_isempty(calls))
local function discover()
  vim.cmd("LLMConfig")
  assert(vim.tbl_count(calls) == 5)
  local function reply(path, stdout, code)
    calls["http://127.0.0.1:" .. path]({ code = code or 0, stdout = stdout })
  end
  reply("11434/api/tags", '{"models":[{"name":"local:7b"}]}\n200')
  reply("30000/v1/models", "", 28)
  reply("1234/v1/models", "bad response\n200")
  reply("8080/v1/models", '{"data":[{"id":"redirect"}]}\n302')
  reply("8000/v1/models", '{"data":[{"id":"code-model"}]}\n200')
end
discover()
assert(vim.wait(500, function() return items ~= nil end))
assert(items[1].model == "code-model" and items[2].model == "local:7b")
assert(type(items[3]) == "string" and vim.tbl_contains(items, "custom"))
assert(config.get() == startup)
choose(nil)
assert(config.get() == startup)
choose(items[1])
assert(config.get().url == "http://127.0.0.1:8000" and config.get().api_token == nil)
assert(config.get().backend == "openai" and config.get().model == "code-model")
items = nil
discover()
assert(vim.wait(500, function() return items ~= nil end))
choose(items[2])
assert(config.get().backend == "ollama" and config.get().api_token == nil)
items = nil
discover()
assert(vim.wait(500, function() return items ~= nil end))
choose(items[#items - 1])
assert(require("llm.selection").load().backend == "ollama")
items = nil
discover()
vim.cmd("LLMConfig default")
vim.wait(50, function() return items ~= nil end)
assert(not items and vim.deep_equal(config.get(), startup))
print("Local discovery tests passed")
