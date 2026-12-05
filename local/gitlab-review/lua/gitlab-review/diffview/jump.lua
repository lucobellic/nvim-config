local notify = require('gitlab-review.notify')
local state = require('gitlab-review.state')
local view = require('gitlab-review.diffview.view')

---@class GitlabReview.Jump
---@field path string File path on the side to show
---@field side GitlabReview.Side
---@field line integer

---@class GitlabReview.DiffviewJump
local M = {}

-- Line to move to once diffview shows the file of a thread picked in the panel or the picker.
---@type GitlabReview.Jump?
local pending = nil

--- A comment on a removed line opens on the old side, every other one on the new side.
---@param position GitlabReview.Position
---@return GitlabReview.Jump
local function from_position(position)
  if position.new_line then
    return { path = position.new_path, side = 'new', line = position.new_line }
  end
  return { path = position.old_path, side = 'old', line = position.old_line or 1 }
end

---@param jump GitlabReview.Jump
---@return GitlabReview.DiffWindow?
local function find_window(jump)
  return vim.iter(view.windows()):find(
    ---@param window GitlabReview.DiffWindow
    function(window) return window.path == jump.path and window.side == jump.side end
  )
end

---@param target GitlabReview.DiffWindow
---@param line integer
local function move_cursor(target, line)
  vim.api.nvim_set_current_win(target.window)
  vim.api.nvim_win_set_cursor(target.window, { math.min(line, vim.api.nvim_buf_line_count(target.buffer)), 0 })
  vim.cmd.normal({ 'zz', bang = true })
end

--- Move to the line of the picked thread, once diffview shows its file. Until then the jump waits.
---@public
function M.apply()
  local jump = pending
  local target = jump and find_window(jump)
  if not (jump and target) then
    return
  end
  pending = nil
  move_cursor(target, jump.line)
end

--- Open the file of the thread at `position`, then move to its line.
---@param position GitlabReview.Position
local function start(position)
  pending = from_position(position)
  -- Diffview lists a file under its new path, even when it was renamed or deleted.
  if not view.show_file(position.new_path) then
    pending = nil
    return notify.warn(position.new_path .. ' is not part of this diffview')
  end
  -- When the file is already shown, diffview sends no event, so try right away too.
  vim.schedule(M.apply)
end

--- Show the line of a thread in the diffview.
---@public
---@param discussion GitlabReview.Discussion
function M.to(discussion)
  local current = state.current
  local position = discussion.position
  if not (current and position) then
    return notify.warn('This comment is not on a file line')
  end
  if view.root() ~= current.root then
    return notify.warn('Open the diffview of this merge request first')
  end
  start(position)
end

return M
