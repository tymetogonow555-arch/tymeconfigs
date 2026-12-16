require("config.lazy")

-- LSP
vim.lsp.config("pyright", {})
vim.lsp.config("clangd", {})

vim.lsp.enable("pyright")
vim.lsp.enable("clangd")
