local notify = require('gitlab-review.notify')

---Sends the reply text, then calls `on_result` with whether GitLab accepted it.
---@alias GitlabReview.SendReply fun(body: string, on_result: fun(sent: boolean))

---The editable buffer a reply is written in, shared by the conversation and the reply editor.
---@class GitlabReview.Compose
local M = {}

-- Replies on their way to GitLab, so pressing send twice does not post the same reply twice.
---@type table<integer, true>
local sending = {}

--- A buffer for a reply. `:w` does not save it to disk, it sends it.
---@public
---@return integer
function M.create_buffer()
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buffer, 'gitlab-review://reply/' .. buffer)
  vim.bo[buffer].buftype = 'acwrite'
  vim.bo[buffer].bufhidden = 'wipe'
  return buffer
end

---@param buffer integer
---@return string
local function read_body(buffer) return vim.trim(table.concat(vim.api.nvim_buf_get_lines(buffer, 0, -1, false), '\n')) end

--- Called once GitLab answered. The window stays open when sending failed, so the text is not lost.
---@param buffer integer
---@param sent boolean
---@param close fun()
local function finish(buffer, sent, close)
  sending[buffer] = nil
  if sent then
    return close()
  end
  -- Neovim warns again about the unsent text when the user tries to leave.
  if vim.api.nvim_buf_is_valid(buffer) then
    vim.bo[buffer].modified = true
  end
end

--- Send the text of the buffer, unless it is empty or already on its way, then call `close` once it is sent.
---@public
---@param buffer integer
---@param send_reply GitlabReview.SendReply
---@param close fun()
function M.submit(buffer, send_reply, close)
  if sending[buffer] then
    return notify.warn('The reply is already on its way')
  end
  local body = read_body(buffer)
  if body == '' then
    return notify.warn('The reply is empty')
  end
  sending[buffer] = true
  vim.bo[buffer].modified = false
  send_reply(body, function(sent) finish(buffer, sent, close) end)
end

return M
