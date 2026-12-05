local conversation = require('gitlab-review.ui.conversation')
local discussions = require('gitlab-review.gitlab.discussions')
local display = require('gitlab-review.ui.display')
local glab = require('gitlab-review.gitlab.glab')
local hints = require('gitlab-review.ui.hints')
local jump = require('gitlab-review.diffview.jump')
local keymaps = require('gitlab-review.diffview.keymaps')
local notify = require('gitlab-review.notify')
local panel = require('gitlab-review.ui.panel')
local state = require('gitlab-review.state')
local view = require('gitlab-review.diffview.view')

---@class GitlabReview.Review
local M = {}

--- Tell other parts of the editor, such as the statusline, that the drawn comments changed.
local function announce() vim.api.nvim_exec_autocmds('User', { pattern = 'GitlabReviewUpdated', modeline = false }) end

--- Remove the comments from the diff and close the comment windows.
---@public
function M.clear()
  keymaps.detach()
  -- The hints go before the conversation, so closing it draws no card again.
  hints.clear()
  conversation.close()
  display.hide()
  announce()
end

--- Draw the comments in the current diffview, when they belong to its repository.
---@public
function M.render()
  local current = state.current
  if not current or view.root() ~= current.root then
    return M.clear()
  end
  local targets = view.windows()
  conversation.close_if_gone(targets)
  hints.render(targets, current.discussions)
  keymaps.attach(targets)
  announce()
  display.refresh(targets)
  -- The cards around the conversation may have moved, or the diff window changed size.
  conversation.reposition()
  -- Diffview moves the cursor itself right after opening a file, so the jump comes after it.
  vim.schedule(jump.apply)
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
---@param on_done fun(loaded: GitlabReview.State)
local function fetch(root, merge_request, on_done)
  glab.discussions(root, merge_request.iid, function(raw, error)
    if error or not raw then
      return notify.error('Could not load the comments: ' .. (error or 'no answer'))
    end
    local loaded = { root = root, merge_request = merge_request, discussions = discussions.parse(raw) }
    state.current = loaded
    M.render()
    panel.update(loaded.merge_request, loaded.discussions)
    on_done(loaded)
  end)
end

--- Find the merge request of `branch`, then load its threads.
---@param root string
---@param branch string
local function load_branch(root, branch)
  notify.info('Looking for the merge request of ' .. branch)
  glab.find_merge_request(root, branch, function(merge_request, error)
    if not merge_request then
      return notify.warn(error or 'No merge request found')
    end
    fetch(
      root,
      merge_request,
      function(loaded) notify.info(('Loaded %d threads from !%d'):format(#loaded.discussions, merge_request.iid)) end
    )
  end)
end

--- Load the comments of the merge request for the branch checked out in the current diffview.
---@public
function M.load()
  local root = view.root()
  if not root then
    return notify.warn('Open a diffview first')
  end
  if vim.fn.executable('glab') == 0 then
    return notify.error('glab is not installed')
  end
  local branch = current_branch(root)
  if not branch then
    return notify.warn('No branch is checked out')
  end
  load_branch(root, branch)
end

--- Fetch the threads of the loaded merge request again.
---@public
function M.reload()
  local current = state.current
  if not current then
    return M.load()
  end
  fetch(current.root, current.merge_request, function() notify.info('Comments reloaded') end)
end

return M
