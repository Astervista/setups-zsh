-- LazyVim without a Nerd Font: replace icon glyphs (Unicode private use area,
-- which only Nerd Fonts draw) with plain text, so Ligconsolata shows everything.

-- Remove private-use-area characters (U+E000–U+F8FF, planes 15–16) from a string.
local function strip(s)
  s = s:gsub("\238[\128-\191][\128-\191]", "")
  s = s:gsub("\239[\128-\163][\128-\191]", "")
  s = s:gsub("[\243\244][\128-\191][\128-\191][\128-\191]", "")
  return s
end

-- Copy a table, stripping icons from every string in it.
local function strip_all(t)
  if type(t) == "string" then
    return strip(t)
  elseif type(t) ~= "table" then
    return t
  end
  local r = {}
  for k, v in pairs(t) do
    r[k] = strip_all(v)
  end
  return r
end

-- Completion/symbol kinds: first letter of the kind name ("Function" -> "f").
local function kind_letters(kinds)
  local r = {}
  for name in pairs(kinds) do
    r[name] = name:sub(1, 1):lower() .. " "
  end
  return r
end

local diagnostics = { Error = "E ", Warn = "W ", Hint = "H ", Info = "I " }

-- Plain-text icons in the :Lazy window.
local ok, lazy_config = pcall(require, "lazy.core.config")
if ok and lazy_config.options and lazy_config.options.ui then
  lazy_config.options.ui.icons = vim.tbl_extend("force", lazy_config.options.ui.icons or {}, {
    cmd = "cmd ", config = "cfg ", debug = "dbg ", event = "ev ", favorite = "* ",
    ft = "ft ", init = "init ", import = "-> ", keys = "key ", lazy = "lazy ",
    loaded = "●", not_loaded = "○", plugin = "", runtime = "rt ", require = "req ",
    source = "src ", start = "start ", task = "✔ ", list = { "●", "➜", "★", "‒" },
  })
end

-- Fold markers without icons (set after LazyVim has applied its own options).
vim.api.nvim_create_autocmd("User", {
  pattern = "VeryLazy",
  once = true,
  callback = function()
    vim.opt.fillchars = { foldopen = "v", foldclose = ">", fold = " ", foldsep = " ", diff = "╱", eob = " " }
  end,
})

return {
  {
    "LazyVim/LazyVim",
    opts = function(_, opts)
      local icons = require("lazyvim.config").icons
      opts.icons = {
        misc = { dots = "..." },
        ft = { octo = "", gh = "", ["markdown.gh"] = "" },
        dap = {
          Stopped = { "> ", "DiagnosticWarn", "DapStoppedLine" },
          Breakpoint = "B ",
          BreakpointCondition = "C ",
          BreakpointRejected = { "R ", "DiagnosticError" },
          LogPoint = ".>",
        },
        diagnostics = diagnostics,
        git = { added = "+", modified = "~", removed = "-" },
        kinds = kind_letters(icons.kinds),
      }
    end,
  },

  -- File and folder icons as short text.
  { "nvim-mini/mini.icons", opts = { style = "ascii" } },

  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.options = opts.options or {}
      opts.options.icons_enabled = false
      opts.options.component_separators = { left = "|", right = "|" }
      opts.options.section_separators = { left = "", right = "" }
      opts.sections.lualine_z = {
        function()
          return os.date("%R")
        end,
      }
    end,
  },

  {
    "akinsho/bufferline.nvim",
    opts = {
      options = {
        buffer_close_icon = "x",
        modified_icon = "*",
        close_icon = "x",
        left_trunc_marker = "<",
        right_trunc_marker = ">",
      },
    },
  },

  {
    "lewis6991/gitsigns.nvim",
    opts = {
      signs = { delete = { text = "_" }, topdelete = { text = "‾" } },
      signs_staged = { delete = { text = "_" }, topdelete = { text = "‾" } },
    },
  },

  {
    "folke/which-key.nvim",
    opts = {
      icons = {
        mappings = false,
        keys = {
          Up = "Up", Down = "Down", Left = "Left", Right = "Right",
          C = "C-", M = "M-", D = "D-", S = "S-",
          CR = "Enter", Esc = "Esc", NL = "NL", BS = "BS",
          Space = "Space", Tab = "Tab",
          ScrollWheelDown = "WheelDown", ScrollWheelUp = "WheelUp",
          F1 = "<F1>", F2 = "<F2>", F3 = "<F3>", F4 = "<F4>", F5 = "<F5>", F6 = "<F6>",
          F7 = "<F7>", F8 = "<F8>", F9 = "<F9>", F10 = "<F10>", F11 = "<F11>", F12 = "<F12>",
        },
      },
    },
  },

  {
    "folke/noice.nvim",
    opts = {
      cmdline = {
        format = {
          cmdline = { icon = ":" },
          search_down = { icon = "/" },
          search_up = { icon = "?" },
          filter = { icon = "$" },
          lua = { icon = "lua" },
          help = { icon = "help" },
          calculator = { icon = "=" },
          input = { icon = "> " },
        },
      },
    },
  },

  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      -- Dashboard: drop the icons in front of the menu entries.
      local keys = vim.tbl_get(opts, "dashboard", "preset", "keys")
      if type(keys) == "table" then
        for _, key in ipairs(keys) do
          key.icon = ""
        end
      end
      opts.notifier = opts.notifier or {}
      opts.notifier.icons = { error = "E ", warn = "W ", info = "I ", debug = "D ", trace = "T " }
      -- Picker / explorer: start from the defaults, strip icons, then set readable text.
      local picker_icons = strip_all(require("snacks.picker.config.defaults").defaults.icons)
      picker_icons.files.dir = "+ "
      picker_icons.files.dir_open = "- "
      picker_icons.files.file = "  "
      picker_icons.diagnostics = diagnostics
      picker_icons.kinds = kind_letters(picker_icons.kinds)
      picker_icons.git.added = "A"
      picker_icons.git.deleted = "D"
      picker_icons.git.renamed = "R"
      picker_icons.git.unmerged = "U"
      picker_icons.git.ignored = "!"
      opts.picker = opts.picker or {}
      opts.picker.prompt = "> "
      opts.picker.icons = vim.tbl_deep_extend("force", picker_icons, opts.picker.icons or {})
    end,
  },

  {
    "folke/todo-comments.nvim",
    opts = {
      keywords = {
        FIX = { icon = "! " },
        TODO = { icon = "* " },
        HACK = { icon = "# " },
        WARN = { icon = "! " },
        PERF = { icon = "@ " },
        NOTE = { icon = "i " },
        TEST = { icon = "T " },
      },
    },
  },

  {
    "folke/trouble.nvim",
    opts = function(_, opts)
      opts.icons = vim.tbl_deep_extend("force", opts.icons or {}, {
        folder_closed = "> ",
        folder_open = "v ",
        kinds = kind_letters(require("lazyvim.config").icons.kinds),
      })
    end,
  },
}
