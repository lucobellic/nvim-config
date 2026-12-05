---@class GitlabReview.DiffWindow
---@field window integer
---@field buffer integer
---@field path string File path from the repository root
---@field side 'old'|'new'

local M = {}

-- diffview-plus shows the old version of a file in window `a` and the new one in window `b`.
local sides = { a = 'old', b = 'new' }

--- The diffview of the current tab, if any.
local function current_view()
  -- Only look once diffview-plus is loaded, so this never loads it.
  local lib = package.loaded['diffview.lib']
  return lib and lib.get_current_view()
end

--- Root folder of the repository shown in the current diffview, or nil outside a diffview.
---@return string?
function M.root()
  local view = current_view()
  return view and view.adapter and view.adapter.ctx.toplevel
end

--- Windows of the current diffview that show a file, with the side of the change they show.
--- The empty side of an added or deleted file is left out.
---@return GitlabReview.DiffWindow[]
function M.windows()
  local view = current_view()
  local layout = view and view.cur_layout
  if not layout then
    return {}
  end

  local result = {}
  for symbol, side in pairs(sides) do
    local window = layout[symbol]
    if window and window:is_file_open() and not window:is_nulled() then
      table.insert(result, { window = window.id, buffer = window.file.bufnr, path = window.file.path, side = side })
    end
  end
  return result
end

return M
