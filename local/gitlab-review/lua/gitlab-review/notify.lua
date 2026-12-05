---@class GitlabReview.Notify
local M = {}

---@param message string
---@param level integer
local function notify(message, level) vim.notify(message, level, { title = 'GitLab review' }) end

---@public
---@param message string
function M.info(message) notify(message, vim.log.levels.INFO) end

---@public
---@param message string
function M.warn(message) notify(message, vim.log.levels.WARN) end

---@public
---@param message string
function M.error(message) notify(message, vim.log.levels.ERROR) end

return M
