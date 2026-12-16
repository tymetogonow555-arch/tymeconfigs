local ollama_url = "http://127.0.0.1:11434"
local current_model = nil

local function log(msg, err)
  vim.api.nvim_echo({ { "󰚩 " .. msg, err and "ErrorMsg" or "Directory" } }, true, {})
end

local function get_models()
  local out = vim.fn.system({ "curl", "-s", "--max-time", "2", ollama_url .. "/api/tags" })
  if vim.v.shell_error ~= 0 or out == "" then
    return {}
  end
  local ok, data = pcall(vim.json.decode, out)
  if not ok or not data or not data.models then
    return {}
  end
  local names = {}
  for _, m in ipairs(data.models) do
    table.insert(names, m.name)
  end
  return names
end

local function ensure_model()
  local models = get_models()
  if #models == 0 then
    log("Ollama not running! Start `ollama serve` first.", true)
    return nil
  end
  if not current_model or not vim.tbl_contains(models, current_model) then
    current_model = vim.tbl_contains(models, "qwen2.5-coder:3b") and "qwen2.5-coder:3b" or models[1]
  end
  return current_model
end

local function strip_fences(raw)
  local text = raw:gsub("^%s*```[%w_-]*\n?", ""):gsub("\n?```%s*$", "")
  return vim.trim(text)
end

local function ask_prompt(label, args)
  if args and vim.trim(args) ~= "" then
    return vim.trim(args)
  end
  vim.cmd("redraw")
  local ok, ans = pcall(vim.fn.input, label)
  vim.cmd("redraw")
  if not ok or not ans or vim.trim(ans) == "" then
    return nil
  end
  return vim.trim(ans)
end

local function query_ollama(sys_prompt, user_prompt, on_done)
  local model = ensure_model()
  if not model then
    return
  end

  log("[" .. model .. "] Coding entire file...")

  local payload = vim.json.encode({
    model = model,
    system = sys_prompt,
    prompt = user_prompt,
    stream = false,
    options = { temperature = 0.2 },
  })

  vim.system(
    { "curl", "-sS", "-X", "POST", ollama_url .. "/api/generate", "-H", "Content-Type: application/json", "--data-binary", "@-" },
    { stdin = payload, text = true },
    function(res)
      vim.schedule(function()
        if res.code ~= 0 then
          log("curl error (" .. res.code .. ")", true)
          return
        end
        local ok, data = pcall(vim.json.decode, res.stdout or "")
        if not ok or not data or not data.response then
          log("Invalid JSON from Ollama", true)
          return
        end
        local clean = strip_fences(data.response)
        if clean == "" then
          log("Ollama returned empty code", true)
          return
        end
        on_done(clean, model)
      end)
    end
  )
end

-- :aiauto -> ignores cursor and rewrites the ENTIRE file from line 1 to end
local function run_aiauto(opts)
  local model = ensure_model()
  if not model then
    return
  end
  local prompt = ask_prompt("󰚩 [Entire-File | " .. model .. "] Edit/Build: ", opts.args)
  if not prompt then
    log("Cancelled")
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local filename = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":t")
  local existing_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local existing = table.concat(existing_lines, "\n")

  local sys_p = "You are a full-file code editor. Rewrite the ENTIRE file from line 1 to the last line with the requested change applied. "
    .. "Never output partial snippets or cursor insertions. Output ONLY the full runnable source code with NO markdown fences (```) and NO explanations."

  local usr_p
  if vim.trim(existing) == "" then
    usr_p = "Write complete runnable code for " .. (filename ~= "" and filename or "script.py") .. ":\n" .. prompt
  else
    usr_p = "Filename: " .. (filename ~= "" and filename or "script.py")
      .. "\n=== FULL FILE START ===\n" .. existing .. "\n=== FULL FILE END ==="
      .. "\n\nChange requested: " .. prompt
      .. "\n\nOutput the ENTIRE updated file from line 1 to the end:"
  end

  query_ollama(sys_p, usr_p, function(code, used_model)
    if not vim.api.nvim_buf_is_valid(bufnr) then
      return
    end
    if vim.trim(code) == vim.trim(existing) then
      log(used_model .. " returned identical code — try rephrasing or switching :aimodel", true)
      return
    end
    local new_lines = vim.split(code, "\n", { plain = true })
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, new_lines)
    vim.cmd("redraw!")
    log("Rewrote entire file (" .. #new_lines .. " lines via " .. used_model .. ") — press 'u' to undo")
  end)
end

-- :aimode -> inserts snippet below cursor
local function run_aimode(opts)
  local model = ensure_model()
  if not model then
    return
  end
  local prompt = ask_prompt("󰚩 [Insert | " .. model .. "] Code: ", opts.args)
  if not prompt then
    log("Cancelled")
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local filename = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":t")
  local all_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local row = vim.api.nvim_win_get_cursor(0)[1]

  local before = table.concat(vim.list_slice(all_lines, math.max(1, row - 15), row), "\n")
  local after = table.concat(vim.list_slice(all_lines, row + 1, math.min(#all_lines, row + 15)), "\n")

  local sys_p = "Output ONLY raw lines to insert at <CURSOR> keeping surrounding syntax valid. No markdown fences (```), no explanations."
  local usr_p = "File: " .. (filename ~= "" and filename or "script.py")
    .. "\nBefore:\n" .. before .. "\n<CURSOR>\nAfter:\n" .. after
    .. "\n\nInsert at <CURSOR>: " .. prompt

  query_ollama(sys_p, usr_p, function(code, used_model)
    if not vim.api.nvim_buf_is_valid(bufnr) then
      return
    end
    local new_lines = vim.split(code, "\n", { plain = true })
    local cur = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    if #cur == 1 and cur[1] == "" then
      vim.api.nvim_buf_set_lines(bufnr, 0, 1, false, new_lines)
    else
      vim.api.nvim_buf_set_lines(bufnr, row, row, false, new_lines)
    end
    vim.cmd("redraw!")
    log("Inserted " .. #new_lines .. " lines via " .. used_model)
  end)
end

vim.api.nvim_create_user_command("Aimode", run_aimode, { nargs = "*" })
vim.api.nvim_create_user_command("Aiauto", run_aiauto, { nargs = "*" })
vim.api.nvim_create_user_command("Aimodel", function()
  local models = get_models()
  if #models == 0 then
    log("No Ollama models found", true)
    return
  end
  vim.ui.select(models, { prompt = "Select Ollama model:" }, function(choice)
    if choice then
      current_model = choice
      log("Switched model to " .. choice)
    end
  end)
end, {})

vim.keymap.set("n", "<leader>aa", "<cmd>Aiauto<cr>", { desc = "AI Rewrite Entire File" })
vim.keymap.set("n", "<leader>ai", "<cmd>Aimode<cr>", { desc = "AI Insert at Cursor" })
vim.keymap.set("n", "<leader>am", "<cmd>Aimodel<cr>", { desc = "AI Switch Model" })

vim.cmd([[
  cnoreabbrev <expr> aimode (getcmdtype() == ':' && getcmdline() =~# '^aimode\>') ? 'Aimode' : 'aimode'
  cnoreabbrev <expr> aiauto (getcmdtype() == ':' && getcmdline() =~# '^aiauto\>') ? 'Aiauto' : 'aiauto'
  cnoreabbrev <expr> aimodel (getcmdtype() == ':' && getcmdline() =~# '^aimodel\>') ? 'Aimodel' : 'aimodel'
]])

return { "folke/snacks.nvim", optional = true }
