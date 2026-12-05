return {
  {
    'folke/which-key.nvim',
    optional = true,
    opts = {
      spec = {
        { '<leader>gm', group = 'merge request' },
      },
    },
  },
  {
    dir = vim.fn.stdpath('config') .. '/local/gitlab-review',
    name = 'gitlab-review',
    cmd = 'GitlabReview',
    keys = {
      { '<leader>gml', function() require('gitlab-review').load() end, desc = 'Load merge request comments' },
      { '<leader>gmR', function() require('gitlab-review').reload() end, desc = 'Reload merge request comments' },
      { '<leader>gmp', function() require('gitlab-review').toggle_panel() end, desc = 'Toggle merge request comments' },
      { '<leader>gmr', function() require('gitlab-review').reply() end, desc = 'Reply to merge request comment' },
    },
    opts = {},
  },
}
