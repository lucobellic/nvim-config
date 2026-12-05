local discussions_util = require('gitlab-review.discussions')
local format = require('gitlab-review.format')

local M = {}

local namespace = vim.api.nvim_create_namespace('gitlab-review-panel')

---@type integer?
local buffer = nil

-- Thread shown on each panel line, so a reply finds the one under the cursor.
---@type table<integer, GitlabReview.Discussion>
local line_discussions = {}

---@class GitlabReview.PanelContent
---@field lines string[]
---@field highlights { line: integer, start: integer, finish: integer, group: string }[]
---@field discussions table<integer, GitlabReview.Discussion>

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

--- Add one line made of colored pieces, and remember which thread it belongs to.
---@param content GitlabReview.PanelContent
---@param chunks GitlabReview.Chunks
---@param discussion? GitlabReview.Discussion
local function append(content, chunks, discussion)
  local text = ''
  for _, chunk in ipairs(chunks) do
    table.insert(
      content.highlights,
      { line = #content.lines, start = #text, finish = #text + #chunk[1], group = chunk[2] }
    )
    text = text .. chunk[1]
  end
  table.insert(content.lines, text)
  content.discussions[#content.lines] = discussion
end

---@param content GitlabReview.PanelContent
---@param discussion GitlabReview.Discussion
---@param width integer
local function append_discussion(content, discussion, width)
  if discussion.position then
    append(content, { { discussions_util.location(discussion.position), 'GitlabReviewLocation' } }, discussion)
  end
  for _, chunks in ipairs(format.lines(discussion, width)) do
    append(content, chunks, discussion)
  end
  append(content, {})
end

--- Panel text: general threads first, then the threads on file lines, so none is ever hidden.
---@param merge_request GitlabReview.MergeRequest
---@param discussions GitlabReview.Discussion[]
---@param width integer
---@return GitlabReview.PanelContent
local function build(merge_request, discussions, width)
  local content = { lines = {}, highlights = {}, discussions = {} }
  local general = vim.tbl_filter(function(discussion) return not discussion.position end, discussions)
  local on_files = vim.tbl_filter(function(discussion) return discussion.position ~= nil end, discussions)

  append(content, { { ('!%d %s'):format(merge_request.iid, merge_request.title), 'GitlabReviewTitle' } })
  append(content, {})
  append(content, { { ('General (%d)'):format(#general), 'GitlabReviewTitle' } })
  for _, discussion in ipairs(general) do
    append_discussion(content, discussion, width)
  end
  append(content, { { ('On files (%d)'):format(#on_files), 'GitlabReviewTitle' } })
  for _, discussion in ipairs(on_files) do
    append_discussion(content, discussion, width)
  end
  return content
end

---@return integer
local function ensure_buffer()
  if buffer and vim.api.nvim_buf_is_valid(buffer) then
    return buffer
  end

  buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buffer, 'gitlab-review://comments')
  vim.bo[buffer].filetype = 'gitlab-review'
  vim.bo[buffer].modifiable = false

  local function map(key, action, desc)
    vim.keymap.set('n', key, function() require('gitlab-review')[action]() end, { buffer = buffer, desc = desc })
  end
  map('r', 'reply', 'Reply to the thread under the cursor')
  map('R', 'reload', 'Reload the comments')
  map('q', 'toggle_panel', 'Close the comments panel')
  return buffer
end

--- Whether the cursor is in the panel.
---@return boolean
function M.is_current() return buffer ~= nil and vim.api.nvim_get_current_buf() == buffer end

--- The thread under the cursor in the panel, as a list to match the inline lookup.
---@return GitlabReview.Discussion[]
function M.under_cursor() return { line_discussions[vim.api.nvim_win_get_cursor(0)[1]] } end

--- Show the latest threads, when the panel is open.
---@param merge_request GitlabReview.MergeRequest
---@param discussions GitlabReview.Discussion[]
function M.update(merge_request, discussions)
  local window = find_window()
  if not (window and buffer) then
    return
  end

  local info = vim.fn.getwininfo(window)[1]
  local content = build(merge_request, discussions, info.width - info.textoff)
  vim.bo[buffer].modifiable = true
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, content.lines)
  vim.bo[buffer].modifiable = false

  vim.api.nvim_buf_clear_namespace(buffer, namespace, 0, -1)
  for _, highlight in ipairs(content.highlights) do
    vim.api.nvim_buf_set_extmark(buffer, namespace, highlight.line, highlight.start, {
      end_col = highlight.finish,
      hl_group = highlight.group,
    })
  end
  line_discussions = content.discussions
end

--- Open the panel below the diff, or close it when it is already open.
---@param merge_request GitlabReview.MergeRequest
---@param discussions GitlabReview.Discussion[]
function M.toggle(merge_request, discussions)
  local window = find_window()
  if window then
    return vim.api.nvim_win_close(window, true)
  end

  vim.cmd('botright 15split')
  vim.api.nvim_win_set_buf(0, ensure_buffer())
  vim.wo.number = false
  vim.wo.relativenumber = false
  vim.wo.signcolumn = 'no'
  vim.wo.wrap = false
  vim.wo.winfixheight = true
  M.update(merge_request, discussions)
end

return M
