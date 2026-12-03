-- Key panel: a permanent column on the right listing the keys of the current mode,
-- taken from which-key (the same list as its popup). Shown when the window is wide.
--
--   <leader>uk   toggle the panel
--
-- Normal mode shows the <Space> (leader) menu followed by the other keys;
-- visual and insert mode show their own keys. It updates when the mode changes.

local cfg = {
  width = 44, -- panel width in columns
  min_columns = 150, -- only show it when the Neovim window is at least this wide
  -- Colours: a hex string like "#7aa2f7", or nil to follow the colour scheme.
  -- Each can also be a table, e.g. { fg = "#e0af68", bold = true }.
  colors = {
    background = nil, -- panel background
    title = nil, -- section titles ("Space", "Normal", "Visual", ...)
    key = nil, -- the keys
    desc = nil, -- what a key does
    group = nil, -- groups of keys ("+git", "+ui", ...)
  },
}

-- Highlight groups used by the panel; nil colours fall back to these links.
local hl_defaults = {
  KeyPanelNormal = { link = "NormalFloat", attr = "background", field = "bg" },
  KeyPanelTitle = { link = "Title", attr = "title", field = "fg" },
  KeyPanelKey = { link = "WhichKey", attr = "key", field = "fg" },
  KeyPanelDesc = { link = "WhichKeyDesc", attr = "desc", field = "fg" },
  KeyPanelGroup = { link = "WhichKeyGroup", attr = "group", field = "fg" },
}

local function set_highlights()
  for name, d in pairs(hl_defaults) do
    local c = cfg.colors[d.attr]
    if c == nil then
      vim.api.nvim_set_hl(0, name, { link = d.link })
    else
      local hl = type(c) == "table" and vim.deepcopy(c) or { [d.field] = c }
      if name ~= "KeyPanelNormal" then
        -- keep the panel background behind text
        hl.bg = hl.bg or vim.api.nvim_get_hl(0, { name = "KeyPanelNormal", link = false }).bg
      end
      vim.api.nvim_set_hl(0, name, hl)
    end
  end
end

local state = { enabled = true, win = nil, buf = nil, shown = nil }
local ns = vim.api.nvim_create_namespace("key_panel")

local function valid_win(w)
  return w and vim.api.nvim_win_is_valid(w)
end

-- Items (key, desc, group) for a node's children, sorted like the which-key popup.
local function items(node)
  local View = require("which-key.view")
  local ret = {}
  for _, child in ipairs(node:children()) do
    local it = View.item(child, { parent = node })
    if it.desc ~= "" then
      ret[#ret + 1] = it
    end
  end
  View.sort(ret)
  return ret
end

local function sections(buf, mode)
  local ok, m = pcall(function()
    return require("which-key.buf").get({ buf = buf, mode = mode })
  end)
  if not ok or not m then
    return {}
  end
  local root = m.tree.root
  local out = {}
  if mode == "n" then
    local leader = m.tree:find(vim.g.mapleader or "\\")
    if leader then
      out[#out + 1] = { title = "Space", items = items(leader) }
    end
    local rest = {}
    for _, it in ipairs(items(root)) do
      if not (leader and it.node == leader) then
        rest[#rest + 1] = it
      end
    end
    out[#out + 1] = { title = "Normal", items = rest }
  else
    local titles = { x = "Visual", i = "Insert", o = "Operator", t = "Terminal", c = "Command" }
    out[#out + 1] = { title = titles[mode] or mode, items = items(root) }
  end
  return out
end

local function render(src_buf, mode)
  local buf = state.buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  local lines, marks = {}, {}
  local width = cfg.width - 1
  local secs = sections(src_buf, mode)
  local count = 0
  for _, sec in ipairs(secs) do
    count = count + #sec.items
  end
  if count == 0 then
    return false -- which-key not ready yet
  end
  for s, sec in ipairs(secs) do
    if s > 1 then
      lines[#lines + 1] = ""
    end
    lines[#lines + 1] = " " .. sec.title
    marks[#marks + 1] = { #lines - 1, 0, -1, "KeyPanelTitle" }
    local keyw = 1
    for _, it in ipairs(sec.items) do
      keyw = math.max(keyw, vim.fn.strdisplaywidth(it.key))
    end
    keyw = math.min(keyw, 12)
    for _, it in ipairs(sec.items) do
      local key = it.key
      local pad = math.max(0, keyw - vim.fn.strdisplaywidth(key))
      local prefix = " " .. string.rep(" ", pad) .. key .. "  "
      local desc = it.desc
      local avail = width - vim.fn.strdisplaywidth(prefix)
      if vim.fn.strdisplaywidth(desc) > avail then
        desc = vim.fn.strcharpart(desc, 0, math.max(avail - 1, 1)) .. "…"
      end
      lines[#lines + 1] = prefix .. desc
      local row = #lines - 1
      marks[#marks + 1] = { row, 1 + pad, 1 + pad + #key, "KeyPanelKey" }
      marks[#marks + 1] = { row, #prefix, -1, it.group and "KeyPanelGroup" or "KeyPanelDesc" }
    end
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, m in ipairs(marks) do
    local row, col, ecol, hl = m[1], m[2], m[3], m[4]
    local len = #lines[row + 1]
    vim.api.nvim_buf_set_extmark(buf, ns, row, math.min(col, len), {
      end_col = ecol == -1 and len or math.min(ecol, len),
      hl_group = hl,
    })
  end
  if valid_win(state.win) then
    vim.api.nvim_win_call(state.win, function()
      vim.fn.winrestview({ topline = 1, lnum = 1, col = 0, leftcol = 0 })
    end)
  end
  state.retries = 0
  return true
end

local function is_editing_buf(buf)
  return vim.bo[buf].buftype == "" or vim.bo[buf].filetype == "snacks_dashboard"
end

local function update(force)
  if not valid_win(state.win) then
    return
  end
  local src = vim.api.nvim_get_current_buf()
  if src == state.buf or not is_editing_buf(src) then
    return
  end
  local mode = require("which-key.util").mapmode()
  if mode == "o" or mode == "c" then
    return -- keep showing the previous list while typing an operator or a : command
  end
  local key = src .. ":" .. mode
  if key == state.shown and not force then
    return
  end
  if render(src, mode) then
    state.shown = key
  elseif (state.retries or 0) < 50 then
    -- which-key is still loading its key list: try again shortly.
    state.retries = (state.retries or 0) + 1
    vim.defer_fn(function()
      update(true)
    end, 100)
  end
end

local function close()
  if valid_win(state.win) then
    pcall(vim.api.nvim_win_close, state.win, true)
  end
  state.win, state.shown = nil, nil
end

local function open()
  if valid_win(state.win) or not state.enabled or vim.o.columns < cfg.min_columns then
    return
  end
  local cur = vim.api.nvim_get_current_win()
  if not is_editing_buf(vim.api.nvim_win_get_buf(cur)) then
    return
  end
  if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then
    state.buf = vim.api.nvim_create_buf(false, true)
    vim.bo[state.buf].filetype = "keypanel"
    vim.bo[state.buf].bufhidden = "hide"
  end
  state.win = vim.api.nvim_open_win(state.buf, false, { split = "right", win = -1, width = cfg.width })
  local wo = vim.wo[state.win]
  wo.number, wo.relativenumber, wo.signcolumn = false, false, "no"
  wo.foldcolumn, wo.statuscolumn, wo.cursorline = "0", "", false
  wo.wrap, wo.list, wo.spell = false, false, false
  wo.winfixwidth, wo.winfixbuf = true, true
  wo.winhighlight = "Normal:KeyPanelNormal,NormalNC:KeyPanelNormal,EndOfBuffer:KeyPanelNormal"
  vim.api.nvim_set_current_win(cur)
  update(true)
end

local function refresh_layout()
  if state.enabled and vim.o.columns >= cfg.min_columns then
    open()
    if valid_win(state.win) then
      vim.api.nvim_win_set_width(state.win, cfg.width)
    end
  else
    close()
  end
end

-- Quit Neovim when the panel would be the only window left.
local function only_panel_left()
  local wins = vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative == ""
  end, vim.api.nvim_tabpage_list_wins(0))
  return #wins == 1 and wins[1] == state.win
end

return {
  {
    "folke/which-key.nvim",
    keys = {
      {
        "<leader>uk",
        function()
          state.enabled = not state.enabled
          refresh_layout()
        end,
        desc = "Toggle Key Panel",
      },
    },
    opts = function(_, opts)
      -- The panel already lists the visual-mode keys: don't pop up on entering visual mode.
      local defer = opts.defer
      opts.defer = function(ctx)
        if valid_win(state.win) and (ctx.mode == "v" or ctx.mode == "V" or ctx.mode == "<C-V>") then
          return true
        end
        if type(defer) == "function" then
          return defer(ctx)
        end
        return ctx.mode == "V" or ctx.mode == "<C-V>"
      end
      local group = vim.api.nvim_create_augroup("key_panel", { clear = true })
      set_highlights()
      vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_highlights })
      vim.api.nvim_create_autocmd({ "BufEnter", "VimResized" }, {
        group = group,
        callback = function()
          vim.schedule(refresh_layout)
          vim.schedule(update)
        end,
      })
      vim.api.nvim_create_autocmd("ModeChanged", {
        group = group,
        callback = function()
          update()
        end,
      })
      -- Keep the cursor out of the panel.
      vim.api.nvim_create_autocmd("WinEnter", {
        group = group,
        callback = function()
          if vim.api.nvim_get_current_win() == state.win then
            vim.cmd("wincmd p")
          end
        end,
      })
      vim.api.nvim_create_autocmd("WinClosed", {
        group = group,
        callback = function(ev)
          if tonumber(ev.match) == state.win then
            state.win, state.shown = nil, nil
            return
          end
          vim.schedule(function()
            if valid_win(state.win) and only_panel_left() then
              vim.cmd("qa")
            end
          end)
        end,
      })
      vim.api.nvim_create_autocmd("QuitPre", {
        group = group,
        callback = function()
          -- :q in the last editing window closes the panel too.
          local editing = vim.tbl_filter(function(w)
            return w ~= state.win and vim.api.nvim_win_get_config(w).relative == ""
          end, vim.api.nvim_tabpage_list_wins(0))
          if #editing <= 1 then
            close()
          end
        end,
      })
      -- which-key loads after startup: show the panel now for the file or dashboard already open.
      vim.schedule(function()
        refresh_layout()
        update(true)
      end)
      return opts
    end,
  },
}
