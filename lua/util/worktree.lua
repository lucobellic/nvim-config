---@class Util.Worktree
local M = {}

---@class Util.Worktree.Item: snacks.picker.Item
---@field path string
---@field branch string
---@field last_used? integer
---@field git_order? integer

---Parse one block of `git worktree list --porcelain`
---@param block string
---@return Util.Worktree.Item?
local function parse_worktree(block)
  local path = block:match('^worktree ([^\n]+)')
  -- Bare repositories have no files to edit.
  if not path or block:find('\nbare') then
    return nil
  end
  local branch = block:match('\nbranch refs/heads/([^\n]+)') or 'detached'
  return { text = branch .. ' ' .. path, path = path, branch = branch }
end

---List the worktrees of the repository in the current directory
---@return Util.Worktree.Item[]
local function list_worktrees()
  local result = vim.system({ 'git', 'worktree', 'list', '--porcelain' }, { text = true }):wait()
  if result.code ~= 0 then
    return {}
  end
  return vim.iter(vim.split(result.stdout or '', '\n\n', { trimempty = true })):map(parse_worktree):totable()
end

---Get when the session of a worktree was last saved, or 0 when it has none
---@param item Util.Worktree.Item
---@return integer
local function last_used(item)
  local stat = vim.uv.fs_stat(require('util.persistence').get_directory_session(item.path))
  return stat and stat.mtime.sec or 0
end

---Put the most recently used worktrees first
---@param worktrees Util.Worktree.Item[]
---@return Util.Worktree.Item[]
local function sort_by_recency(worktrees)
  vim.iter(ipairs(worktrees)):each(function(index, item)
    item.last_used = last_used(item)
    item.git_order = index
  end)
  -- Worktrees used at the same time, or never, keep git's order.
  table.sort(worktrees, function(a, b)
    if a.last_used ~= b.last_used then
      return a.last_used > b.last_used
    end
    return a.git_order < b.git_order
  end)
  return worktrees
end

---@param item Util.Worktree.Item
---@return snacks.picker.Highlight[]
local function format_worktree(item)
  return {
    { item.branch, 'SnacksPickerGitBranch' },
    { ' ' },
    { vim.fn.fnamemodify(item.path, ':~'), 'SnacksPickerDir' },
  }
end

---@param picker snacks.Picker
---@param item Util.Worktree.Item?
local function open_worktree(picker, item)
  picker:close()
  if item then
    vim.schedule(function() require('util.persistence').open_directory(item.path) end)
  end
end

---Use Snacks picker to switch to the session of a git worktree
---@public
---@return nil
function M.select_worktree()
  local worktrees = sort_by_recency(list_worktrees())
  if #worktrees == 0 then
    vim.notify('No git worktrees found', vim.log.levels.WARN, { title = 'Worktree' })
    return
  end

  Snacks.picker.pick({
    title = 'Find Worktree',
    layout = { preset = 'telescope_no_preview' },
    items = worktrees,
    -- Equal matches keep the recent first order instead of the shortest text first.
    sort = { fields = { 'score:desc', 'idx' } },
    format = format_worktree,
    confirm = open_worktree,
  })
end

return M
