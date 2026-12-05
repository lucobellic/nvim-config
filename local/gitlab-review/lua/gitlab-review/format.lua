---A line made of colored pieces, each one a text and its highlight group.
---@alias GitlabReview.Chunks [string, string][]

local M = {}

local border = { '┃ ', 'GitlabReviewBorder' }

--- Split one line of text so it fits in `width` columns. Short lines stay as they are, so code
--- in a comment keeps its indentation.
---@param text string
---@param width integer
---@return string[]
local function wrap(text, width)
  if vim.fn.strdisplaywidth(text) <= width then
    return { text }
  end

  local lines, line = {}, ''
  for word in text:gmatch('%S+') do
    if line ~= '' and vim.fn.strdisplaywidth(line .. ' ' .. word) > width then
      table.insert(lines, line)
      line = word
    else
      line = line == '' and word or line .. ' ' .. word
    end
  end
  table.insert(lines, line)
  return lines
end

--- Header of a note: its author, and for the first note whether the thread is still open.
---@param discussion GitlabReview.Discussion
---@param index integer
---@return GitlabReview.Chunks
local function header(discussion, index)
  local note = discussion.notes[index]
  if index > 1 then
    return { border, { '  ↳ ' .. note.author, 'GitlabReviewAuthor' } }
  end

  local chunks = { border, { note.author, 'GitlabReviewAuthor' } }
  if discussion.resolvable then
    local status = discussion.resolved and { ' · resolved', 'GitlabReviewResolved' }
      or { ' · open', 'GitlabReviewOpen' }
    table.insert(chunks, status)
  end
  return chunks
end

--- Lines that show a thread: each note with its author, replies indented below the first note.
---@param discussion GitlabReview.Discussion
---@param width integer Room available, in columns
---@return GitlabReview.Chunks[]
function M.lines(discussion, width)
  local lines = {}
  for index, note in ipairs(discussion.notes) do
    table.insert(lines, header(discussion, index))

    local indent = index == 1 and '' or '    '
    local room = math.max(width - vim.fn.strdisplaywidth(border[1] .. indent), 20)
    for _, paragraph in ipairs(vim.split(note.body, '\n')) do
      for _, text in ipairs(wrap(paragraph, room)) do
        table.insert(lines, { border, { indent .. text, 'GitlabReviewText' } })
      end
    end
  end
  return lines
end

return M
