-- Colours for each mode:
--   background  the editor background while in that mode
--   accent      the mode label at the bottom-left of the status bar
local modes = {
  normal = { background = "#141414", accent = "#7aa2f7" }, -- blue label
  insert = { background = "#001a10", accent = "#9ece6a" }, -- green label
  visual = { background = "#040412", accent = "#bb9af7" }, -- purple label (v, V and Ctrl+V)
  replace = { background = "#271e27", accent = "#f7768e" }, -- red label (R)
  command = { background = "#141414", accent = "#e0af68" }, -- yellow label (while typing a : command)
}

local tints = {}
for mode, c in pairs(modes) do
  tints[mode] = c.background
end
local base = tints.normal
local groups = { "Normal", "NormalNC", "SignColumn", "FoldColumn" }

local function mode_kind(m)
  local c = m:sub(1, 1)
  if c == "i" then
    return "insert"
  elseif c == "v" or c == "V" or c == "\22" or c == "s" or c == "S" or c == "\19" then
    return "visual"
  elseif c == "R" then
    return "replace"
  elseif c == "c" then
    return "command"
  end
  return "normal"
end

local current
local function apply(mode)
  local kind = mode_kind(mode or vim.api.nvim_get_mode().mode)
  if kind == current then
    return
  end
  current = kind
  local names = vim.list_extend({}, groups)
  -- todo-comments gives its margin markers a fixed background: update those too.
  for _, kw in ipairs({ "FIX", "TODO", "HACK", "WARN", "PERF", "NOTE", "TEST" }) do
    names[#names + 1] = "TodoSign" .. kw
  end
  for _, name in ipairs(names) do
    local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
    if next(hl) ~= nil then
      hl.bg = tints[kind]
      vim.api.nvim_set_hl(0, name, hl)
    end
  end
end

return {
  {
    "folke/tokyonight.nvim",
    opts = {
      style = "night",
      on_colors = function(c)
        c.bg = base
      end,
    },
    init = function()
      local group = vim.api.nvim_create_augroup("mode_background", { clear = true })
      vim.api.nvim_create_autocmd("ModeChanged", {
        group = group,
        callback = function()
          apply(vim.v.event.new_mode)
        end,
      })
      vim.api.nvim_create_autocmd("ColorScheme", {
        group = group,
        callback = function()
          current = nil
          apply()
        end,
      })
    end,
  },

  -- Status bar: use the accent colours for the mode label.
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      local ok, theme = pcall(function()
        return vim.deepcopy(require("lualine.themes.tokyonight"))
      end)
      if not ok then
        return
      end
      for mode, c in pairs(modes) do
        if theme[mode] then
          theme[mode].a.bg = c.accent
          theme[mode].b.fg = c.accent
        end
      end
      opts.options = opts.options or {}
      opts.options.theme = theme
    end,
  },
}
