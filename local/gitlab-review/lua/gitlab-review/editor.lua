local M = {}

--- Open a small window to write a reply in Markdown. `:w` sends it and `q` cancels.
--- The window stays open when sending fails, so the text is not lost.
---@param title string
---@param on_send fun(body: string, close: fun())
function M.open(title, on_send)
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buffer, 'gitlab-review://reply/' .. buffer)
  vim.bo[buffer].buftype = 'acwrite'
  vim.bo[buffer].bufhidden = 'wipe'
  vim.bo[buffer].filetype = 'markdown'

  local width = math.min(80, vim.o.columns - 4)
  local height = 10
  local window = vim.api.nvim_open_win(buffer, true, {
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

  local function close()
    if vim.api.nvim_win_is_valid(window) then
      vim.api.nvim_win_close(window, true)
    end
  end

  vim.keymap.set('n', 'q', close, { buffer = buffer, desc = 'Cancel the reply' })
  vim.api.nvim_create_autocmd('BufWriteCmd', {
    buffer = buffer,
    callback = function()
      local body = vim.trim(table.concat(vim.api.nvim_buf_get_lines(buffer, 0, -1, false), '\n'))
      if body == '' then
        return vim.notify('The reply is empty', vim.log.levels.WARN, { title = 'GitLab review' })
      end
      vim.bo[buffer].modified = false
      on_send(body, close)
    end,
  })
  vim.cmd.startinsert()
end

return M
