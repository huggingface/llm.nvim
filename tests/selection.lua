-- nvim --headless -u NONE -i NONE -n -l tests/selection.lua
vim.env.XDG_STATE_HOME = vim.fn.tempname()
vim.env.LLM_NVIM_MODEL = nil
vim.env.LLM_NVIM_URL = nil
vim.opt.runtimepath:prepend(vim.fn.getcwd())
local state = vim.fn.stdpath("state")
assert(vim.startswith(state, vim.env.XDG_STATE_HOME))
local file = state .. "/llm.nvim/selection.json"
local opts = {
  backend = "llamacpp",
  api_token = "startup-secret",
  profiles = {
    work = { backend = "vllm", api_token = "work-secret", model = "original" },
  },
}

local function startup()
  for name in pairs(package.loaded) do
    if name == "llm" or name:match("^llm%.") then
      package.loaded[name] = nil
    end
  end
  require("llm.language_server").setup = function() end
  require("llm").setup(opts)
  return require("llm.config").get()
end

local function saved()
  return vim.json.decode(vim.fn.readfile(file)[1])
end

local first = startup()
vim.cmd("LLMConfig work")
assert(vim.fn.filereadable(file) == 0)
vim.cmd("LLMConfigSave")
assert(vim.deep_equal(saved(), { profile = "work" }))
opts.profiles.work.model = "updated"
opts.profiles.work.api_token = "rotated"
local work = startup()
assert(work.model == "updated" and work.api_token == "rotated")
vim.cmd("LLMModel override")
vim.cmd("LLMConfigSave")
assert(vim.deep_equal(saved(), { profile = "work", model = "override" }))
vim.cmd("LLMConfig default")
assert(require("llm.config").get().model == first.model)
assert(startup().model == "override")

opts.profiles.work = nil
assert(startup().api_token == "startup-secret")
local config = require("llm.config")
config.activate("custom", { backend = "openai", url = "https://example.test/v1", model = "test" })
vim.cmd("LLMConfigSave")
local restored = startup()
assert(restored.url == "https://example.test/v1" and restored.model == "test" and not restored.api_token)
local selection = require("llm.selection")
for _, url in ipairs({ "https://user:key@example.test", "https://example.test?token=x" }) do
  assert(not selection.save({ profile = "custom", model = "test", url = url }))
end
assert(saved().url == restored.url)
vim.fn.writefile({ "{" }, file)
assert(startup().backend == "llamacpp")
vim.cmd("LLMConfigReset")
assert(vim.fn.filereadable(file) == 0)
vim.cmd("LLMConfigReset")
assert(startup().api_token == "startup-secret")
print("Selection tests passed")
