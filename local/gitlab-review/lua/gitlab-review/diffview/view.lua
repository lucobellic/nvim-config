---@alias GitlabReview.Side 'old'|'new'

---@class GitlabReview.DiffWindow
---@field window integer
---@field buffer integer
---@field path string File path from the repository root
---@field side GitlabReview.Side

---@class GitlabReview.DiffviewView
local M = {}

-- diffview-plus shows the old version of a file in window `a` and the new one in window `b`.
---@type table<string, GitlabReview.Side>
local sides = { a = 'old', b = 'new' }

--- The diffview of the current tab, if any.
---@return table?
local function current_view()
  -- Only look once diffview-plus is loaded, so this never loads it.
  local lib = package.loaded['diffview.lib']
  return lib and lib.get_current_view()
end

--- Root folder of the repository shown in the current diffview, or nil outside a diffview.
---@public
---@return string?
function M.root()
  local view = current_view()
  return view and view.adapter and view.adapter.ctx.toplevel
end

--- Path of the file shown in the current diffview, from the repository root, or nil outside a diffview.
---@public
---@return string?
function M.current_path()
  local view = current_view()
  return view and view.cur_entry and view.cur_entry.path
end

---@param view table
---@param path string
---@return boolean
local function has_file(view, path)
  return vim.iter(view.files:iter()):any(function(_, file) return file.path == path end)
end

--- Ask the current diffview to show the file at `path`. Diffview opens it in the background.
--- Returns false when the file is not part of the diffview, or the view cannot pick files by path.
---@public
---@param path string
---@return boolean
function M.show_file(path)
  local view = current_view()
  if not (view and view.set_file_by_path and view.files and has_file(view, path)) then
    return false
  end
  view:set_file_by_path(path, false, true)
  return true
end

--- A diffview window as the plugin sees it, or nil when it shows no file.
---@param window table? Diffview window of the layout
---@param side GitlabReview.Side
---@return GitlabReview.DiffWindow?
local function to_diff_window(window, side)
  if not (window and window:is_file_open() and not window:is_nulled()) then
    return nil
  end
  return { window = window.id, buffer = window.file.bufnr, path = window.file.path, side = side }
end

--- Windows of the current diffview that show a file, with the side of the change they show.
--- The empty side of an added or deleted file is left out.
---@public
---@return GitlabReview.DiffWindow[]
function M.windows()
  local view = current_view()
  local layout = view and view.cur_layout
  if not layout then
    return {}
  end
  return vim.iter(sides):map(function(symbol, side) return to_diff_window(layout[symbol], side) end):totable()
end

return M
