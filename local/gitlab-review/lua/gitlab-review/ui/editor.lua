local compose = require('gitlab-review.ui.compose')

---A window in the middle of the editor to write a reply, for threads answered from the panel.
---@class GitlabReview.Editor
local M = {}

local height = 10
local max_width = 80

--- A window in the middle of the editor.
---@param buffer integer
---@param title string
---@return integer
local function open_window(buffer, title)
  local width = math.min(max_width, vim.o.columns - 4)
  return vim.api.nvim_open_win(buffer, true, {
    relative = 'editor',
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    border = 'rounded',
    title = ' ' .. title .. ' ',
    footer = ' :w send · q cancel ',
    footer_pos = 'center',
  })
end

--- Open a small window to write a reply in Markdown. `:w` sends it and `q` cancels.
---@public
---@param title string
---@param send_reply GitlabReview.SendReply
function M.open(title, send_reply)
  local buffer = compose.create_buffer()
  vim.bo[buffer].filetype = 'markdown'
  local window = open_window(buffer, title)

  local function close()
    if vim.api.nvim_win_is_valid(window) then
      vim.api.nvim_win_close(window, true)
    end
  end

  vim.keymap.set('n', 'q', close, { buffer = buffer, desc = 'Cancel the reply' })
  vim.api.nvim_create_autocmd('BufWriteCmd', {
    buffer = buffer,
    callback = function() compose.submit(buffer, send_reply, close) end,
  })
  vim.cmd.startinsert()
end

return M
