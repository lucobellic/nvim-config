local notify = require('gitlab-review.notify')
local view = require('gitlab-review.diffview.view')

---Marks files as viewed with the reviewed marks of diffview-plus, so its file panel shows which
---files are done and can hide them.
---@class GitlabReview.Viewed
local M = {}

--- Mark the file shown in the current diffview as viewed, or back as not viewed.
---@public
function M.toggle()
  local path = view.current_path()
  if not path then
    return notify.warn('Open a file in a diffview first')
  end

  local selections = require('diffview.api').selections
  local viewed = not selections.is_selected(path)
  if viewed then
    selections.select({ path })
  else
    selections.deselect({ path })
  end
  notify.info((viewed and 'Viewed ' or 'Not viewed ') .. path)
end

return M
