-- Reviewing changes (your own or an agent's), Zed style:
--   ␣gd / ␣gD  every changed file in one buffer (uncommitted / against the default branch)
--   ␣hv        inline diff in the real buffers; ␣hm diffs them against the default branch
--   ␣R…        comment on lines while reading, then send the review to the agent (␣Ra)

local function git(args)
  local out = vim.system(vim.list_extend({ "git" }, args), { text = true, cwd = LazyVim.root.git() }):wait()
  return out.code == 0 and vim.trim(out.stdout) or nil
end

--- origin's default branch, else a local main / master.
local function default_branch()
  local head = git({ "symbolic-ref", "--short", "refs/remotes/origin/HEAD" })
  if head and head ~= "" then
    return head
  end
  for _, branch in ipairs({ "main", "master" }) do
    if git({ "rev-parse", "--verify", "--quiet", branch }) then
      return branch
    end
  end
end

local inline_diff = false
local branch_base = false

return {
  {
    "martindur/zdiff.nvim",
    cmd = "Zdiff",
    keys = {
      { "<leader>gd", "<cmd>Zdiff<cr>", desc = "Review changes (uncommitted)" },
      {
        "<leader>gD",
        function()
          local base = default_branch()
          if base then
            vim.cmd.Zdiff(base)
          else
            vim.notify("No default branch found", vim.log.levels.WARN)
          end
        end,
        desc = "Review changes (vs default branch)",
      },
    },
    init = function()
      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("config_zdiff", { clear = true }),
        pattern = "zdiff",
        callback = function(ev)
          local function map(lhs, rhs, desc)
            vim.keymap.set("n", lhs, rhs, { buffer = ev.buf, silent = true, desc = desc })
          end
          map("<CR>", "<cmd>ZdiffOpen<cr>", "Open source line")
          map("<Tab>", "<cmd>ZdiffToggle<cr>", "Expand / collapse file")
          map("R", "<cmd>ZdiffRefresh<cr>", "Refresh")
          map("q", "<cmd>bdelete<cr>", "Close")
        end,
      })
    end,
  },

  {
    "lewis6991/gitsigns.nvim",
    keys = {
      {
        "<leader>hv",
        function()
          inline_diff = not inline_diff
          local gs = require("gitsigns")
          gs.toggle_linehl(inline_diff)
          gs.toggle_word_diff(inline_diff)
          gs.toggle_deleted(inline_diff)
        end,
        desc = "Toggle inline diff",
      },
      {
        "<leader>hm",
        function()
          local gs = require("gitsigns")
          if branch_base then
            branch_base = false
            gs.reset_base(true)
            vim.notify("Hunks: against the index")
            return
          end
          local branch = default_branch()
          local base = branch and git({ "merge-base", "HEAD", branch })
          if not base then
            vim.notify("No default branch found", vim.log.levels.WARN)
            return
          end
          branch_base = true
          gs.change_base(base, true)
          vim.notify("Hunks: against " .. branch)
        end,
        desc = "Toggle hunk base (index / default branch)",
      },
    },
  },

  {
    "smnatale/remark.nvim",
    cmd = {
      "RemarkComment",
      "RemarkComments",
      "RemarkEdit",
      "RemarkDelete",
      "RemarkDone",
      "RemarkView",
      "RemarkExport",
      "RemarkStart",
      "RemarkClear",
    },
    keys = {
      { "<leader>Rc", ":RemarkComment<cr>", mode = { "n", "x" }, desc = "Comment line/selection" },
      { "<leader>Rf", "<cmd>RemarkComment!<cr>", desc = "Comment file" },
      { "<leader>Rl", "<cmd>RemarkComments<cr>", desc = "List comments" },
      { "<leader>Re", "<cmd>RemarkEdit<cr>", desc = "Edit comment" },
      { "<leader>Rx", "<cmd>RemarkDelete<cr>", desc = "Delete comment" },
      { "<leader>Rv", "<cmd>RemarkView<cr>", desc = "View review" },
      { "<leader>Ra", "<cmd>RemarkExport agent<cr>", desc = "Send review to agent" },
      { "<leader>Rd", "<cmd>RemarkDone<cr>", desc = "Copy review to clipboard" },
      { "<leader>Rg", "<cmd>RemarkExport github<cr>", desc = "Export review to GitHub" },
      { "<leader>RC", "<cmd>RemarkClear<cr>", desc = "Clear all comments" },
    },
    opts = {},
    config = function(_, opts)
      local remark = require("remark")
      remark.setup(opts)
      -- Types the review into the agent panel's prompt (not submitted, so you can add to it).
      remark.register_exporter("agent", function(review)
        if #review.comments == 0 then
          vim.notify("No review comments", vim.log.levels.WARN)
          return
        end
        local text = vim.tbl_map(function(line)
          return { { line } }
        end, require("remark.exporters.text").lines(review))
        require("sidekick.cli").send({ text = text, focus = true })
      end)
    end,
  },
}
