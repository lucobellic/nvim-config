local anchor = require('gitlab-review.ui.anchor')
local floating = require('gitlab-review.ui.floating')
local hints = require('gitlab-review.ui.hints')
local markdown = require('gitlab-review.ui.markdown')

---@class GitlabReview.Card
---@field window integer Diff window the card sits in
---@field buffer integer Diff buffer the commented line belongs to
---@field line integer Commented line, starting at 1
---@field height integer Rows the threads need, without the border
---@field float integer Floating window that shows the threads

---Tells whether a commented line already shows its threads another way, so it gets no card.
---@alias GitlabReview.CardSkip fun(buffer: integer, line: integer): boolean

---A floating card under every commented line, showing its threads.
---@class GitlabReview.Cards
local M = {}

-- Blank rows under each commented line, where the card sits, so the card covers no code.
local spacer_namespace = vim.api.nvim_create_namespace('gitlab-review-cards')
local text_namespace = vim.api.nvim_create_namespace('gitlab-review-cards-text')

-- Cards stay below other floating windows, such as the reply editor or a diagnostic window.
local zindex = 20

---@type GitlabReview.Card[]
local cards = {}

-- Diff buffers that hold blank rows, so they can be removed later.
---@type table<integer, true>
local spaced = {}

--- Close every card and remove the blank rows from the diff.
---@public
function M.clear()
  vim
    .iter(cards)
    :map(function(card) return card.float end)
    :filter(vim.api.nvim_win_is_valid)
    :each(function(float) vim.api.nvim_win_close(float, true) end)
  vim
    .iter(vim.tbl_keys(spaced))
    :filter(vim.api.nvim_buf_is_valid)
    :each(function(buffer) vim.api.nvim_buf_clear_namespace(buffer, spacer_namespace, 0, -1) end)
  cards = {}
  spaced = {}
end

--- Open a hidden card for the lines. The card covers the whole diff window, gutter included, and
--- `place` puts it over its blank rows.
---@param window integer
---@param lines GitlabReview.MarkdownLine[]
---@return integer float
local function open_float(window, lines)
  local buffer = markdown.create_buffer(text_namespace, lines)
  local float = vim.api.nvim_open_win(buffer, false, {
    relative = 'win',
    win = window,
    row = 0,
    col = 0,
    width = floating.text_width(window),
    height = 1,
    style = 'minimal',
    border = floating.border(),
    focusable = false,
    zindex = zindex,
    hide = true,
  })
  floating.wrap(float)
  markdown.render(buffer, float)
  return float
end

--- Put a card over the blank rows of its line, cut it at the window bottom, or hide it when out of view.
---@param card GitlabReview.Card
local function place(card)
  local spot = anchor.below(card.window, card.buffer, card.line)
  local room = spot and spot.room - floating.border_rows
  if not (spot and room and room >= 1) then
    vim.api.nvim_win_set_config(card.float, { hide = true })
    return
  end

  vim.api.nvim_win_set_config(card.float, {
    relative = 'win',
    win = card.window,
    row = spot.row,
    col = 0,
    height = math.min(card.height, room),
    hide = false,
  })
end

--- Card for the threads on one line of a diff window.
---@param target GitlabReview.DiffWindow
---@param line integer
---@param discussions GitlabReview.Discussion[]
---@return GitlabReview.Card
local function create(target, line, discussions)
  local float = open_float(target.window, markdown.threads(discussions))
  local height = floating.text_height(float)
  anchor.add_spacer(spacer_namespace, target.buffer, line, height + floating.border_rows)
  spaced[target.buffer] = true
  return { window = target.window, buffer = target.buffer, line = line, height = height, float = float }
end

--- Move every card along with its line, after a scroll or a resize.
---@public
function M.reposition()
  vim.iter(cards):filter(function(card) return vim.api.nvim_win_is_valid(card.float) end):each(place)
end

--- Open a card for every commented line of the given diff windows, except the lines `skip` keeps.
---@public
---@param targets GitlabReview.DiffWindow[]
---@param skip GitlabReview.CardSkip
function M.render(targets, skip)
  M.clear()
  for _, target in ipairs(targets) do
    for line, discussions in pairs(hints.by_line(target.buffer)) do
      if not skip(target.buffer, line) then
        table.insert(cards, create(target, line, discussions))
      end
    end
  end
  M.reposition()
end

return M
