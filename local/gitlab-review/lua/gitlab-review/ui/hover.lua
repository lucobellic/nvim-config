local floating = require('gitlab-review.ui.floating')
local hints = require('gitlab-review.ui.hints')
local markdown = require('gitlab-review.ui.markdown')

---@class GitlabReview.HoverState
---@field window? integer
---@field key? string What the window shows, so moving along the same line does not redraw it

---One floating window under the cursor, showing the threads of the cursor line.
---@class GitlabReview.Hover
local M = {}

local namespace = vim.api.nvim_create_namespace('gitlab-review-float')
local max_width = 80
local max_height = 20

---@type GitlabReview.HoverState
local state = {}

---@return boolean
local function is_open() return state.window ~= nil and vim.api.nvim_win_is_valid(state.window) end

--- Close the window.
---@public
function M.hide()
  if is_open() then
    vim.api.nvim_win_close(state.window, true)
  end
  state.window = nil
  state.key = nil
end

--- Columns the widest line needs, within the size limits.
---@param lines GitlabReview.MarkdownLine[]
---@return integer
local function width_of(lines)
  local widest = vim
    .iter(lines)
    :fold(0, function(width, line) return math.max(width, vim.fn.strdisplaywidth(line.text)) end)
  return floating.at_least_min_width(math.min(widest, max_width, vim.o.columns - 4))
end

--- Open the window below the cursor, as tall as its wrapped text within the size limit.
---@param lines GitlabReview.MarkdownLine[]
---@return integer window
local function open_window(lines)
  local buffer = markdown.create_buffer(namespace, lines)
  local window = vim.api.nvim_open_win(buffer, false, {
    relative = 'cursor',
    row = 1,
    col = 0,
    width = width_of(lines),
    height = 1,
    style = 'minimal',
    border = floating.border(),
    title = ' GitLab ',
  })
  floating.wrap(window)
  vim.api.nvim_win_set_config(window, { height = math.min(floating.text_height(window), max_height) })
  markdown.render(buffer, window)
  return window
end

--- What the window shows for the threads on the cursor line of `window`.
---@param window integer
---@param discussions GitlabReview.Discussion[]
---@return string
local function key_of(window, discussions)
  local ids = vim.iter(discussions):map(function(discussion) return discussion.id end):join(',')
  return ('%d:%d:%s'):format(window, vim.api.nvim_win_get_cursor(window)[1], ids)
end

--- Show the threads of the cursor line, or hide the window when the line has none.
---@public
function M.update()
  local current = vim.api.nvim_get_current_win()
  if current == state.window then
    return
  end

  local discussions = hints.at_cursor()
  if #discussions == 0 then
    return M.hide()
  end

  local key = key_of(current, discussions)
  if key ~= state.key or not is_open() then
    M.hide()
    state.window = open_window(markdown.threads(discussions))
    state.key = key
  end
end

--- Draw the window again, for example after the threads were reloaded.
---@public
function M.refresh()
  state.key = nil
  M.update()
end

return M
