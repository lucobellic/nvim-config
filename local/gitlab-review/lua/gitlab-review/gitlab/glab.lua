---@class GitlabReview.MergeRequest
---@field iid integer Number shown after the `!` in GitLab
---@field title string
---@field web_url string

---@alias GitlabReview.ApiCallback fun(result?: any, error?: string)

---@class GitlabReview.Glab
local M = {}

--- Make a branch name safe to put in a web address, so `feature/x` becomes `feature%2Fx`.
---@param text string
---@return string
local function encode(text)
  return (text:gsub('[^%w%-._~]', function(character) return ('%%%02X'):format(character:byte()) end))
end

--- The JSON answer of a finished `glab` command, or the reason it failed.
---@param result vim.SystemCompleted
---@return any? answer
---@return string? error
local function read_answer(result)
  if result.code ~= 0 then
    return nil, vim.trim(result.stderr ~= '' and result.stderr or result.stdout)
  end

  local ok, decoded = pcall(vim.json.decode, result.stdout, { luanil = { object = true, array = true } })
  if not ok then
    return nil, 'GitLab sent an answer that is not JSON'
  end
  return decoded
end

--- Run `glab api` in the repository and read its JSON answer. `glab` finds the project from the git remote.
---@param root string
---@param arguments string[]
---@param on_done GitlabReview.ApiCallback
local function api(root, arguments, on_done)
  vim.system(
    { 'glab', 'api', unpack(arguments) },
    { cwd = root, text = true },
    vim.schedule_wrap(function(result) on_done(read_answer(result)) end)
  )
end

--- Find the open merge request whose source branch is `branch`.
---@public
---@param root string
---@param branch string
---@param on_done fun(merge_request?: GitlabReview.MergeRequest, error?: string)
function M.find_merge_request(root, branch, on_done)
  local endpoint = 'projects/:id/merge_requests?state=opened&source_branch=' .. encode(branch)
  api(root, { endpoint }, function(merge_requests, error)
    if error then
      return on_done(nil, error)
    end
    if not merge_requests or #merge_requests == 0 then
      return on_done(nil, 'No open merge request for ' .. branch)
    end
    on_done(merge_requests[1])
  end)
end

--- Every thread of the merge request, on all pages.
---@public
---@param root string
---@param iid integer
---@param on_done fun(discussions?: table[], error?: string)
function M.discussions(root, iid, on_done)
  local endpoint = ('projects/:id/merge_requests/%d/discussions?per_page=100'):format(iid)
  api(root, { '--paginate', endpoint }, on_done)
end

--- Add a reply at the end of a thread.
---@public
---@param root string
---@param iid integer
---@param discussion_id string
---@param body string
---@param on_done fun(note?: table, error?: string)
function M.reply(root, iid, discussion_id, body, on_done)
  local endpoint = ('projects/:id/merge_requests/%d/discussions/%s/notes'):format(iid, discussion_id)
  api(root, { '--method', 'POST', endpoint, '--raw-field', 'body=' .. body }, on_done)
end

return M
