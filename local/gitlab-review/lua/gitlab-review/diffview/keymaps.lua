local hints = require('gitlab-review.ui.hints')

---Keys added to diff buffers while their comments are shown.
---@class GitlabReview.DiffKeymaps
local M = {}

-- Buffers that got the keys, so they can be removed. The new side is often the real file.
---@type table<integer, true>
local mapped = {}

--- On a commented line, `<CR>` opens its conversation. Elsewhere it keeps its usual meaning.
---@return string keys
local function enter()
  if #hints.at_cursor() == 0 then
    return '<CR>'
  end
  -- Keys typed through this mapping cannot change windows, so the conversation opens right after it.
  -- It goes through the public function, so the key acts exactly like the user command.
  vim.schedule(function() require('gitlab-review').focus() end)
  return ''
end

--- Remove the keys from every buffer that got them.
---@public
function M.detach()
  vim
    .iter(vim.tbl_keys(mapped))
    :filter(vim.api.nvim_buf_is_valid)
    :each(function(buffer) pcall(vim.keymap.del, 'n', '<CR>', { buffer = buffer }) end)
  mapped = {}
end

--- Add the keys to the buffers of the diff windows, and remove them from files no longer shown.
---@public
---@param targets GitlabReview.DiffWindow[]
function M.attach(targets)
  M.detach()
  for _, target in ipairs(targets) do
    vim.keymap.set('n', '<CR>', enter, {
      buffer = target.buffer,
      expr = true,
      desc = 'Answer the merge request comment on this line',
    })
    mapped[target.buffer] = true
  end
end

return M
