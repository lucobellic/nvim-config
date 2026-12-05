return {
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
    -- Comments are read inside diffview, so their keys live with the diffview keys.
    keys = {
      { '<leader>gdl', function() require('gitlab-review').load() end, desc = 'Review load comments' },
      { '<leader>gdR', function() require('gitlab-review').reload() end, desc = 'Review reload comments' },
      { '<leader>gdp', function() require('gitlab-review').toggle_panel() end, desc = 'Review toggle comments panel' },
      { '<leader>gds', function() require('gitlab-review').pick() end, desc = 'Review search comments' },
      { '<leader>sgd', function() require('gitlab-review').pick() end, desc = 'Search merge request comments' },
      { '<leader>gdr', function() require('gitlab-review').reply() end, desc = 'Review reply to comment' },
      {
        '<leader>gdC',
        function() require('gitlab-review').cycle_display() end,
        desc = 'Review cycle comments all opened or on hover',
      },
      { '<leader>gdH', function() require('gitlab-review').toggle_hidden() end, desc = 'Review toggle hide comments' },
      { '<leader>gdv', function() require('gitlab-review').toggle_viewed() end, desc = 'Review toggle file viewed' },
    },
    opts = {},
  },
}
