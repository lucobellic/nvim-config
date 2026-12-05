local format = require('gitlab-review.format')

local M = {}

local namespace = vim.api.nvim_create_namespace('gitlab-review-inline')

-- Threads drawn in each buffer, by line number, so a reply finds the one under the cursor.
---@type table<integer, table<integer, GitlabReview.Discussion[]>>
local drawn = {}

--- Remove every thread drawn in the diff.
function M.clear()
  for buffer in pairs(drawn) do
    if vim.api.nvim_buf_is_valid(buffer) then
      vim.api.nvim_buf_clear_namespace(buffer, namespace, 0, -1)
    end
  end
  drawn = {}
end

--- Line where a thread sits in `target`, if it belongs there. A comment on an unchanged line
--- has a line number on both sides, so it only shows on the new side.
---@param position GitlabReview.Position
---@param target GitlabReview.DiffWindow
---@return integer?
local function anchor(position, target)
  if target.side == 'new' and position.new_path == target.path then
    return position.new_line
  end
  if target.side == 'old' and position.old_path == target.path and not position.new_line then
    return position.old_line
  end
  return nil
end

--- Draw the threads of one window below the lines they comment on.
---@param target GitlabReview.DiffWindow
---@param discussions GitlabReview.Discussion[]
local function draw(target, discussions)
  local line_count = vim.api.nvim_buf_line_count(target.buffer)
  local info = vim.fn.getwininfo(target.window)[1]
  local width = info.width - info.textoff
  local by_line = drawn[target.buffer] or {}
  drawn[target.buffer] = by_line

  for _, discussion in ipairs(discussions) do
    local line = discussion.position and anchor(discussion.position, target)
    if line and line <= line_count then
      by_line[line] = by_line[line] or {}
      table.insert(by_line[line], discussion)
      vim.api.nvim_buf_set_extmark(target.buffer, namespace, line - 1, 0, {
        virt_lines = format.lines(discussion, width),
      })
    end
  end
end

--- Draw the threads in the given diff windows, replacing what was drawn before.
---@param targets GitlabReview.DiffWindow[]
---@param discussions GitlabReview.Discussion[]
function M.render(targets, discussions)
  M.clear()
  for _, target in ipairs(targets) do
    draw(target, discussions)
  end
end

--- Number of threads drawn in `buffer`, or nil when the comments are not loaded in it.
---@param buffer integer
---@return integer?
function M.count(buffer)
  local by_line = drawn[buffer]
  if not by_line then
    return nil
  end
  return vim.iter(vim.tbl_values(by_line)):fold(0, function(total, threads) return total + #threads end)
end

--- Threads drawn on the cursor line of the current window.
---@return GitlabReview.Discussion[]
function M.under_cursor()
  local by_line = drawn[vim.api.nvim_get_current_buf()] or {}
  return by_line[vim.api.nvim_win_get_cursor(0)[1]] or {}
end

return M
