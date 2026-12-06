local number = false
local relative_number = false
local last_buffer_at_toggle = 0

--- Normal windows only, so popups such as pickers and notifications stay clean.
---@param window integer
---@return boolean
local function is_editor_window(window)
  local buffer = vim.api.nvim_win_get_buf(window)
  return vim.api.nvim_win_get_config(window).relative == '' and vim.bo[buffer].buftype == ''
end

---@param window integer
local function set_window_line_numbers(window)
  vim.wo[window].number = number
  vim.wo[window].relativenumber = number and relative_number
end

--- A hidden buffer brings back its old line number setting when shown again.
--- Buffers opened after the toggle are left alone, so file type settings such as gitcommit still apply.
local function follow_toggle_on_buffer_show()
  vim.api.nvim_create_autocmd('BufWinEnter', {
    group = vim.api.nvim_create_augroup('toggle_line_numbers', { clear = true }),
    callback = function(event)
      local window = vim.api.nvim_get_current_win()
      if event.buf <= last_buffer_at_toggle and is_editor_window(window) then
        set_window_line_numbers(window)
      end
    end,
  })
end

--- Show the line numbers in every open window, in hidden buffers, and in the windows opened later.
local function apply_line_numbers()
  vim.go.number = number
  vim.go.relativenumber = number and relative_number
  last_buffer_at_toggle = math.max(unpack(vim.api.nvim_list_bufs()))
  vim.iter(vim.api.nvim_list_wins()):filter(is_editor_window):each(set_window_line_numbers)
  follow_toggle_on_buffer_show()
end

return {
  'folke/which-key.nvim',
  keys = {
    {
      '<leader>ul',
      function()
        number = not number
        apply_line_numbers()
      end,
      desc = 'Toggle Line Number',
    },
    {
      '<leader>uL',
      function()
        relative_number = not relative_number
        apply_line_numbers()
      end,
      desc = 'Toggle Relative Line Number',
    },
    {
      '<leader>u=',
      function()
        -- Keep manual sizes, such as diffview splits, when other windows open or close
        local is_enabled = not vim.o.equalalways
        vim.o.equalalways = is_enabled
        local text = (is_enabled and 'Enabled' or 'Disabled') .. ' window auto equalize'
        local level = is_enabled and vim.log.levels.INFO or vim.log.levels.WARN
        vim.notify(text, level, { title = 'Options' })
      end,
      desc = 'Toggle Window Auto Equalize',
    },
    {
      '<leader>uw',
      function() vim.opt_local.wrap = not vim.opt_local.wrap:get() end,
      repeatable = true,
      desc = 'Toggle Auto Wrap',
    },
    { '<leader>uW', '<cmd>ToggleAutoSave<cr>', desc = 'Toggle Auto Save' },
    {
      '<leader>uh',
      function()
        local is_enabled = vim.lsp.inlay_hint.is_enabled()
        vim.lsp.inlay_hint.enable(not is_enabled)

        -- Sync mutable reference hints (inverse of inlay hints)
        local ok, mutable_ref_hints = pcall(require, 'util.cpp.mutable_reference_hints')
        if ok then
          mutable_ref_hints.sync_with_inlay_hints()
        end

        local text = (not is_enabled and 'Enabled' or 'Disabled') .. ' inlay hints'
        local level = not is_enabled and vim.log.levels.INFO or vim.log.levels.WARN
        vim.notify(text, level, { title = 'Options' })
      end,
      repeatable = true,
      desc = 'Toggle Inlay Hints',
    },
  },
}
