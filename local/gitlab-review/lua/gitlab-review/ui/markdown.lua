---@class GitlabReview.Highlight
---@field start integer First byte to color
---@field finish integer Byte after the last one to color
---@field group string

---@class GitlabReview.MarkdownLine
---@field text string
---@field highlight? GitlabReview.Highlight

---@class GitlabReview.Markdown
local M = {}

-- Comments are shown as Markdown, so Markdown plugins can draw them. Their own file type keeps
-- tools such as Markdown language servers away from them.
M.filetype = 'gitlab-review'
vim.treesitter.language.register('markdown', M.filetype)

-- Replies are indented by two spaces. Four spaces would turn their text into a code block in Markdown.
local reply_indent = '  '

-- Empty lines around the rule, so Markdown does not read the line above it as a heading.
---@type GitlabReview.MarkdownLine[]
local separator = { { text = '' }, { text = '---' }, { text = '' } }

--- Whether the thread is still open, shown after the author of its first note.
---@param discussion GitlabReview.Discussion
---@return string? text
---@return string? group
local function status(discussion)
  if not discussion.resolvable then
    return nil
  end
  if discussion.resolved then
    return ' · resolved', 'GitlabReviewResolved'
  end
  return ' · open', 'GitlabReviewOpen'
end

--- The author of a note in bold. The first note also shows the thread status.
---@param discussion GitlabReview.Discussion
---@param index integer
---@return GitlabReview.MarkdownLine
local function header(discussion, index)
  local author = discussion.notes[index].author
  if index > 1 then
    return { text = ('%s↳ **%s**'):format(reply_indent, author) }
  end

  local text = ('**%s**'):format(author)
  local label, group = status(discussion)
  if not (label and group) then
    return { text = text }
  end
  return { text = text .. label, highlight = { start = #text, finish = #text + #label, group = group } }
end

--- The text of a note as written on GitLab. Empty lines stay empty so Markdown keeps its paragraphs.
---@param body string
---@param indent string
---@return GitlabReview.MarkdownLine[]
local function body_lines(body, indent)
  return vim
    .iter(vim.split(body, '\n'))
    :map(function(line) return { text = line == '' and '' or indent .. line } end)
    :totable()
end

---@param discussion GitlabReview.Discussion
---@param index integer
---@return GitlabReview.MarkdownLine[]
local function note_lines(discussion, index)
  -- An empty line keeps replies apart.
  local lines = index > 2 and { { text = '' } } or {}
  table.insert(lines, header(discussion, index))
  local indent = index == 1 and '' or reply_indent
  return vim.list_extend(lines, body_lines(discussion.notes[index].body, indent))
end

--- Markdown lines that show a thread: each note with its author, replies indented below the first note.
---@public
---@param discussion GitlabReview.Discussion
---@return GitlabReview.MarkdownLine[]
function M.thread(discussion)
  return vim
    .iter(ipairs(discussion.notes))
    :fold({}, function(lines, index) return vim.list_extend(lines, note_lines(discussion, index)) end)
end

--- Lines of several threads that share a code line, separated by a rule.
---@public
---@param discussions GitlabReview.Discussion[]
---@return GitlabReview.MarkdownLine[]
function M.threads(discussions)
  return vim.iter(ipairs(discussions)):fold({}, function(lines, index, discussion)
    if index > 1 then
      vim.list_extend(lines, separator)
    end
    return vim.list_extend(lines, M.thread(discussion))
  end)
end

--- Where a thread sits, for example `src/main.cpp:42`.
---@public
---@param position GitlabReview.Position
---@return string
function M.location(position)
  if position.new_line then
    return ('%s:%d'):format(position.new_path, position.new_line)
  end
  return ('%s:%d (removed line)'):format(position.old_path, position.old_line or 0)
end

--- The thread as one Markdown text, for places that only take text.
---@public
---@param discussion GitlabReview.Discussion
---@return string
function M.text(discussion)
  return vim.iter(M.thread(discussion)):map(function(line) return line.text end):join('\n')
end

--- Make a buffer show Markdown: bold text, links and code come from the Markdown highlights.
---@public
---@param buffer integer
function M.prepare(buffer)
  vim.bo[buffer].filetype = M.filetype
  pcall(vim.treesitter.start, buffer, 'markdown')
end

--- Replace the text of the buffer and color the parts that ask for it.
---@public
---@param buffer integer
---@param namespace integer
---@param lines GitlabReview.MarkdownLine[]
function M.write(buffer, namespace, lines)
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, vim.iter(lines):map(function(line) return line.text end):totable())
  vim.api.nvim_buf_clear_namespace(buffer, namespace, 0, -1)
  for row, line in ipairs(lines) do
    local highlight = line.highlight
    if highlight then
      vim.api.nvim_buf_set_extmark(buffer, namespace, row - 1, highlight.start, {
        end_col = highlight.finish,
        hl_group = highlight.group,
      })
    end
  end
end

--- A Markdown buffer showing `lines`, removed once its window closes.
---@public
---@param namespace integer
---@param lines GitlabReview.MarkdownLine[]
---@return integer
function M.create_buffer(namespace, lines)
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.bo[buffer].bufhidden = 'wipe'
  M.prepare(buffer)
  M.write(buffer, namespace, lines)
  return buffer
end

--- Ask render-markdown to draw new text. It only redraws by itself in the current window.
---@public
---@param buffer integer
---@param window integer
function M.render(buffer, window)
  local render_markdown = package.loaded['render-markdown']
  if render_markdown then
    render_markdown.render({ buf = buffer, win = window })
  end
end

return M
