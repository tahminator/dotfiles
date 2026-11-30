-- return {}

local highlights = require("neo-tree.ui.highlights")
local nt_utils = require("neo-tree.utils")

local function compute_git_diff_stats(root)
  local stats = {}

  local numstat = vim.fn.systemlist({ "git", "-C", root, "diff", "--numstat", "HEAD" })
  if vim.v.shell_error == 0 then
    for _, line in ipairs(numstat) do
      local added, deleted, file = line:match("^(%S+)\t(%S+)\t(.+)$")
      if file and not file:find(" => ", 1, true) and added ~= "-" then
        local path = nt_utils.normalize_path(root .. "/" .. file)
        stats[path] = { added = tonumber(added) or 0, deleted = tonumber(deleted) or 0 }
      end
    end
  end

  local untracked = vim.fn.systemlist({ "git", "-C", root, "ls-files", "--others", "--exclude-standard" })
  if vim.v.shell_error == 0 then
    for _, file in ipairs(untracked) do
      local path = nt_utils.normalize_path(root .. "/" .. file)
      local ok, lines = pcall(vim.fn.readfile, path)
      if ok then
        stats[path] = { added = #lines, deleted = 0 }
      end
    end
  end

  return stats
end

return {
  "nvim-neo-tree/neo-tree.nvim",
  opts = {
    default_component_configs = {
      file_size = {
        enabled = false,
      },
      type = {
        enabled = false,
      },
      last_modified = {
        enabled = false,
      },
      created = {
        enabled = false,
      },
    },
    event_handlers = {
      {
        event = "before_git_status",
        handler = function(args)
          if vim.fs.normalize(args.git_root) ~= vim.fs.normalize(vim.uv.os_homedir()) then
            return
          end
          -- Scanning ignored home directories can trigger macOS app-data prompts.
          for i, value in ipairs(args.status_args) do
            if value:match("^%-%-ignored=") then
              args.status_args[i] = "--ignored=no"
            end
          end
        end,
      },
      {
        event = "neo_tree_buffer_enter",
        handler = function(arg)
          vim.cmd([[
          setlocal relativenumber
        ]])
        end,
      },
      {
        event = "before_render",
        handler = function(state)
          if state.name == "git_status" and state.path then
            state.git_diff_stats = compute_git_diff_stats(state.path)
          end
        end,
      },
    },
    use_popups_for_input = false,
    window = {
      fuzzy_finder_mappings = {
        ["<C-j>"] = "move_cursor_up",
        ["<C-k>"] = "move_cursor_down",
      },
    },
    filesystem = {
      filtered_items = {
        visible = false,
        hide_dotfiles = false,
      },
    },
    git_status = {
      -- Custom component showing per-file +added/-removed line counts,
      -- fed from `state.git_diff_stats` populated by the `before_render` handler above.
      components = {
        diff_stat = function(_, node, state)
          if node.type ~= "file" then
            return {}
          end
          local stat = state.git_diff_stats and state.git_diff_stats[node.path]
          if not stat then
            return {}
          end
          local result = {}
          if stat.added and stat.added > 0 then
            table.insert(result, { text = "+" .. stat.added .. " ", highlight = highlights.GIT_ADDED })
          end
          if stat.deleted and stat.deleted > 0 then
            table.insert(result, { text = "-" .. stat.deleted .. " ", highlight = highlights.GIT_DELETED })
          end
          return result
        end,
      },
      renderers = {
        file = {
          { "indent" },
          { "icon" },
          {
            "container",
            content = {
              { "name", zindex = 10 },
              { "symlink_target", zindex = 10, highlight = "NeoTreeSymbolicLinkTarget" },
              { "clipboard", zindex = 10 },
              { "bufnr", zindex = 10 },
              { "modified", zindex = 20, align = "right" },
              { "diagnostics", zindex = 20, align = "right" },
              { "diff_stat", zindex = 10, align = "right" },
              { "git_status", zindex = 10, align = "right" },
              { "file_size", zindex = 10, align = "right" },
              { "type", zindex = 10, align = "right" },
              { "last_modified", zindex = 10, align = "right" },
              { "created", zindex = 10, align = "right" },
            },
          },
        },
      },
    },
  },
  keys = {
    {
      "<leader>fe",
      function()
        require("neo-tree.command").execute({ toggle = true, dir = vim.fn.getcwd() })
      end,
      desc = "Explorer NeoTree (cwd)",
    },
    { "<leader>e", "<leader>fe", desc = "Explorer NeoTree (cwd)", remap = true },
    {
      "<leader>fE",
      function()
        require("neo-tree.command").execute({ toggle = true, dir = LazyVim.root() })
      end,
      desc = "Explorer NeoTree (Root Dir)",
    },
    { "<leader>E", "<leader>fE", desc = "Explorer NeoTree (Root Dir)", remap = true },
  },
}
