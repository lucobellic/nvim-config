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

local M = {}

--- Keep what the plugin shows from one GitLab thread. GitLab adds its own notes, such as
--- "added 2 commits", so a thread made only of those is left out.
---@param raw table
---@return GitlabReview.Discussion?
local function from_raw(raw)
  local notes = vim.iter(raw.notes or {}):filter(function(note) return not note.system end):totable()
  local first = notes[1]
  if not first then
    return nil
  end

  return {
    id = raw.id,
    notes = vim.tbl_map(
      function(note)
        return {
          author = note.author and note.author.name or '?',
          body = (note.body or ''):gsub('\r', ''),
        }
      end,
      notes
    ),
    resolvable = first.resolvable == true,
    resolved = first.resolved == true,
    position = first.type == 'DiffNote' and first.position or nil,
  }
end

--- Turn the GitLab answer into the threads the plugin shows.
---@param raw table[]
---@return GitlabReview.Discussion[]
function M.parse(raw) return vim.iter(raw):map(from_raw):totable() end

--- Where a thread sits, for example `src/main.cpp:42`.
---@param position GitlabReview.Position
---@return string
function M.location(position)
  if position.new_line then
    return ('%s:%d'):format(position.new_path, position.new_line)
  end
  return ('%s:%d (removed line)'):format(position.old_path, position.old_line or 0)
end

return M
