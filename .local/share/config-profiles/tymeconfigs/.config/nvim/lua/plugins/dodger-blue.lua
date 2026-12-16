local ok, palette = pcall(require, "config.tyme_palette")
local p = ok and palette or {
  primary = "#1e90ff",
  secondary = "#58a6ff",
  tertiary = "#00d2ff",
  bg_deep = "#0d1117",
  bg_card = "#161b22",
  fg = "#e6edf3",
  fg_muted = "#8b949e",
}

return {
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      local tyme_lualine = {
        normal = {
          a = { bg = p.primary, fg = p.bg_deep, gui = "bold" },
          b = { bg = p.bg_card, fg = p.primary },
          c = { bg = p.bg_deep, fg = p.fg },
        },
        insert = {
          a = { bg = p.tertiary, fg = p.bg_deep, gui = "bold" },
        },
        visual = {
          a = { bg = p.secondary, fg = p.bg_deep, gui = "bold" },
        },
        command = {
          a = { bg = p.primary, fg = p.bg_deep, gui = "bold" },
        },
        inactive = {
          a = { bg = p.bg_deep, fg = p.fg_muted },
          b = { bg = p.bg_deep, fg = p.fg_muted },
          c = { bg = p.bg_deep, fg = p.fg_muted },
        },
      }
      opts.options = opts.options or {}
      opts.options.theme = tyme_lualine
      opts.options.section_separators = { left = "", right = "" }
      opts.options.component_separators = { left = "│", right = "│" }
    end,
  },
  {
    "folke/tokyonight.nvim",
    opts = {
      style = "night",
      transparent = true,
      on_colors = function(c)
        c.bg = p.bg_deep
        c.bg_float = p.bg_deep
        c.bg_sidebar = p.bg_deep
        c.border = p.primary
        c.blue = p.primary
        c.blue1 = p.secondary
      end,
      on_highlights = function(hl, c)
        hl.FloatBorder = { fg = p.primary, bg = p.bg_deep }
        hl.TelescopeBorder = { fg = p.primary, bg = p.bg_deep }
        hl.TelescopePromptBorder = { fg = p.primary, bg = p.bg_deep }
        hl.TelescopeTitle = { fg = p.bg_deep, bg = p.primary, bold = true }
        hl.WinSeparator = { fg = p.primary }
      end,
    },
  },
}
