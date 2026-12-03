---Tell Kitty on which sides Neovim has no more window, so ctrl+hjkl can continue into the next Kitty window.
---This only writes escape codes to the terminal, so it also works inside containers and over SSH.
---@class KittyNavigation
local M = {}

-- Kitty reads this window variable in its `map --when-focus-on var:NVIM_EDGES=h` rules
local variable = 'NVIM_EDGES'

---@type string[]
local keys = { 'h', 'j', 'k', 'l' }

-- Last value sent, to avoid writing to the terminal on every event
---@type string|nil
local sent_value

---@param value string|nil nil removes the variable from the Kitty window
local function send(value)
  local payload = value and ('=' .. vim.base64.encode(value)) or ''
  vim.api.nvim_ui_send(('\27]1337;SetUserVar=%s%s\7'):format(variable, payload))
  sent_value = value
end

---@param key string
---@return boolean
local function is_edge(key) return vim.fn.winnr(key) == vim.fn.winnr() end

-- The program running in a terminal keeps the key, unless Neovim already takes it to change window
---@param key string
---@return boolean
local function is_mapped_in_terminal(key)
  return not vim.tbl_isempty(vim.fn.maparg(('<C-%s>'):format(key), 't', false, true))
end

-- Floating windows and modes other than normal or terminal keep every key in Neovim
---@return string
local function edges()
  local mode = vim.api.nvim_get_mode().mode
  if vim.api.nvim_win_get_config(0).relative ~= '' then
    return ''
  end
  -- `nt` is normal mode in a terminal buffer
  if mode == 'n' or mode == 'nt' then
    return table.concat(vim.tbl_filter(is_edge, keys))
  end
  if mode == 't' then
    return table.concat(vim.tbl_filter(function(key) return is_edge(key) and is_mapped_in_terminal(key) end, keys))
  end
  return ''
end

local function update()
  local value = edges()
  if value ~= sent_value then
    send(value)
  end
end

-- A new or resumed screen does not know the variable yet
local function resend()
  sent_value = nil
  update()
end

---@public
function M.setup()
  local group = vim.api.nvim_create_augroup('KittyNavigation', { clear = true })
  vim.api.nvim_create_autocmd({ 'ModeChanged', 'WinEnter', 'BufEnter', 'TabEnter', 'WinResized', 'WinClosed' }, {
    group = group,
    desc = 'Tell Kitty where Neovim has no more window',
    callback = function() vim.schedule(update) end,
  })
  vim.api.nvim_create_autocmd({ 'UIEnter', 'VimResume', 'FocusGained' }, {
    group = group,
    desc = 'Send the Neovim edges to a new or resumed Kitty window',
    callback = function() vim.schedule(resend) end,
  })
  vim.api.nvim_create_autocmd({ 'VimSuspend', 'VimLeavePre' }, {
    group = group,
    desc = 'Give ctrl+hjkl back to the shell',
    callback = function() send(nil) end,
  })
  update()
end

return M
