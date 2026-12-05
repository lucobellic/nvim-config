---@class GitlabReview.AnchorSpot
---@field row integer Window row right after the line, counted from the window top
---@field room integer Rows left from there to the bottom of the window

---Places floating windows right under a line of a diff window, over blank rows that keep code visible.
---@class GitlabReview.Anchor
local M = {}

--- Whether `window` still shows `line` of `buffer`. Diffview can show another, shorter file in the
--- same window before the comments are drawn again.
---@param window integer
---@param buffer integer
---@param line integer
---@return boolean
local function still_shows(window, buffer, line)
  return vim.api.nvim_win_is_valid(window)
    and vim.api.nvim_win_get_buf(window) == buffer
    and line <= vim.api.nvim_buf_line_count(buffer)
end

--- Screen row of the last row of `line`, counted from 1, or nil when the line is out of view.
--- A long line can wrap over several rows, and windows go below the last one.
---@param window integer
---@param line integer
---@return integer?
local function last_row(window, line)
  local first = vim.fn.screenpos(window, line, 1).row
  if first == 0 then
    return nil
  end
  -- The rows of a line also count the blank rows attached above it, which are not part of the line.
  local height = vim.api.nvim_win_text_height(window, { start_row = line - 1, end_row = line - 1 })
  return first + height.all - height.fill - 1
end

--- Where a window placed under `line` of `buffer` starts, or nil when the line is out of view.
---@public
---@param window integer
---@param buffer integer
---@param line integer
---@return GitlabReview.AnchorSpot?
function M.below(window, buffer, line)
  local row = still_shows(window, buffer, line) and last_row(window, line)
  if not row then
    return nil
  end
  local info = vim.fn.getwininfo(window)[1]
  local last_text_row = info.winrow + info.winbar + info.height - 1
  return { row = row - info.winrow + 1, room = last_text_row - row }
end

--- Leave `rows` blank rows under `line`, so a window placed there covers no code.
---@public
---@param namespace integer
---@param buffer integer
---@param line integer
---@param rows integer
---@return integer mark Identifier to remove the blank rows later
function M.add_spacer(namespace, buffer, line, rows)
  local blank = vim.iter(vim.fn.range(rows)):map(function() return {} end):totable()
  return vim.api.nvim_buf_set_extmark(buffer, namespace, line - 1, 0, { virt_lines = blank })
end

return M
