local config = require("llm.config")
local completion = require("llm.completion")

local models = require("llm.models")
local M = {}
local request = 0

local function status()
  vim.notify("[LLM] " .. config.describe())
end

local function activate(name, custom)
  if config.activate(name, custom) then
    completion.reject()
    status()
  end
end

local function set_model(model)
  config.set_model(model)
  completion.reject()
  status()
end

local function pick_model(profile, apply)
  request = request + 1
  local id = request
  local current = config.get()
  local function valid()
    return id == request and current == config.get()
  end
  local function manual(reason)
    local prompt = reason and (reason .. ". Enter model: ") or "Served model: "
    vim.ui.input({ prompt = prompt, default = current.model }, function(model)
      if valid() and model and vim.trim(model) ~= "" then
        apply(vim.trim(model))
      end
    end)
  end

  models.list(profile, function(names, reason)
    if not valid() then
      return
    end
    if #names == 0 then
      return manual(reason)
    end
    local manual_index = #names + 1
    names[manual_index] = "Enter model manually…"
    vim.ui.select(names, { prompt = "Served model (" .. profile.backend .. ")" }, function(model, index)
      if not valid() or not model then
        return
      end
      if index == manual_index then
        manual()
      else
        apply(model)
      end
    end)
  end)
end

local function choose(name)
  if not name then
    return
  end
  if name ~= "custom" then
    return activate(name)
  end
  vim.ui.input({ prompt = "OpenAI-compatible base URL: " }, function(url)
    if not url or vim.trim(url) == "" then
      return
    end
    url = vim.trim(url)
    if not url:match("^https?://[^/%s]+") or url:find("%s") then
      vim.notify("[LLM] Expected an HTTP or HTTPS URL", vim.log.levels.ERROR)
      return
    end
    pick_model({ backend = "openai", url = url }, function(model)
      activate("custom", { backend = "openai", url = url, model = model })
    end)
  end)
end

local function save()
  local ok, err = config.save()
  if ok then
    vim.notify("[LLM] Saved for startup: " .. config.describe())
  else
    vim.notify("[LLM] " .. err, vim.log.levels.ERROR)
  end
end

local function reset()
  local ok, err = require("llm.selection").clear()
  if ok then
    activate("default")
  else
    vim.notify("[LLM] " .. err, vim.log.levels.ERROR)
  end
end

local actions = {
  { label = "Choose model on current server…", run = function() pick_model(config.get(), set_model) end },
  { label = "Save current selection for startup", run = save },
  { label = "Forget saved selection and restore defaults", run = reset },
}

local function pick_profile()
  request = request + 1
  local id = request
  local current = config.get()
  local function valid()
    return id == request and current == config.get()
  end
  local function show(items)
    if not valid() then
      return
    end
    vim.list_extend(items, config.profile_names())
    vim.list_extend(items, actions)
    vim.ui.select(items, {
      prompt = "LLM profile (current: " .. config.describe() .. ")",
      format_item = function(item)
        if type(item) == "table" then
          return item.label or ("Local %s  ·  %s"):format(item.url:gsub("^http://", ""), item.model)
        end
        return config.describe(item)
      end,
    }, function(item)
      if not valid() then
        return
      end
      if type(item) == "table" and item.run then
        item.run()
      elseif type(item) == "table" then
        activate("custom", item)
      else
        choose(item)
      end
    end)
  end
  if current.discover_local then
    models.discover(show)
  else
    show({})
  end
end

function M.setup()
  vim.api.nvim_create_user_command("LLMConfig", function(args)
    if args.args ~= "" then
      return choose(args.args)
    end
    pick_profile()
  end, {
    nargs = "?",
    desc = "Choose an LLM profile for this session",
    complete = function(prefix)
      return vim.tbl_filter(function(name)
        return vim.startswith(name, prefix)
      end, config.profile_names())
    end,
  })
  vim.api.nvim_create_user_command("LLMModel", function(args)
    if args.args ~= "" then
      return set_model(args.args)
    end
    pick_model(config.get(), set_model)
  end, { nargs = "?", desc = "Choose a model from the active server" })
  vim.api.nvim_create_user_command("LLMConfigSave", save, { desc = "Remember the active profile and model" })
  vim.api.nvim_create_user_command("LLMConfigReset", reset, { desc = "Forget the saved selection" })
  vim.api.nvim_create_user_command("LLMStatus", status, { desc = "Show the current LLM profile" })
end

return M
