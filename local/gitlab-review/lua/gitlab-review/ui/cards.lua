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
---@field spacer GitlabReview.Spacer Blank rows under the line, present only while the card shows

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

--- Close every card and remove the blank rows from the diff.
---@public
function M.clear()
  vim.iter(cards):each(function(card)
    if vim.api.nvim_win_is_valid(card.float) then
      vim.api.nvim_win_close(card.float, true)
    end
    anchor.release(card.spacer)
  end)
  cards = {}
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

--- Scroll the text of a card to its start, or to its end when only its lower part fits.
---@param card GitlabReview.Card
---@param show_end boolean
local function scroll_text(card, show_end)
  vim.api.nvim_win_call(card.float, function()
    local last = vim.api.nvim_buf_line_count(0)
    vim.api.nvim_win_set_cursor(0, { show_end and last or 1, 0 })
    vim.cmd.normal({ show_end and 'zb' or 'zt', bang = true })
  end)
end

--- Show a card at `row` of its diff window, `height` rows tall, over its blank rows.
---@param card GitlabReview.Card
---@param row integer
---@param height integer
---@param show_end boolean
local function show(card, row, height, show_end)
  anchor.reserve(card.spacer)
  vim.api.nvim_win_set_config(card.float, {
    relative = 'win',
    win = card.window,
    row = row,
    col = 0,
    height = height,
    hide = false,
  })
  scroll_text(card, show_end)
end

--- Hide a card. Its blank rows go too, unless its line sits above the view: removing rows there would
--- make the scroll jump.
---@param card GitlabReview.Card
local function hide(card)
  vim.api.nvim_win_set_config(card.float, { hide = true })
  if not anchor.is_above_view(card.window, card.buffer, card.line) then
    anchor.release(card.spacer)
  end
end

--- Show the end of a card on its blank rows left at the top of the window, after its line scrolled
--- just above the view, so those rows are never an empty gap.
---@param card GitlabReview.Card
---@return boolean shown
local function show_at_top(card)
  local height = anchor.rows_left_at_top(card.window, card.spacer) - floating.border_rows
  if height < 1 then
    return false
  end
  show(card, vim.fn.getwininfo(card.window)[1].winbar, height, true)
  return true
end

--- Put a card over the blank rows of its line, cut it at the window bottom, or hide it when there is no
--- room. Hidden cards give their blank rows back, so no empty gap stays in the diff.
---@param card GitlabReview.Card
local function place(card)
  local spot = anchor.below(card.window, card.buffer, card.line)
  local room = spot and spot.room - floating.border_rows
  if spot and room and room >= 1 then
    return show(card, spot.row, math.min(card.height, room), false)
  end
  if not show_at_top(card) then
    hide(card)
  end
end

--- Card for the threads on one line of a diff window.
---@param target GitlabReview.DiffWindow
---@param line integer
---@param discussions GitlabReview.Discussion[]
---@return GitlabReview.Card
local function create(target, line, discussions)
  local float = open_float(target.window, markdown.threads(discussions))
  local height = floating.text_height(float)
  return {
    window = target.window,
    buffer = target.buffer,
    line = line,
    height = height,
    float = float,
    spacer = anchor.spacer(spacer_namespace, target.buffer, line, height + floating.border_rows),
  }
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
