---Settings shared by the floating windows that show comments.
---@class GitlabReview.Floating
local M = {}

-- Rows taken by the border above and below the text of a floating window.
M.border_rows = 2

-- A very thin diff window still gets comments wide enough to read.
local min_width = 20

--- Border of the floating windows, the one the rest of the config uses when it sets one.
---@public
---@return string|string[]
function M.border() return vim.g.border and vim.g.border.style or 'rounded' end

--- Columns left for the text of a floating window as wide as `window`, once its border takes its room.
---@public
---@param window integer
---@return integer
function M.text_width(window) return math.max(vim.api.nvim_win_get_width(window) - M.border_rows, min_width) end

--- Narrowest text a floating window gets.
---@public
---@param width integer
---@return integer
function M.at_least_min_width(width) return math.max(width, min_width) end

--- Wrap long lines at word boundaries, like comments wrap on GitLab.
---@public
---@param float integer
function M.wrap(float)
  vim.wo[float].wrap = true
  vim.wo[float].linebreak = true
end

--- Rows the whole text of `float` takes once long lines wrap, whatever the window height is now.
---@public
---@param float integer
---@return integer
function M.text_height(float) return vim.api.nvim_win_text_height(float, {}).all end

return M
