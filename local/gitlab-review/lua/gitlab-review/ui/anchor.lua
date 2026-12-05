---@class GitlabReview.AnchorSpot
---@field row integer Window row right after the line, counted from the window top
---@field room integer Rows left from there to the bottom of the window

---@class GitlabReview.Spacer
---@field namespace integer
---@field buffer integer Diff buffer holding the blank rows
---@field line integer Line the blank rows sit under, starting at 1
---@field rows integer
---@field mark? integer Set while the blank rows are in the diff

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

--- Whether `line` of `buffer` scrolled above the top of `window`.
---@public
---@param window integer
---@param buffer integer
---@param line integer
---@return boolean
function M.is_above_view(window, buffer, line)
  return still_shows(window, buffer, line) and line < vim.fn.getwininfo(window)[1].topline
end

--- Blank rows of `spacer` still shown at the top of `window` after its line scrolled just above the
--- view. Neovim scrolls through blank rows like through text, so they can stay in view on their own.
---@public
---@param window integer
---@param spacer GitlabReview.Spacer
---@return integer
function M.rows_left_at_top(window, spacer)
  local shown_line = spacer.mark and still_shows(window, spacer.buffer, spacer.line)
  if not (shown_line and vim.fn.getwininfo(window)[1].topline == spacer.line + 1) then
    return 0
  end
  local rows_above_top = vim.api.nvim_win_call(window, vim.fn.winsaveview).topfill or 0
  return math.min(rows_above_top, spacer.rows)
end

--- Blank rows under a line, where a floating window sits so it covers no code. Removing them while
--- their line sits above the view would make the scroll jump, so callers only remove them when the
--- line is visible or below the view.
---@public
---@param namespace integer
---@param buffer integer
---@param line integer
---@param rows integer
---@return GitlabReview.Spacer
function M.spacer(namespace, buffer, line, rows)
  return { namespace = namespace, buffer = buffer, line = line, rows = rows }
end

--- Add the blank rows of `spacer`, unless they are already in the diff.
---@public
---@param spacer GitlabReview.Spacer
function M.reserve(spacer)
  if spacer.mark or not vim.api.nvim_buf_is_valid(spacer.buffer) then
    return
  end
  local blank = vim.iter(vim.fn.range(spacer.rows)):map(function() return {} end):totable()
  spacer.mark =
    vim.api.nvim_buf_set_extmark(spacer.buffer, spacer.namespace, spacer.line - 1, 0, { virt_lines = blank })
end

--- Remove the blank rows of `spacer` from the diff.
---@public
---@param spacer GitlabReview.Spacer
function M.release(spacer)
  if spacer.mark and vim.api.nvim_buf_is_valid(spacer.buffer) then
    vim.api.nvim_buf_del_extmark(spacer.buffer, spacer.namespace, spacer.mark)
  end
  spacer.mark = nil
end

return M
