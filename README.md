# LLM powered development for Neovim

**llm.nvim** is a plugin for all things LLM. It uses [**llm-ls**](https://github.com/huggingface/llm-ls) as a backend.

This project is influenced by [copilot.vim](https://github.com/github/copilot.vim) and [tabnine-nvim](https://github.com/codota/tabnine-nvim)

Formerly **hfcc.nvim**.

![demonstration use of llm.nvim](assets/llm_nvim_demo.gif)

By default, llm.nvim runs completions locally. Start [Mellum Q8](https://huggingface.co/JetBrains/Mellum-4b-base-gguf) with llama.cpp before opening Neovim.

```sh
llama-server -hf JetBrains/Mellum-4b-base-gguf:Q8_0 --alias JetBrains/Mellum-4b-base --host 127.0.0.1 --port 8080
```

For hosted completions, [configure HF Inference](#inference-api) with a supported model via `router.huggingface.co`.

## Features

### Code completion

This plugin supports "ghost-text" code completion, à la Copilot.

### Choose your model

Requests for code generation are made via an HTTP request.

You can use the Hugging Face [Inference API](https://huggingface.co/inference-api) or your own HTTP endpoint, provided it adheres to the APIs listed in [backend](#backend).

### Always fit within the context window

The prompt sent to the model will always be sized to fit within the context window, with the number of tokens determined using [tokenizers](https://github.com/huggingface/tokenizers).

## Configuration

### Switch servers in Neovim

Run `:LLMConfig` to see models available on your machine. Pick a model to use it immediately. Open the picker again and choose **Save current selection for startup** to keep it. The picker also lets you switch profiles, change models on the active server, enter a custom URL or restore defaults.

Each time you open the picker, llm.nvim checks `127.0.0.1` on ports 8080, 8000, 30000 and 1234 for OpenAI-compatible servers and 11434 for Ollama. Discovery only requests model lists. It sends no API tokens or code, bypasses proxies and ignores redirects. A listing does not verify which program owns the port. Choose a server you trust before sending code. Set `discover_local = false` in `setup()` to disable these checks.

To skip discovery, use `:LLMConfig vllm` or another profile name. Tab completes names. The built-in profiles are `llamacpp`, `vllm` and `sglang`. Use `:LLMModel` to list models on the active server. For authenticated endpoints, set `api_token` in a named profile and select that profile first.

The picker queries `/v1/models` or Ollama's `/api/tags` using curl. If discovery is unavailable, you can enter a model manually. Use `:LLMModel org/model` to skip discovery. Switching models keeps the profile's FIM markers and explicit tokenizer settings. Use separate profiles for models that need different settings.

Use `:LLMStatus` to check the active profile and model. Changes last for the current session unless you run `:LLMConfigSave`. At startup, llm.nvim loads your Lua and environment settings first, then applies the saved selection. Use `:LLMConfig default` to return to your original settings for this session or `:LLMConfigReset` to forget the saved selection too.

The file at `vim.fn.stdpath("state") .. "/llm.nvim/selection.json"` (usually `~/.local/state/nvim/llm.nvim/selection.json`) contains the profile name and any model override. Custom and discovered selections also store the backend and server URL in plain text. Keep sensitive URLs in named Lua profiles. The plugin never writes your Lua files or saves API tokens.

Save frequently used configurations in Lua.

```lua
require("llm").setup({
  profiles = {
    workstation = {
      backend = "vllm",
      url = "http://127.0.0.1:9000",
      model = "JetBrains/Mellum-4b-base",
      context_window = 4096,
    },
  },
})
```

Switch with `:LLMConfig workstation`. Profiles have independent inference settings. Keymaps, suggestion settings and the language server stay in place. Switching affects all buffers until you switch again or quit Neovim.

The picker uses Neovim's built-in `vim.ui.select`. If you already use fzf-lua, `require("fzf-lua").register_ui_select()` enables fuzzy selection for this and other Neovim pickers.

### Backend

Mellum defaults to local llama.cpp. For a custom URL, specify the backend too. The startup profile honors `LLM_NVIM_URL` and `LLM_NVIM_MODEL`. Named profiles use their own settings.

For servers other than Hugging Face, provide `api_token` explicitly if the server requires authentication.

When `api_token` is set, it will be passed as a header: `Authorization: Bearer <api_token>`.

**llm-ls** will try to add the correct path to the url to get completions if it does not already end with said path. You can disable this behavior by setting `disable_url_path_completion` to true.

#### Inference API

##### **backend = "huggingface"**

Set `backend = "huggingface"` and `url = "https://router.huggingface.co/hf-inference"`. Choose a [model served by HF Inference](https://huggingface.co/models?inference_provider=hf-inference&pipeline_tag=text-generation) that supports your completion format.

1. Create and get your API token from here https://huggingface.co/settings/tokens.

2. Define how the plugin will read your token. For this you have multiple options, in order of precedence:
    1. Pass `api_token = <your token>` in plugin opts - this is not recommended if you use a versioning tool for your configuration files
    2. Set the `LLM_NVIM_HF_API_TOKEN` environment variable
    3. You can define your `HF_HOME` environment variable and create a file containing your token at `$HF_HOME/token`
    4. Install the [huggingface-cli](https://huggingface.co/docs/huggingface_hub/quick-start) and run `huggingface-cli login` - this will prompt you to enter your token and set it at the right path

3. Choose your model on the [Hugging Face Hub](https://huggingface.co/), and, in order of precedence, you can either:
    1. Set the `LLM_NVIM_MODEL` environment variable
    2. Pass `model = <model identifier>` in plugin opts

Note: the `model`'s value will be appended to the url like so : `{url}/models/{model}` as this is how we route requests to the right model.

#### [Ollama](https://ollama.com/)

##### **backend = "ollama"**

[API](https://github.com/ollama/ollama/blob/main/docs/api.md)

Refer to Ollama's documentation on how to run ollama. Here is an example configuration:

```lua
{
  model = "codellama:7b",
  url = "http://localhost:11434", -- llm-ls uses "/api/generate"
  -- cf https://github.com/ollama/ollama/blob/main/docs/api.md#parameters
  request_body = {
    -- Modelfile options for the model you use
    options = {
      temperature = 0.2,
      top_p = 0.95,
    }
  }
}
```

Note: `model`'s value will be added to the request body.

#### Local Mellum with llama.cpp

Start `llama-server` with a Mellum base GGUF and the alias `JetBrains/Mellum-4b-base`. The plugin uses the default model and FIM markers.

```lua
require("llm").setup({
  backend = "llamacpp",
  url = "http://127.0.0.1:8080",
  request_body = { max_tokens = 32, temperature = 0 },
})
```

#### [vLLM](https://docs.vllm.ai/en/stable/serving/online_serving/openai_compatible_server/)

```sh
vllm serve JetBrains/Mellum-4b-base --host 127.0.0.1 --port 8000
```

```lua
require("llm").setup({ backend = "vllm" })
```

#### [SGLang](https://docs.sglang.io/docs/basic_usage/openai_api_completions)

```sh
python3 -m sglang.launch_server --model-path JetBrains/Mellum-4b-base --host 127.0.0.1 --port 30000
```

```lua
require("llm").setup({ backend = "sglang" })
```

#### Other OpenAI-compatible servers

Both examples use the OpenAI text completions API at `/v1/completions`. For another compatible server, set `backend = "openai"` and supply the base URL. Set `model` to the name served by your endpoint.

```lua
require("llm").setup({
  backend = "openai",
  url = "http://127.0.0.1:8000",
  model = "JetBrains/Mellum-4b-base",
  request_body = { max_tokens = 32, temperature = 0 },
})
```

### Models

#### [Mellum](https://huggingface.co/JetBrains/Mellum-4b-base)

```lua
{
  tokens_to_clear = { "<|endoftext|>" },
  fim = {
    enabled = true,
    prefix = "<fim_prefix>",
    middle = "<fim_middle>",
    suffix = "<fim_suffix>",
  },
  model = "JetBrains/Mellum-4b-base",
  context_window = 1024,
  tokenizer = {
    repository = "JetBrains/Mellum-4b-base",
  }
}
```

> [!NOTE]
> These are the default config values

#### [CodeLlama](https://huggingface.co/codellama/CodeLlama-13b-hf)

```lua
{
  tokens_to_clear = { "<EOT>" },
  fim = {
    enabled = true,
    prefix = "<PRE> ",
    middle = " <MID>",
    suffix = " <SUF>",
  },
  model = "codellama/CodeLlama-13b-hf",
  context_window = 4096,
  tokenizer = {
    repository = "codellama/CodeLlama-13b-hf",
  }
}
```

> [!NOTE]
> Spaces are important here

### [**llm-ls**](https://github.com/huggingface/llm-ls)

By default, **llm-ls** is installed by **llm.nvim** the first time it is loaded. The binary is downloaded from the [release page](https://github.com/huggingface/llm-ls/releases) and stored in:
```lua
vim.api.nvim_call_function("stdpath", { "data" }) .. "/llm_nvim/bin"
```

When developing locally, when using mason or if you built your own binary because your platform is not supported, you can set the `lsp.bin_path` setting to the path of the binary. You can also start **llm-ls** via tcp using the `--port [PORT]` option, which is useful when using a debugger.

`lsp.version` is used only when **llm.nvim** downloads **llm-ls** from the release page.

`lsp.cmd_env` can be used to set environment variables for the **llm-ls** process.

#### Mason

You can install **llm-ls** via [mason.nvim](https://github.com/williamboman/mason.nvim). To do so, run the following command:

```vim
:MasonInstall llm-ls
```

Then reference **llm-ls**'s path in your configuration:

```lua
{
  -- ...
  lsp = {
    bin_path = vim.api.nvim_call_function("stdpath", { "data" }) .. "/mason/bin/llm-ls",
  },
  -- ...
}
```
### Tokenizer

**llm-ls** uses [**tokenizers**](https://github.com/huggingface/tokenizers) to make sure the prompt fits the `context_window`.

The default Mellum model uses its Hub tokenizer automatically. If you select a different model, set its tokenizer explicitly. A missing tokenizer for other models uses byte counting.

To configure it, you have a few options:
* No tokenization, **llm-ls** will count UTF-8 bytes instead:
```lua
{
  tokenizer = false,
}
```
* from a local file on your disk:
```lua
{
  tokenizer = {
    path = "/path/to/my/tokenizer.json"
  }
}
```
* from a Hugging Face repository, **llm-ls** will attempt to download `tokenizer.json` at the root of the repository:
```lua
{
  tokenizer = {
    repository = "myusername/myrepo"
    api_token = nil -- optional, in case the API token used for the backend is not the same
  }
}
```
* from an HTTP endpoint, **llm-ls** will attempt to download a file via an HTTP GET request:
```lua
{
  tokenizer = {
    url = "https://my-endpoint.example.com/mytokenizer.json",
    to = "/download/path/of/mytokenizer.json"
  }
}
```

### Suggestion behavior

You can tune the way the suggestions behave:
- `enable_suggestions_on_startup` lets you choose to enable or disable "suggest-as-you-type" suggestions on neovim startup. You can then toggle auto suggest with `LLMToggleAutoSuggest` (see [Commands](#commands))
- `enable_suggestions_on_files` lets you enable suggestions only on specific files that match the pattern matching syntax you will provide. It can either be a string or a list of strings, for example:
  - to match on all types of buffers: `enable_suggestions_on_files: "*"`
  - to match on all files in `my_project/`: `enable_suggestions_on_files: "/path/to/my_project/*"`
  - to match on all python and rust files: `enable_suggestions_on_files: { "*.py", "*.rs" }`


### Commands

**llm.nvim** provides the following commands:

- `LLMConfig [profile]` opens the [profile picker](#switch-servers-in-neovim) or activates a profile directly
- `LLMModel [id]` lists models on the active server or selects one directly
- `LLMConfigSave` remembers the current profile and model for future sessions
- `LLMConfigReset` clears the saved selection and restores your original settings
- `LLMStatus` shows the active profile, backend and model
- `LLMToggleAutoSuggest` enables/disables automatic "suggest-as-you-type" suggestions
- `LLMSuggestion` is used to manually request a suggestion


### Package manager

#### Using [packer](https://github.com/wbthomason/packer.nvim)

```lua
require("packer").startup(function(use)
  use {
    'huggingface/llm.nvim',
    config = function()
      require('llm').setup({
        -- cf Setup
      })
    end
  }
end)
```

#### Using [lazy.nvim](https://github.com/folke/lazy.nvim)

```lua
require("lazy").setup({
  {
    'huggingface/llm.nvim',
    opts = {
      -- cf Setup
    }
  },
})
```

#### Using [vim-plug](https://github.com/junegunn/vim-plug)

```vim
Plug 'huggingface/llm.nvim'
```
```lua
require('llm').setup({
  -- cf Setup
})
```

### Setup

```lua
local llm = require('llm')

llm.setup({
  api_token = nil, -- cf Install paragraph
  model = "JetBrains/Mellum-4b-base", -- the model ID, behavior depends on backend
  backend = "llamacpp", -- "llamacpp" | "huggingface" | "ollama" | "openai" | "vllm" | "sglang"
  url = "http://127.0.0.1:8080",
  tokens_to_clear = { "<|endoftext|>" },
  request_body = { max_tokens = 32, temperature = 0 },
  -- set this if the model supports fill in the middle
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
  -- llm-ls configuration, cf llm-ls section
  lsp = {
    bin_path = nil,
    host = nil,
    port = nil,
    cmd_env = nil, -- or { LLM_LOG_LEVEL = "DEBUG" } to set the log level of llm-ls
    version = "0.5.3",
  },
  tokenizer = nil, -- automatic for Mellum, false disables downloads
  context_window = 1024, -- max number of tokens for the context window
  enable_suggestions_on_startup = true,
  enable_suggestions_on_files = "*", -- pattern matching syntax to enable suggestions on specific files, either a string or a list of strings
  disable_url_path_completion = false, -- cf Backend
})

```

