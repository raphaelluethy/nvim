-- Zed-style docks: the project panel and the agent panel share the right dock
-- (one at a time, like Zed's panels), terminals open from the bottom.
-- <C-h/j/k/l> leaves any of them, into Neovim windows or neighbouring Rex panes.

local function agent_visible()
  return vim.iter(vim.api.nvim_tabpage_list_wins(0)):any(function(win)
    return vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "sidekick_terminal"
  end)
end

local function close_explorer(tries)
  tries = tries or 0
  for _, picker in ipairs(Snacks.picker.get({ source = "explorer" })) do
    -- Closing a picker while it is still listing files errors inside Snacks; wait for it.
    if picker:is_active() and tries < 20 then
      return vim.defer_fn(function()
        close_explorer(tries + 1)
      end, 50)
    end
    picker:close()
  end
end

--- <C-h/j/k/l> in a docked terminal: Neovim window, else Rex pane, else the key itself.
local function nav(dir, is_float)
  return function(self)
    local at_edge = vim.fn.winnr() == vim.fn.winnr(dir)
    if is_float(self) or (at_edge and not vim.env.REX_SESSION) then
      return "<c-" .. dir .. ">"
    end
    vim.schedule(function()
      require("config.rex").navigate(dir)
    end)
  end
end

--- `names` are the plugin's own names for its h/j/k/l navigation keys, which these replace.
local function nav_keys(names, is_float)
  local keys = {}
  for dir, name in pairs(names) do
    keys["nav_" .. name] = {
      "<C-" .. dir .. ">",
      nav(dir, is_float),
      desc = "Go to window / Rex pane (" .. dir .. ")",
      expr = true,
      mode = "t",
    }
  end
  return keys
end

return {
  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        sources = {
          explorer = {
            layout = { layout = { position = "right", width = 40 } },
            on_show = function()
              if agent_visible() then
                vim.schedule(function()
                  require("sidekick.cli").hide({ all = true })
                end)
              end
            end,
          },
        },
      },
      terminal = {
        win = {
          keys = nav_keys({ h = "h", j = "j", k = "k", l = "l" }, function(win)
            return win:is_floating()
          end),
        },
      },
    },
  },
  {
    "folke/sidekick.nvim",
    opts = {
      cli = {
        win = {
          layout = "right",
          -- 40% of the screen, at least 80 columns (sized when the panel is created)
          config = function(terminal)
            terminal.opts.split.width = math.max(80, math.floor(vim.o.columns * 0.4))
          end,
          keys = nav_keys({ h = "left", j = "down", k = "up", l = "right" }, function(terminal)
            return terminal:is_float()
          end),
        },
      },
    },
    init = function()
      -- Whatever opens the agent panel (toggle, send, prompt, …) takes the right dock.
      vim.api.nvim_create_autocmd({ "BufWinEnter", "FileType" }, {
        group = vim.api.nvim_create_augroup("config_right_dock", { clear = true }),
        callback = function(ev)
          if vim.bo[ev.buf].filetype == "sidekick_terminal" then
            vim.schedule(function()
              if agent_visible() then
                close_explorer()
              end
            end)
          end
        end,
      })
    end,
  },
}
