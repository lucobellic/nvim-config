local diffview = require('gitlab-review.diffview')
local discussions_util = require('gitlab-review.discussions')
local editor = require('gitlab-review.editor')
local glab = require('gitlab-review.glab')
local inline = require('gitlab-review.inline')
local panel = require('gitlab-review.panel')

---@class GitlabReview.State
---@field root string Repository the comments belong to
---@field merge_request GitlabReview.MergeRequest
---@field discussions GitlabReview.Discussion[]

---@class GitlabReview
local M = {}

---@type GitlabReview.State?
local state = nil

local highlights = {
  GitlabReviewAuthor = 'Title',
  GitlabReviewBorder = 'DiagnosticInfo',
  GitlabReviewLocation = 'Directory',
  GitlabReviewOpen = 'DiagnosticWarn',
  GitlabReviewResolved = 'DiagnosticOk',
  GitlabReviewText = 'Comment',
  GitlabReviewTitle = 'Title',
}

---@param message string
---@param level? integer
local function notify(message, level) vim.notify(message, level or vim.log.levels.INFO, { title = 'GitLab review' }) end

local function set_highlights()
  for group, link in pairs(highlights) do
    vim.api.nvim_set_hl(0, group, { link = link, default = true })
  end
end

--- Tell other parts of the editor, such as the statusline, that the drawn comments changed.
local function announce() vim.api.nvim_exec_autocmds('User', { pattern = 'GitlabReviewUpdated', modeline = false }) end

local function clear()
  inline.clear()
  announce()
end

--- Draw the comments in the current diffview, when they belong to its repository.
local function render()
  if not state or diffview.root() ~= state.root then
    return clear()
  end
  inline.render(diffview.windows(), state.discussions)
  announce()
end

--- The branch checked out in the repository, or nil when no branch is checked out.
---@param root string
---@return string?
local function current_branch(root)
  local result = vim.system({ 'git', 'branch', '--show-current' }, { cwd = root, text = true }):wait()
  local branch = vim.trim(result.stdout or '')
  return branch ~= '' and branch or nil
end

--- Fetch the threads of the merge request, then draw them in the diff and the panel.
---@param root string
---@param merge_request GitlabReview.MergeRequest
---@param on_done fun()
local function fetch(root, merge_request, on_done)
  glab.discussions(root, merge_request.iid, function(raw, error)
    if error or not raw then
      return notify('Could not load the comments: ' .. (error or 'no answer'), vim.log.levels.ERROR)
    end
    state = { root = root, merge_request = merge_request, discussions = discussions_util.parse(raw) }
    render()
    panel.update(state.merge_request, state.discussions)
    on_done()
  end)
end

--- Load the comments of the merge request for the branch checked out in the current diffview.
function M.load()
  local root = diffview.root()
  if not root then
    return notify('Open a diffview first', vim.log.levels.WARN)
  end
  if vim.fn.executable('glab') == 0 then
    return notify('glab is not installed', vim.log.levels.ERROR)
  end
  local branch = current_branch(root)
  if not branch then
    return notify('No branch is checked out', vim.log.levels.WARN)
  end

  notify('Looking for the merge request of ' .. branch)
  glab.find_merge_request(root, branch, function(merge_request, error)
    if not merge_request then
      return notify(error or 'No merge request found', vim.log.levels.WARN)
    end
    fetch(
      root,
      merge_request,
      function() notify(('Loaded %d threads from !%d'):format(#state.discussions, merge_request.iid)) end
    )
  end)
end

--- Fetch the threads of the loaded merge request again.
function M.reload()
  if not state then
    return M.load()
  end
  fetch(state.root, state.merge_request, function() notify('Comments reloaded') end)
end

--- Open or close the panel listing every thread, including those not tied to a file line.
function M.toggle_panel()
  if not state then
    return notify('Load the comments first', vim.log.levels.WARN)
  end
  panel.toggle(state.merge_request, state.discussions)
end

--- Use the only thread under the cursor, or let the user pick one when several share the line.
---@param candidates GitlabReview.Discussion[]
---@param on_pick fun(discussion?: GitlabReview.Discussion)
local function pick(candidates, on_pick)
  if #candidates <= 1 then
    return on_pick(candidates[1])
  end
  vim.ui.select(candidates, {
    prompt = 'Reply to',
    ---@param discussion GitlabReview.Discussion
    format_item = function(discussion)
      local first = discussion.notes[1]
      return first.author .. ': ' .. vim.split(first.body, '\n')[1]
    end,
  }, on_pick)
end

--- Write a reply to the thread under the cursor, in the diff or in the panel.
function M.reply()
  local current = state
  if not current then
    return notify('Load the comments first', vim.log.levels.WARN)
  end

  local candidates = panel.is_current() and panel.under_cursor() or inline.under_cursor()
  pick(candidates, function(discussion)
    if not discussion then
      return notify('No comment under the cursor', vim.log.levels.WARN)
    end

    editor.open('Reply to ' .. discussion.notes[1].author, function(body, close)
      glab.reply(current.root, current.merge_request.iid, discussion.id, body, function(_, error)
        if error then
          return notify('Could not send the reply: ' .. error, vim.log.levels.ERROR)
        end
        close()
        M.reload()
      end)
    end)
  end)
end

--- Number of comment threads shown in `buffer`, or nil when the comments are not loaded in it.
---@param buffer integer
---@return integer?
function M.count(buffer) return inline.count(buffer) end

local subcommands = {
  load = M.load,
  reload = M.reload,
  panel = M.toggle_panel,
  reply = M.reply,
}

function M.setup()
  set_highlights()
  local group = vim.api.nvim_create_augroup('gitlab-review', { clear = true })

  vim.api.nvim_create_autocmd('ColorScheme', { group = group, callback = set_highlights })

  -- Draw again when diffview shows another file or another layout, or when its tab comes back.
  vim.api.nvim_create_autocmd('User', {
    group = group,
    pattern = { 'DiffviewDiffBufWinEnter', 'DiffviewViewEnter', 'DiffviewViewPostLayout' },
    callback = render,
  })
  -- The new side is often the real file, so the comments must not stay once diffview is gone.
  vim.api.nvim_create_autocmd('User', {
    group = group,
    pattern = { 'DiffviewViewLeave', 'DiffviewViewClosed' },
    callback = clear,
  })

  vim.api.nvim_create_user_command('GitlabReview', function(command)
    local action = subcommands[command.args]
    if not action then
      return notify('Usage: :GitlabReview load|reload|panel|reply', vim.log.levels.ERROR)
    end
    action()
  end, {
    nargs = 1,
    complete = function() return vim.tbl_keys(subcommands) end,
    desc = 'Show and answer GitLab merge request comments in diffview',
  })
end

return M
