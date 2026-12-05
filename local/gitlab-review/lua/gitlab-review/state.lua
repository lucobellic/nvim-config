---@class GitlabReview.State
---@field root string Repository the comments belong to
---@field merge_request GitlabReview.MergeRequest
---@field discussions GitlabReview.Discussion[]

---@class GitlabReview.Store
---@field current? GitlabReview.State The loaded merge request, nil until the comments load
local M = {}

return M
