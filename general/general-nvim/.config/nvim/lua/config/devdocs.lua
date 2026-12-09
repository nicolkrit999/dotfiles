-- devdocs.nvim registers :DevDocs without completion; this adds Tab completion for the sub-commands and doc names.
local M = {}

local SUBCOMMANDS = { "fetch", "install", "get", "delete" }

local function load_plugin()
  require("lazy").load({ plugins = { "devdocs.nvim" } })
  return package.loaded["devdocs"] ~= nil
end

local function complete(arglead, cmdline)
  local args = vim.split(vim.trim(cmdline), "%s+")
  local typing_sub = #args < 2 or (#args == 2 and not cmdline:match("%s$"))
  local candidates = SUBCOMMANDS
  if not typing_sub then
    candidates = {}
    if not load_plugin() then
      return {}
    end
    local devdocs = require("devdocs")
    if args[2] == "install" then
      local ok, docs = pcall(devdocs.GetAllDocs)
      for _, doc in ipairs(ok and docs or {}) do
        candidates[#candidates + 1] = doc.slug
      end
    elseif args[2] == "get" or args[2] == "delete" then
      local ok, docs = pcall(devdocs.GetInstalledDocs)
      candidates = ok and docs or {}
    end
  end
  return vim.tbl_filter(function(c)
    return vim.startswith(c, arglead)
  end, candidates)
end

-- Before the plugin loads: a stub that loads it (on Tab or on run). The plugin's setup then replaces it.
function M.stub()
  vim.api.nvim_create_user_command("DevDocs", function(o)
    if load_plugin() then
      vim.cmd("DevDocs " .. o.args)
    end
  end, { nargs = "*", complete = complete, desc = "DevDocs: fetch, install, get or delete documentation" })
end

-- The plugin defines :DevDocs inside setup() without completion, so the definition is wrapped once.
function M.setup()
  local create = vim.api.nvim_create_user_command
  vim.api.nvim_create_user_command = function(name, command, opts)
    if name == "DevDocs" then
      opts = vim.tbl_extend("force", opts or {}, { complete = complete })
    end
    return create(name, command, opts)
  end
  M.tidy()
  local ok, err = pcall(require("devdocs").setup, {})
  vim.api.nvim_create_user_command = create
  if not ok then
    error(err)
  end
end

-- pandoc's gfm output keeps Javadoc cruft (link titles, `lang-java` fence info, backticks around ", " between links).
-- Cleaned in the buffer only (the file on disk stays raw) so render-markdown shows a readable page.
function M.tidy()
  vim.api.nvim_create_autocmd("BufReadPost", {
    group = vim.api.nvim_create_augroup("DevDocsTidy", { clear = true }),
    pattern = "*/devdocs/docs/*.md",
    desc = "DevDocs: strip pandoc/Javadoc clutter from doc buffers",
    callback = function(ev)
      local lines = vim.api.nvim_buf_get_lines(ev.buf, 0, -1, false)
      for i, l in ipairs(lines) do
        l = l:gsub('(%]%([^%s%)]*)%s+"[^"]*"%)', "%1)") -- link titles
        l = l:gsub("^(`+)%s*lang%-(%w+)", "%1%2") -- ``` lang-java -> ```java
        if l:find("](", 1, true) then
          l = l:gsub("`(%s*[,<>]+%s*)`", "%1") -- `, ` between links
        end
        lines[i] = l
      end
      vim.api.nvim_buf_set_lines(ev.buf, 0, -1, false, lines)
      vim.bo[ev.buf].modified = false
    end,
  })
end

return M
