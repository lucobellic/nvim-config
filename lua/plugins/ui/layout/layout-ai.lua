local function not_floating(_, win)
  return vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative == ''
end

local function ft_and(ft, fn)
  return function(buf, win) return vim.bo[buf].filetype == ft and fn(buf, win) end
end

return {
  'lucobellic/layout.nvim',
  opts = {
    right = {
      {
        name = 'opencode',
        picker = { icon = '', key = 'o' },
        views = {
          {
            name = 'opencode',
            filter = ft_and('opencode', not_floating),
            open = 'OpenCodeToggle',
          },
        },
      },
      {
        name = 'gemini',
        picker = { icon = '󰊭', key = 'g' },
        views = {
          {
            name = 'gemini',
            filter = ft_and('gemini', not_floating),
            open = 'GeminiToggle',
          },
        },
      },
    },
  },
}
