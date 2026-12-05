local markdown = require('gitlab-review.ui.markdown')

---@class GitlabReview.PickerItem: snacks.picker.finder.Item
---@field discussion GitlabReview.Discussion

---@class GitlabReview.PickerStatus
---@field icon string
---@field group string

---A Snacks picker listing every thread, with the full thread as preview.
---@class GitlabReview.Picker
local M = {}

---@type table<'open'|'resolved'|'comment', GitlabReview.PickerStatus>
local statuses = {
  -- nf-md-comment_alert_outline
  open = { icon = '\u{f017e}', group = 'GitlabReviewOpen' },
  -- nf-md-comment_check_outline
  resolved = { icon = '\u{f0180}', group = 'GitlabReviewResolved' },
  -- nf-md-comment_outline, for comments that cannot be resolved
  comment = { icon = '\u{f0182}', group = 'GitlabReviewComment' },
}

-- nf-oct-person
local author_icon = '\u{f415}'
-- nf-md-reply
local reply_icon = '\u{f045a}'
-- nf-oct-git_pull_request, for comments on the whole merge request
local general_icon = '\u{f407}'

-- Columns kept for the author and the reply count, so the file names line up.
local author_width = 22
local replies_width = 4

---@param discussion GitlabReview.Discussion
---@return GitlabReview.PickerStatus
local function status_of(discussion)
  if not discussion.resolvable then
    return statuses.comment
  end
  return discussion.resolved and statuses.resolved or statuses.open
end

--- First line of text of the thread, without bold marks, to tell threads apart at a glance.
---@param discussion GitlabReview.Discussion
---@return string
local function summary(discussion)
  local lines = vim.split(discussion.notes[1].body, '\n')
  local first = vim.iter(lines):find(function(line) return vim.trim(line) ~= '' end) or ''
  return (vim.trim(first):gsub('%*%*', ''))
end

--- The thread as Markdown, with its location on top and the status colored.
---@param discussion GitlabReview.Discussion
---@return snacks.picker.Item.preview
local function preview(discussion)
  local lines = discussion.position
      and { { text = ('`%s`'):format(markdown.location(discussion.position)) }, { text = '' } }
    or {}
  vim.list_extend(lines, markdown.thread(discussion))

  local extmarks = vim
    .iter(ipairs(lines))
    :filter(function(_, line) return line.highlight ~= nil end)
    :map(
      function(row, line)
        return {
          row = row,
          col = line.highlight.start,
          end_col = line.highlight.finish,
          hl_group = line.highlight.group,
        }
      end
    )
    :totable()
  local text = vim.iter(lines):map(function(line) return line.text end):join('\n')
  return { text = text, ft = 'markdown', extmarks = extmarks, loc = false }
end

--- One picker entry. Threads on a file carry its path and line, so Snacks shows its file icon.
---@param root string
---@param discussion GitlabReview.Discussion
---@param index integer
---@return GitlabReview.PickerItem
local function to_item(root, discussion, index)
  local position = discussion.position
  local location = position and markdown.location(position) or 'General'
  local item = {
    idx = index,
    score = 0,
    -- Typing in the picker searches the author, the location and the whole thread.
    text = table.concat({ discussion.notes[1].author, location, markdown.text(discussion) }, ' '),
    discussion = discussion,
    preview = preview(discussion),
  }
  if position then
    item.file = vim.fs.joinpath(root, position.new_line and position.new_path or position.old_path)
    item.pos = { position.new_line or position.old_line or 1, 0 }
  end
  return item
end

--- Status, author, reply count, location, then the first line of the thread.
---@param item GitlabReview.PickerItem
---@param picker snacks.Picker
---@return snacks.picker.Highlight[]
local function format(item, picker)
  local discussion = item.discussion
  local status = status_of(discussion)
  local replies = #discussion.notes - 1
  local align = Snacks.picker.util.align

  ---@type snacks.picker.Highlight[]
  local parts = {
    { status.icon .. ' ', status.group },
    {
      align(author_icon .. ' ' .. discussion.notes[1].author, author_width, { truncate = true }),
      'SnacksPickerGitAuthor',
    },
    { align(replies > 0 and (reply_icon .. ' ' .. replies) or '', replies_width), 'SnacksPickerDimmed' },
    { ' ' },
  }
  if item.file then
    vim.list_extend(parts, Snacks.picker.format.filename(item, picker))
  else
    table.insert(parts, { general_icon .. ' General', 'SnacksPickerDirectory' })
  end
  table.insert(parts, { '  ' .. summary(discussion), 'SnacksPickerComment' })
  return parts
end

--- Open the picker on the threads of the loaded merge request.
---@public
---@param current GitlabReview.State
---@param on_choose fun(discussion: GitlabReview.Discussion) Called with the chosen thread once the picker is closed
function M.open(current, on_choose)
  local items = vim
    .iter(ipairs(current.discussions))
    :map(function(index, discussion) return to_item(current.root, discussion, index) end)
    :totable()

  Snacks.picker.pick({
    source = 'gitlab_review',
    title = ('Comments !%d %s'):format(current.merge_request.iid, current.merge_request.title),
    items = items,
    format = format,
    preview = 'preview',
    confirm = function(picker, item)
      picker:close()
      if item then
        -- The picker gives the focus back to the previous window once closed, so the jump waits for it.
        vim.schedule(function() on_choose(item.discussion) end)
      end
    end,
  })
end

return M
