local anchor = require('gitlab-review.ui.anchor')
local compose = require('gitlab-review.ui.compose')
local floating = require('gitlab-review.ui.floating')
local markdown = require('gitlab-review.ui.markdown')
local notify = require('gitlab-review.notify')

---@class GitlabReview.ConversationPart
---@field buffer integer
---@field float integer
---@field height integer Rows of text, without the border

---@class GitlabReview.ConversationState
---@field window integer Diff window the conversation sits in
---@field buffer integer Diff buffer
---@field line integer Commented line, starting at 1
---@field spacer GitlabReview.Spacer Blank rows under the line, present only while the conversation shows
---@field thread GitlabReview.ConversationPart Read only thread
---@field reply GitlabReview.ConversationPart Editable reply
---@field on_close fun()

---A thread opened for answering: the thread on top, the reply section stuck right under it.
---Neovim cannot lock part of a buffer, so the two parts are two windows that look like one card.
---@class GitlabReview.Conversation
local M = {}

local spacer_namespace = vim.api.nvim_create_namespace('gitlab-review-conversation')
local text_namespace = vim.api.nvim_create_namespace('gitlab-review-conversation-text')

local reply_height = 5
local max_thread_height = 15
-- Above the cards, so the conversation is never hidden behind one.
local zindex = 30

---@type GitlabReview.ConversationState?
local state = nil

--- Whether a conversation is open on `line` of `buffer`, so no card is drawn there.
---@public
---@param buffer integer
---@param line integer
---@return boolean
function M.covers(buffer, line) return state ~= nil and state.buffer == buffer and state.line == line end

--- Rows the conversation takes in the diff, borders included.
---@param thread_height integer
---@return integer
local function total_rows(thread_height) return thread_height + reply_height + 2 * floating.border_rows end

---@param floats integer[]
local function close_floats(floats)
  vim.iter(floats):filter(vim.api.nvim_win_is_valid):each(function(float) vim.api.nvim_win_close(float, true) end)
end

--- Close the conversation, remove its blank rows and give the focus back to the diff.
---@public
function M.close()
  local current = state
  if not current then
    return
  end
  -- Cleared first, because closing the windows below calls this function again.
  state = nil

  local focused = vim.api.nvim_get_current_win()
  local was_inside = focused == current.thread.float or focused == current.reply.float
  close_floats({ current.thread.float, current.reply.float })
  anchor.release(current.spacer)
  if was_inside and vim.api.nvim_win_is_valid(current.window) then
    vim.cmd.stopinsert()
    vim.api.nvim_set_current_win(current.window)
  end
  current.on_close()
end

--- Close the conversation when its diff window is gone or shows another file.
---@public
---@param targets GitlabReview.DiffWindow[]
function M.close_if_gone(targets)
  local current = state
  if not current then
    return
  end
  local still_shown = vim.iter(targets):any(
    function(target) return target.window == current.window and target.buffer == current.buffer end
  )
  if not still_shown then
    M.close()
  end
end

--- Window settings shared by both parts. They start hidden until `reposition` puts them under the line.
---@param window integer
---@param width integer
---@param height integer
---@param title string
---@param footer? string
---@return vim.api.keyset.win_config
local function float_config(window, width, height, title, footer)
  return {
    relative = 'win',
    win = window,
    row = 0,
    col = 0,
    width = width,
    height = height,
    style = 'minimal',
    border = floating.border(),
    zindex = zindex,
    title = ' ' .. title .. ' ',
    footer = footer and ' ' .. footer .. ' ',
    footer_pos = footer and 'center',
    hide = true,
  }
end

--- The read only thread, as tall as its whole text for now.
---@param window integer
---@param discussion GitlabReview.Discussion
---@param width integer
---@return GitlabReview.ConversationPart
local function open_thread(window, discussion, width)
  local buffer = markdown.create_buffer(text_namespace, markdown.thread(discussion))
  vim.bo[buffer].modifiable = false

  local float = vim.api.nvim_open_win(buffer, false, float_config(window, width, 1, 'GitLab'))
  floating.wrap(float)
  markdown.render(buffer, float)
  return { buffer = buffer, float = float, height = floating.text_height(float) }
end

--- The editable reply.
---@param window integer
---@param width integer
---@return GitlabReview.ConversationPart
local function open_reply(window, width)
  local buffer = compose.create_buffer()
  markdown.prepare(buffer)

  local footer = '<C-s> send · q close'
  local float = vim.api.nvim_open_win(buffer, false, float_config(window, width, reply_height, 'Reply', footer))
  floating.wrap(float)
  return { buffer = buffer, float = float, height = reply_height }
end

--- Show one part at `row` of the diff window, or hide it when `row` is nil.
---@param part GitlabReview.ConversationPart
---@param window integer
---@param row? integer
local function place_part(part, window, row)
  if not vim.api.nvim_win_is_valid(part.float) then
    return
  end
  local config = row and { relative = 'win', win = window, row = row, col = 0, hide = false } or { hide = true }
  vim.api.nvim_win_set_config(part.float, config)
end

--- Put both parts under the line, the reply right under the thread, or hide them when out of view.
---@public
function M.reposition()
  if not state then
    return
  end
  local spot = anchor.below(state.window, state.buffer, state.line)
  if not (spot and spot.room >= total_rows(state.thread.height)) then
    place_part(state.thread, state.window, nil)
    place_part(state.reply, state.window, nil)
    -- A hidden conversation leaves no empty gap in the diff. Rows above the view stay, because
    -- removing them there would make the scroll jump.
    if not anchor.is_above_view(state.window, state.buffer, state.line) then
      anchor.release(state.spacer)
    end
    return
  end
  anchor.reserve(state.spacer)
  place_part(state.thread, state.window, spot.row)
  place_part(state.reply, state.window, spot.row + state.thread.height + floating.border_rows)
end

--- Scroll the diff so the line and the conversation under it fit, when they do not yet.
---@param target GitlabReview.DiffWindow
---@param line integer
---@param rows integer
local function make_room(target, line, rows)
  local spot = anchor.below(target.window, target.buffer, line)
  if spot and spot.room >= rows then
    return
  end
  vim.api.nvim_win_call(target.window, function()
    vim.api.nvim_win_set_cursor(target.window, { line, 0 })
    vim.cmd.normal({ 'zt', bang = true })
  end)
end

--- Shrink the thread part when the window has no room for its whole text.
---@param target GitlabReview.DiffWindow
---@param line integer
---@param thread GitlabReview.ConversationPart
---@return boolean fits False when the window is too small for a conversation
local function fit_thread(target, line, thread)
  local wanted = math.min(thread.height, max_thread_height)
  make_room(target, line, total_rows(wanted))
  local spot = anchor.below(target.window, target.buffer, line)
  local available = spot and spot.room - total_rows(0)
  if not (available and available >= 1) then
    return false
  end
  thread.height = math.min(wanted, available)
  vim.api.nvim_win_set_config(thread.float, { height = thread.height })
  return true
end

---@param float integer
local function focus(float)
  vim.cmd.stopinsert()
  vim.api.nvim_set_current_win(float)
end

--- Keys of both parts: send and close, and move between the thread and the reply.
---@param thread GitlabReview.ConversationPart
---@param reply GitlabReview.ConversationPart
---@param submit fun()
local function set_keymaps(thread, reply, submit)
  ---@param buffer integer
  ---@param modes string|string[]
  ---@param key string
  ---@param action fun()
  ---@param desc string
  local function map(buffer, modes, key, action, desc)
    vim.keymap.set(modes, key, action, { buffer = buffer, desc = desc })
  end
  local function send()
    vim.cmd.stopinsert()
    submit()
  end

  map(reply.buffer, { 'n', 'i' }, '<C-s>', send, 'Send the reply')
  map(reply.buffer, { 'n', 'i' }, '<C-k>', function() focus(thread.float) end, 'Go to the thread')
  map(reply.buffer, 'n', 'q', M.close, 'Close the conversation')
  map(thread.buffer, 'n', '<C-j>', function() focus(reply.float) end, 'Go to the reply')
  map(thread.buffer, 'n', '<CR>', function() focus(reply.float) end, 'Go to the reply')
  map(thread.buffer, 'n', 'q', M.close, 'Close the conversation')
end

--- `:w` sends the reply, and closing either part another way, such as with `:q`, closes both.
---@param thread GitlabReview.ConversationPart
---@param reply GitlabReview.ConversationPart
---@param submit fun()
local function create_autocmds(thread, reply, submit)
  vim.api.nvim_create_autocmd('BufWriteCmd', { buffer = reply.buffer, callback = submit })
  for _, float in ipairs({ thread.float, reply.float }) do
    vim.api.nvim_create_autocmd('WinClosed', {
      pattern = tostring(float),
      once = true,
      callback = function() M.close() end,
    })
  end
end

--- Open the conversation of a thread under its line, and put the cursor in the reply section.
---@public
---@param target GitlabReview.DiffWindow
---@param line integer
---@param discussion GitlabReview.Discussion
---@param send_reply GitlabReview.SendReply
---@param on_close fun() Called once the conversation is closed
function M.open(target, line, discussion, send_reply, on_close)
  M.close()
  local width = floating.text_width(target.window)
  local thread = open_thread(target.window, discussion, width)
  if not fit_thread(target, line, thread) then
    close_floats({ thread.float })
    return notify.warn('The window is too small to answer here')
  end

  local reply = open_reply(target.window, width)
  ---@type GitlabReview.ConversationState
  local opened = {
    window = target.window,
    buffer = target.buffer,
    line = line,
    spacer = anchor.spacer(spacer_namespace, target.buffer, line, total_rows(thread.height)),
    thread = thread,
    reply = reply,
    on_close = on_close,
  }
  state = opened
  -- GitLab may answer after the user closed this conversation or opened another one, which must stay.
  local function close_this()
    if state == opened then
      M.close()
    end
  end
  local function submit() compose.submit(reply.buffer, send_reply, close_this) end

  set_keymaps(thread, reply, submit)
  create_autocmds(thread, reply, submit)
  M.reposition()
  vim.api.nvim_set_current_win(reply.float)
  vim.cmd.startinsert()
end

return M
