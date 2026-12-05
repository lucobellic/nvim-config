local markdown = require('gitlab-review.ui.markdown')

---@class GitlabReview.PanelContent
---@field lines GitlabReview.MarkdownLine[]
---@field discussions table<integer, GitlabReview.Discussion> Thread shown on each line

---@class GitlabReview.Panel
local M = {}

local namespace = vim.api.nvim_create_namespace('gitlab-review-panel')

---@type integer?
local buffer = nil

-- Thread shown on each panel line, so a reply finds the one under the cursor.
---@type table<integer, GitlabReview.Discussion>
local line_discussions = {}

--- The panel window in the current tab, if it is open.
---@return integer?
local function find_window()
  if not (buffer and vim.api.nvim_buf_is_valid(buffer)) then
    return nil
  end
  return vim
    .iter(vim.api.nvim_tabpage_list_wins(0))
    :find(function(window) return vim.api.nvim_win_get_buf(window) == buffer end)
end

--- Lines without color.
---@param ... string
---@return GitlabReview.MarkdownLine[]
local function plain(...)
  return vim.iter({ ... }):map(function(text) return { text = text } end):totable()
end

--- Add lines and remember which thread they belong to.
---@param content GitlabReview.PanelContent
---@param lines GitlabReview.MarkdownLine[]
---@param discussion? GitlabReview.Discussion
local function append(content, lines, discussion)
  for _, line in ipairs(lines) do
    table.insert(content.lines, line)
    content.discussions[#content.lines] = discussion
  end
end

---@param content GitlabReview.PanelContent
---@param discussion GitlabReview.Discussion
local function append_discussion(content, discussion)
  if discussion.position then
    append(content, plain(('`%s`'):format(markdown.location(discussion.position))), discussion)
  end
  append(content, markdown.thread(discussion), discussion)
  append(content, plain(''))
end

--- Add the threads of one section, with a rule between two threads to tell them apart.
---@param content GitlabReview.PanelContent
---@param title string
---@param discussions GitlabReview.Discussion[]
local function append_section(content, title, discussions)
  append(content, plain(('## %s (%d)'):format(title, #discussions), ''))
  for index, discussion in ipairs(discussions) do
    if index > 1 then
      append(content, plain('---', ''))
    end
    append_discussion(content, discussion)
  end
end

--- Panel text: general threads first, then the threads on file lines, so none is ever hidden.
---@param merge_request GitlabReview.MergeRequest
---@param discussions GitlabReview.Discussion[]
---@return GitlabReview.PanelContent
local function build(merge_request, discussions)
  local content = { lines = {}, discussions = {} }
  local general = vim.iter(discussions):filter(function(discussion) return not discussion.position end):totable()
  local on_files = vim.iter(discussions):filter(function(discussion) return discussion.position ~= nil end):totable()

  append(content, plain(('# !%d %s'):format(merge_request.iid, merge_request.title), ''))
  append_section(content, 'General', general)
  append_section(content, 'On files', on_files)
  return content
end

--- Panel keys call the public functions, so they act exactly like the user commands.
---@param panel_buffer integer
local function set_keymaps(panel_buffer)
  ---@param key string
  ---@param action string Name of a function of the `gitlab-review` module
  ---@param desc string
  local function map(key, action, desc)
    vim.keymap.set('n', key, function() require('gitlab-review')[action]() end, { buffer = panel_buffer, desc = desc })
  end
  map('<CR>', 'jump', 'Show the line of the thread under the cursor in the diff')
  map('r', 'reply', 'Reply to the thread under the cursor')
  map('R', 'reload', 'Reload the comments')
  map('q', 'toggle_panel', 'Close the comments panel')
end

---@return integer
local function ensure_buffer()
  if buffer and vim.api.nvim_buf_is_valid(buffer) then
    return buffer
  end

  buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buffer, 'gitlab-review://comments')
  vim.bo[buffer].modifiable = false
  markdown.prepare(buffer)
  set_keymaps(buffer)
  return buffer
end

--- Whether the cursor is in the panel.
---@public
---@return boolean
function M.is_current() return buffer ~= nil and vim.api.nvim_get_current_buf() == buffer end

--- The thread under the cursor in the panel, as a list to match the diff lookup.
---@public
---@return GitlabReview.Discussion[]
function M.under_cursor() return { line_discussions[vim.api.nvim_win_get_cursor(0)[1]] } end

--- Show the latest threads, when the panel is open.
---@public
---@param merge_request GitlabReview.MergeRequest
---@param discussions GitlabReview.Discussion[]
function M.update(merge_request, discussions)
  local window = find_window()
  if not (window and buffer) then
    return
  end

  local content = build(merge_request, discussions)
  vim.bo[buffer].modifiable = true
  markdown.write(buffer, namespace, content.lines)
  vim.bo[buffer].modifiable = false
  line_discussions = content.discussions
  markdown.render(buffer, window)
end

---@param window integer
local function set_window_options(window)
  vim.wo[window].number = false
  vim.wo[window].relativenumber = false
  vim.wo[window].signcolumn = 'no'
  -- Comments keep their own line breaks, so long lines wrap at word boundaries instead.
  vim.wo[window].wrap = true
  vim.wo[window].linebreak = true
  vim.wo[window].breakindent = true
  vim.wo[window].winfixheight = true
end

--- Open the panel below the diff, or close it when it is already open.
---@public
---@param merge_request GitlabReview.MergeRequest
---@param discussions GitlabReview.Discussion[]
function M.toggle(merge_request, discussions)
  local window = find_window()
  if window then
    return vim.api.nvim_win_close(window, true)
  end

  vim.cmd.split({ range = { 15 }, mods = { split = 'botright' } })
  window = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(window, ensure_buffer())
  set_window_options(window)
  M.update(merge_request, discussions)
end

--- Open the panel when it is closed, then put the cursor on the first line of `discussion`.
---@public
---@param merge_request GitlabReview.MergeRequest
---@param discussions GitlabReview.Discussion[]
---@param discussion GitlabReview.Discussion
function M.reveal(merge_request, discussions, discussion)
  local window = find_window()
  if window then
    vim.api.nvim_set_current_win(window)
  else
    M.toggle(merge_request, discussions)
  end

  local line = vim
    .iter(pairs(line_discussions))
    :filter(function(_, shown) return shown.id == discussion.id end)
    :fold(nil, function(first, row) return first and math.min(first, row) or row end)
  if line then
    vim.api.nvim_win_set_cursor(0, { line, 0 })
    vim.cmd.normal({ 'zt', bang = true })
  end
end

return M
