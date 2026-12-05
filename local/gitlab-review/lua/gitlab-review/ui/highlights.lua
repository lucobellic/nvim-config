---@class GitlabReview.Highlights
local M = {}

-- Colors of the thread status, linked to the diagnostic colors so they follow the color scheme.
---@type table<string, string>
local links = {
  GitlabReviewOpen = 'DiagnosticWarn',
  GitlabReviewResolved = 'DiagnosticOk',
  -- Comments that cannot be resolved, such as general remarks.
  GitlabReviewComment = 'DiagnosticInfo',
}

--- Define the highlight groups, unless the color scheme already sets them.
---@public
function M.apply()
  vim.iter(links):each(function(group, link) vim.api.nvim_set_hl(0, group, { link = link, default = true }) end)
end

return M
