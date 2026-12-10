-- Restart Neovim after changing.
local use_intellij = true

return {
  {
    "mfussenegger/nvim-jdtls",
    cond = not use_intellij,
    -- NOTE: When it comes to protos, do this:
    -- 1. JdtUpdateConfig (99% of the time will pick up anything and be good to go)
    opts = {
      jdtls = {
        -- handlers = {
        --   ["$/progress"] = function() end,
        -- },
      },
      settings = {
        java = {
          configuration = {
            runtimes = {
              {
                name = "JavaSE-17",
                path = "/opt/homebrew/opt/sdkman-cli/libexec/candidates/java/17.0.20-tem",
              },
              {
                name = "JavaSE-11",
                path = "/opt/homebrew/opt/sdkman-cli/libexec/candidates/java/11.0.32-tem",
              },
              {
                name = "JavaSE-21",
                path = "/opt/homebrew/opt/sdkman-cli/libexec/candidates/java/21.0.12-tem",
              },
              {
                name = "JavaSE-25",
                path = "/opt/homebrew/opt/sdkman-cli/libexec/candidates/java/25.0.4-tem",
              },
            },
          },
          format = {
            enabled = false,
            -- settings = {
            --   url = vim.fn.expand("~/.config/nvim/java-formatter.xml"),
            -- },
          },
        },
      },
    },
  },
  {
    "AlexandrosAlexiou/intellij-server.nvim",
    cond = use_intellij,
    ft = { "java", "kotlin" },
    dependencies = { "mfussenegger/nvim-dap" },
    opts = function()
      return {
        capabilities = LazyVim.has("blink.cmp") and require("blink.cmp").get_lsp_capabilities() or nil,
        inlay_hints = { enabled = false },
      }
    end,
    -- runs in place of of `build = ":IntellijServerInstall"`, which re-downloads ~370 MB on every plugin update and starts before the download finishes.
    config = function(_, opts)
      local intellij = require("intellij-server")
      local installer = require("intellij-server.installer")

      -- is_installed() also checks the server version pinned by the plugin, so updates reinstall here.
      if installer.is_installed() then
        intellij.setup(opts)
        return
      end

      installer.install({
        on_complete = function(ok)
          if not ok then
            return
          end

          intellij.setup(opts)

          -- The FileType events that lazy-loaded the plugin fired before setup existed.
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if
              vim.api.nvim_buf_is_loaded(buf)
              and vim.bo[buf].buftype == ""
              and vim.tbl_contains(intellij.config.filetypes, vim.bo[buf].filetype)
            then
              intellij.start(buf)
            end
          end
        end,
      })
    end,
  },
  {
    "saghen/blink.cmp",
    optional = true,
    opts = use_intellij and {
      -- intellij-server inserts brackets itself.
      completion = { accept = { auto_brackets = { blocked_filetypes = { "java", "kotlin" } } } },
    } or {},
  },
  {
    "mfussenegger/nvim-dap",
    optional = true,
    opts = function()
      local dap = require("dap")

      -- intellij-server registers its own configurations; the "java" adapter only exists with nvim-jdtls.
      if use_intellij then
        dap.configurations.java = nil
        return
      end

      -- Simple configuration to attach to remote java debug process
      -- Taken directly from https://github.com/mfussenegger/nvim-dap/wiki/Java
      dap.configurations.java = {
        {
          type = "java",
          request = "attach",
          name = "Debug (Attach) - Remote",
          hostName = "127.0.0.1",
          port = 5005,
        },
      }
    end,
    dependencies = {
      {
        "mason-org/mason.nvim",
        opts = { ensure_installed = { "java-debug-adapter", "java-test" } },
      },
    },
  },
}
