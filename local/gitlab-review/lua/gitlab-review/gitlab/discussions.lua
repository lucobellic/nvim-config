---@class GitlabReview.Note
---@field author string
---@field body string

---@class GitlabReview.Position
---@field old_path string
---@field new_path string
---@field old_line? integer Set for removed and unchanged lines
---@field new_line? integer Set for added and unchanged lines

---@class GitlabReview.Discussion
---@field id string
---@field notes GitlabReview.Note[] First note, then the replies
---@field resolvable boolean
---@field resolved boolean
---@field position? GitlabReview.Position Set when the thread sits on a line of a file

---@class GitlabReview.Discussions
local M = {}

--- GitLab adds its own notes to threads, such as "added 2 commits".
---@param note table
---@return boolean
local function written_by_someone(note) return not note.system end

---@param note table
---@return GitlabReview.Note
local function to_note(note)
  return {
    author = note.author and note.author.name or '?',
    body = (note.body or ''):gsub('\r', ''),
  }
end

--- Keep what the plugin shows from one GitLab thread. A thread made only of GitLab notes is left out.
---@param raw table
---@return GitlabReview.Discussion?
local function from_raw(raw)
  local notes = vim.iter(raw.notes or {}):filter(written_by_someone):totable()
  local first = notes[1]
  if not first then
    return nil
  end

  return {
    id = raw.id,
    notes = vim.iter(notes):map(to_note):totable(),
    resolvable = first.resolvable == true,
    resolved = first.resolved == true,
    position = first.type == 'DiffNote' and first.position or nil,
  }
end

--- Turn the GitLab answer into the threads the plugin shows.
---@public
---@param raw table[]
---@return GitlabReview.Discussion[]
function M.parse(raw) return vim.iter(raw):map(from_raw):totable() end

return M
