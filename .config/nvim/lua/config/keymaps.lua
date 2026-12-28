-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

local live_server_job = nil

vim.api.nvim_create_user_command("LiveServer", function(opts)
  if live_server_job then
    vim.fn.jobstop(live_server_job)
    live_server_job = nil
  end
  local dir = opts.args ~= "" and opts.args or vim.fn.expand("%:p:h")
  if dir == "" then
    dir = vim.fn.getcwd()
  end
  live_server_job = vim.fn.jobstart({ "live-server", dir, "--port=5500" }, {
    detach = false,
    on_exit = function()
      live_server_job = nil
    end,
  })
  if live_server_job > 0 then
    vim.notify("LiveServer started at http://127.0.0.1:5500 (" .. dir .. ")", vim.log.levels.INFO)
  else
    live_server_job = nil
    vim.notify("Failed to start live-server", vim.log.levels.ERROR)
  end
end, { nargs = "?" })

vim.api.nvim_create_user_command("LiveServerStop", function()
  if live_server_job then
    vim.fn.jobstop(live_server_job)
    live_server_job = nil
    vim.notify("LiveServer stopped", vim.log.levels.INFO)
  else
    vim.notify("LiveServer is not running", vim.log.levels.WARN)
  end
end, {})

vim.keymap.set("n", "<leader>ls", "<cmd>LiveServer<cr>", { desc = "Start Live Server" })
vim.keymap.set("n", "<leader>lx", "<cmd>LiveServerStop<cr>", { desc = "Stop Live Server" })
