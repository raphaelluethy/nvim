-- Zed-style docks: the project panel and the agent panel share the right dock
-- (one at a time, like Zed's panels), terminals open from the bottom.
-- <C-h/j/k/l> leaves any of them, into Neovim windows or neighbouring Rex panes.

local function agent_visible()
  return vim.iter(vim.api.nvim_tabpage_list_wins(0)):any(function(win)
    return vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "sidekick_terminal"
  end)
end

local function agent_win()
  return vim.iter(vim.api.nvim_tabpage_list_wins(0)):find(function(win)
    return vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "sidekick_terminal"
      and vim.api.nvim_win_get_config(win).relative == ""
  end)
end

local agent_width ---@type integer? width set by hand, kept while Neovim runs

local function resize_agent(delta)
  local win = agent_win()
  if win then
    agent_width = math.max(30, math.min(vim.o.columns - 20, vim.api.nvim_win_get_width(win) + delta))
    vim.api.nvim_win_set_width(win, agent_width)
  end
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
            terminal.opts.split.width = agent_width or math.max(80, math.floor(vim.o.columns * 0.4))
          end,
          keys = vim.tbl_extend(
            "force",
            { hide_ctrl_q = false },
            nav_keys({ h = "left", j = "down", k = "up", l = "right" }, function(terminal)
              return terminal:is_float()
            end)
          ),
        },
      },
    },
    keys = {
      {
        "<A-->",
        function()
          resize_agent(-8)
        end,
        mode = { "n", "t" },
        desc = "Agent panel: narrower",
      },
      {
        "<A-=>",
        function()
          resize_agent(8)
        end,
        mode = { "n", "t" },
        desc = "Agent panel: wider",
      },
    },
    init = function()
      -- Whatever opens the agent panel (toggle, send, prompt, …) takes the right dock.
      vim.api.nvim_create_autocmd({ "BufWinEnter", "FileType" }, {
        group = vim.api.nvim_create_augroup("config_right_dock", { clear = true }),
        callback = function(ev)
          if vim.bo[ev.buf].filetype == "sidekick_terminal" then
            vim.schedule(function()
              local win = agent_win()
              if win then
                close_explorer()
                if agent_width then
                  vim.api.nvim_win_set_width(win, agent_width)
                end
              end
            end)
          end
        end,
      })
    end,
  },
}
