local cards = require('gitlab-review.ui.cards')
local conversation = require('gitlab-review.ui.conversation')
local hover = require('gitlab-review.ui.hover')

---How comments show in the diff: every one opened, or only the one under the cursor.
---@alias GitlabReview.DisplayMode 'all'|'hover'

---@class GitlabReview.DisplayState
---@field mode GitlabReview.DisplayMode
---@field hidden boolean Keeps only the hints in the gutter until the user shows the comment windows

---@class GitlabReview.Display
local M = {}

---@type GitlabReview.DisplayState
-- Comment windows start hidden, so the diff stays clean until the user asks for them.
local state = { mode = 'all', hidden = true }

---@return boolean
local function showing_all() return not state.hidden and state.mode == 'all' end

---@return boolean
local function showing_hover() return not state.hidden and state.mode == 'hover' end

--- Close every comment window. The hints in the gutter stay.
---@public
function M.hide()
  cards.clear()
  hover.hide()
end

--- Show the comments the way the user picked, after the threads or the shown files changed.
---@public
---@param targets GitlabReview.DiffWindow[]
function M.refresh(targets)
  M.hide()
  if showing_all() then
    -- The line being answered already shows its thread in the conversation.
    cards.render(targets, conversation.covers)
  elseif showing_hover() then
    hover.refresh()
  end
end

--- Follow the cursor when comments show on hover.
---@public
function M.update()
  if showing_hover() then
    hover.update()
  end
end

--- Keep the opened comments on their lines after a scroll or a resize.
---@public
function M.reposition()
  if showing_all() then
    cards.reposition()
  end
end

--- Switch between every comment opened and only the one under the cursor.
---@public
---@param targets GitlabReview.DiffWindow[]
---@return GitlabReview.DisplayMode
function M.cycle(targets)
  state.mode = state.mode == 'all' and 'hover' or 'all'
  M.refresh(targets)
  return state.mode
end

--- Hide every comment window, or show them again the way they were.
---@public
---@param targets GitlabReview.DiffWindow[]
---@return boolean hidden
function M.toggle_hidden(targets)
  state.hidden = not state.hidden
  M.refresh(targets)
  return state.hidden
end

return M
