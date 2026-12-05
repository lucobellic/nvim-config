local conversation = require('gitlab-review.ui.conversation')
local display = require('gitlab-review.ui.display')
local editor = require('gitlab-review.ui.editor')
local glab = require('gitlab-review.gitlab.glab')
local hints = require('gitlab-review.ui.hints')
local notify = require('gitlab-review.notify')
local panel = require('gitlab-review.ui.panel')
local review = require('gitlab-review.review')
local state = require('gitlab-review.state')
local view = require('gitlab-review.diffview.view')

---Answers threads, from the diff in a conversation or from the panel in the reply editor.
---@class GitlabReview.Reply
local M = {}

--- The first line of the thread, so the user can tell threads apart in the list.
---@param discussion GitlabReview.Discussion
---@return string
local function describe(discussion)
  local first = discussion.notes[1]
  return first.author .. ': ' .. vim.split(first.body, '\n')[1]
end

--- Use the only thread under the cursor, or let the user pick one when several share the line.
---@param candidates GitlabReview.Discussion[]
---@param on_pick fun(discussion?: GitlabReview.Discussion)
local function pick(candidates, on_pick)
  if #candidates <= 1 then
    return on_pick(candidates[1])
  end
  vim.ui.select(candidates, { prompt = 'Reply to', format_item = describe }, on_pick)
end

--- Sends a reply to `discussion`, then loads the threads again so the reply shows.
---@param current GitlabReview.State
---@param discussion GitlabReview.Discussion
---@return GitlabReview.SendReply
local function sender(current, discussion)
  return function(body, on_result)
    glab.reply(current.root, current.merge_request.iid, discussion.id, body, function(_, error)
      if error then
        notify.error('Could not send the reply: ' .. error)
        return on_result(false)
      end
      on_result(true)
      review.reload()
    end)
  end
end

--- Open the conversation of a thread in the diff window, then let the opened comments make room.
---@param current GitlabReview.State
---@param target GitlabReview.DiffWindow
---@param line integer
---@param discussion GitlabReview.Discussion
local function converse(current, target, line, discussion)
  local function refresh() display.refresh(view.windows()) end
  conversation.open(target, line, discussion, sender(current, discussion), refresh)
  refresh()
  -- Removing the card of the line can move the rows the conversation sits on.
  conversation.reposition()
end

--- The diff window the cursor is in, if any.
---@return GitlabReview.DiffWindow?
local function current_target()
  local window = vim.api.nvim_get_current_win()
  return vim.iter(view.windows()):find(function(candidate) return candidate.window == window end)
end

--- Open the thread of the cursor line under that line, with the cursor in its reply section.
---@public
function M.focus()
  local current = state.current
  if not current then
    return notify.warn('Load the comments first')
  end
  local target = current_target()
  if not target then
    return notify.warn('Move to a diff window first')
  end

  local line = vim.api.nvim_win_get_cursor(target.window)[1]
  pick(hints.at_cursor(), function(discussion)
    if not discussion then
      return notify.warn('No comment under the cursor')
    end
    converse(current, target, line, discussion)
  end)
end

--- Write a reply to the thread under the cursor, in the diff or in the panel.
---@public
function M.start()
  local current = state.current
  if not current then
    return notify.warn('Load the comments first')
  end

  local candidates = panel.is_current() and panel.under_cursor() or hints.at_cursor()
  pick(candidates, function(discussion)
    if not discussion then
      return notify.warn('No comment under the cursor')
    end
    editor.open('Reply to ' .. discussion.notes[1].author, sender(current, discussion))
  end)
end

return M
