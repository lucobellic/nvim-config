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
    'MeanderingProgrammer/render-markdown.nvim',
    optional = true,
    -- The comments panel is Markdown with its own file type.
    ft = 'gitlab-review',
    opts = { file_types = { 'gitlab-review' } },
  },
  {
    dir = vim.fn.stdpath('config') .. '/local/gitlab-review',
    name = 'gitlab-review',
    cmd = 'GitlabReview',
    keys = {
      { '<leader>gml', function() require('gitlab-review').load() end, desc = 'Load merge request comments' },
      { '<leader>gmR', function() require('gitlab-review').reload() end, desc = 'Reload merge request comments' },
      { '<leader>gmp', function() require('gitlab-review').toggle_panel() end, desc = 'Toggle merge request comments' },
      { '<leader>sgd', function() require('gitlab-review').pick() end, desc = 'Search merge request comments' },
      { '<leader>gmr', function() require('gitlab-review').reply() end, desc = 'Reply to merge request comment' },
      {
        '<leader>gmc',
        function() require('gitlab-review').cycle_display() end,
        desc = 'Cycle comments all opened or on hover',
      },
      { '<leader>gmh', function() require('gitlab-review').toggle_hidden() end, desc = 'Toggle hide comments' },
    },
    opts = {},
  },
}
