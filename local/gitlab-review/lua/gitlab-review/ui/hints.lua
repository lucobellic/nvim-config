local markdown = require('gitlab-review.ui.markdown')

---@class GitlabReview.Hints
local M = {}

-- Comments are diagnostics in their own group, so the usual diagnostic keys move between them
-- and the statuscolumn shows them, without mixing them with language server results.
local namespace = vim.api.nvim_create_namespace('gitlab-review')
local hint = vim.diagnostic.severity.HINT

vim.diagnostic.config({
  virtual_text = false,
  virtual_lines = false,
  underline = true,
  -- By default Neovim waits until the user leaves insert mode in the diff itself before drawing hints
  -- set while typing. Replies are typed in another window, so without this the gutter icons vanish.
  update_in_insert = true,
  signs = {
    -- nf-oct-comment_discussion
    text = { [hint] = '\u{f442}' },
    numhl = { [hint] = 'DiagnosticHint' },
  },
}, namespace)

-- Buffers that received the comments, even when none sits in them.
---@type table<integer, true>
local shown = {}

--- Remove the comments from every diff buffer.
---@public
function M.clear()
  vim
    .iter(vim.tbl_keys(shown))
    :filter(vim.api.nvim_buf_is_valid)
    :each(function(buffer) vim.diagnostic.reset(namespace, buffer) end)
  shown = {}
end

--- Line where a thread sits in `target`, if it belongs there. A comment on an unchanged line
--- has a line number on both sides, so it only shows on the new side.
---@param position GitlabReview.Position
---@param target GitlabReview.DiffWindow
---@return integer?
local function line_in(position, target)
  if target.side == 'new' and position.new_path == target.path then
    return position.new_line
  end
  if target.side == 'old' and position.old_path == target.path and not position.new_line then
    return position.old_line
  end
  return nil
end

--- A hint that covers the whole commented line and carries the full thread.
---@param discussion GitlabReview.Discussion
---@param buffer integer
---@param line integer
---@return vim.Diagnostic.Set
local function to_diagnostic(discussion, buffer, line)
  local text = vim.api.nvim_buf_get_lines(buffer, line - 1, line, false)[1] or ''
  return {
    lnum = line - 1,
    col = 0,
    end_col = #text,
    severity = hint,
    source = 'GitLab',
    message = markdown.text(discussion),
    user_data = { discussion = discussion },
  }
end

--- Hints for the threads that sit in the buffer of `target`.
---@param target GitlabReview.DiffWindow
---@param discussions GitlabReview.Discussion[]
---@return vim.Diagnostic.Set[]
local function diagnostics_for(target, discussions)
  local line_count = vim.api.nvim_buf_line_count(target.buffer)
  return vim
    .iter(discussions)
    :map(function(discussion)
      local line = discussion.position and line_in(discussion.position, target)
      if line and line <= line_count then
        return to_diagnostic(discussion, target.buffer, line)
      end
    end)
    :totable()
end

--- Show the threads as hints in the given diff windows, replacing the previous ones.
---@public
---@param targets GitlabReview.DiffWindow[]
---@param discussions GitlabReview.Discussion[]
function M.render(targets, discussions)
  M.clear()
  for _, target in ipairs(targets) do
    vim.diagnostic.set(namespace, target.buffer, diagnostics_for(target, discussions))
    shown[target.buffer] = true
  end
end

--- Number of threads in `buffer`, or nil when the comments are not loaded in it.
---@public
---@param buffer integer
---@return integer?
function M.count(buffer)
  if not shown[buffer] then
    return nil
  end
  return #vim.diagnostic.get(buffer, { namespace = namespace })
end

--- Threads of `buffer`, grouped by the line they sit on, starting at 1.
---@public
---@param buffer integer
---@return table<integer, GitlabReview.Discussion[]>
function M.by_line(buffer)
  return vim.iter(vim.diagnostic.get(buffer, { namespace = namespace })):fold({}, function(groups, diagnostic)
    local line = diagnostic.lnum + 1
    groups[line] = groups[line] or {}
    table.insert(groups[line], diagnostic.user_data.discussion)
    return groups
  end)
end

--- Threads on the cursor line of the current window.
---@public
---@return GitlabReview.Discussion[]
function M.at_cursor()
  local diagnostics = vim.diagnostic.get(0, { namespace = namespace, lnum = vim.api.nvim_win_get_cursor(0)[1] - 1 })
  return vim.iter(diagnostics):map(function(diagnostic) return diagnostic.user_data.discussion end):totable()
end

return M
