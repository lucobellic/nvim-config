local config = require('diff-ribbon.config')
local connector = require('diff-ribbon.ui.connector')
local decorations = require('diff-ribbon.ui.decorations')
local filler = require('diff-ribbon.diff.filler')
local geometry = require('diff-ribbon.ui.geometry')
local hunks = require('diff-ribbon.diff.hunks')
local kitty = require('diff-ribbon.image.kitty')
local neovide = require('diff-ribbon.ui.neovide')
local overlay = require('diff-ribbon.ui.overlay')
local palette = require('diff-ribbon.ui.palette')
local source = require('diff-ribbon.diff.source')

---@class DiffRibbon
local M = {}

-- Image ids spread over 24 bits so several Neovim instances in one terminal do not collide.
-- Each ribbon uses two ids, so the ids of all ribbons follow this one.
local first_image_id = 0x100000 + (vim.fn.getpid() * 7919 + vim.uv.hrtime()) % 0xEFFF00

local state = {
  -- True while the ribbons and gutter colors are on screen.
  active = false,
  -- Turned off by the user for this session, whatever `enabled` says.
  paused = false,
  -- One per pair of neighboring windows, kept between redraws.
  ---@type DiffRibbon.Connector[]
  connectors = {},
  -- Keys remember the last inputs, so unchanged work is skipped.
  ---@type string?
  hunks_key = nil,
  -- Hunks of each pair of neighboring windows, from left to right.
  ---@type DiffRibbon.Hunk[][]
  hunks = {},
  ---@type string?
  decorations_key = nil,
}

-- Groups bursts of events into one redraw.
local timer = assert(vim.uv.new_timer())

--- Connector of the pair at `index`, created on first use with its own two image ids.
---@param index integer
---@return DiffRibbon.Connector
local function connector_at(index)
  if not state.connectors[index] then
    local id = first_image_id + (index - 1) * 2
    state.connectors[index] = connector.new({ id, id + 1 })
  end
  return state.connectors[index]
end

--- Image ids of every connector, for their highlights.
---@return integer[]
local function all_image_ids()
  return vim.iter(state.connectors):fold(
    {},
    ---@param ids integer[]
    ---@param item DiffRibbon.Connector
    ---@return integer[]
    function(ids, item) return vim.list_extend(ids, item.image_ids) end
  )
end

--- Hunks of every pair, computed again only after an edit or a 'diffopt' change. With three
--- windows or more, Neovim merges the changes of all buffers into shared blocks, so each pair
--- depends on every buffer, even one stacked below that gets no ribbon.
---@param view DiffRibbon.View
---@return DiffRibbon.Hunk[][]
local function current_hunks(view)
  local buffers = vim.tbl_map(vim.api.nvim_win_get_buf, view.windows)
  local links = vim.tbl_map(
    function(pair) return { vim.fn.index(view.windows, pair.left) + 1, vim.fn.index(view.windows, pair.right) + 1 } end,
    view.pairs
  )

  local parts = vim.tbl_map(function(buffer) return buffer .. ':' .. vim.b[buffer].changedtick end, buffers)
  local link_parts = vim.tbl_map(function(link) return table.concat(link, '-') end, links)
  local key = table.concat(vim.list_extend(vim.list_extend(parts, link_parts), { vim.o.diffopt }), '|')

  if key ~= state.hunks_key then
    state.hunks = hunks.compute(buffers, links)
    state.hunks_key = key
  end

  return state.hunks
end

--- Color the gutters and underline the gaps, unless nothing changed since last time.
---@param items DiffRibbon.Decoration[]
local function decorate(items)
  -- The hunk key already changes with the buffers and their edits.
  local parts = { state.hunks_key }
  for _, item in ipairs(items) do
    table.insert(parts, table.concat({ item.pair.left, item.pair.right, vim.inspect(item.palette) }, ':'))
  end

  local key = table.concat(parts, '|')
  if key == state.decorations_key then
    return
  end
  state.decorations_key = key

  decorations.show(items)
end

--- Remove the ribbons of connectors from `first` on, all of them by default.
---@param first? integer
local function hide_ribbons(first)
  for index = first or 1, #state.connectors do
    state.connectors[index]:hide()
  end
end

--- Remove the ribbons and gutter colors, but keep the filler lines removed.
local function hide()
  hide_ribbons()
  neovide.clear()
  state.decorations_key = nil
  decorations.clear()
end

--- Tell other plugins the ribbons appear or go away, so they can make room, such as a scrollbar.
---@param pattern 'DiffRibbonEnter'|'DiffRibbonLeave'
local function announce(pattern) vim.api.nvim_exec_autocmds('User', { pattern = pattern, modeline = false }) end

--- Start drawing over the diff view.
local function activate()
  if state.active then
    return
  end
  state.active = true

  announce('DiffRibbonEnter')
end

--- Leave the diff as Neovim draws it without the plugin.
local function deactivate()
  if not state.active then
    return
  end
  state.active = false

  hide()
  filler.restore()
  announce('DiffRibbonLeave')
end

--- Whether the user and the terminal allow ribbons right now.
---@return boolean
local function enabled()
  if state.paused then
    return false
  end

  local value = config.options.enabled
  if type(value) == 'function' then
    value = value()
  end

  -- Ribbons need true colors, and Neovide or a Neovim that can send raw terminal codes.
  return value and vim.o.termguicolors and (neovide.available() or vim.api.nvim_ui_send ~= nil)
end

--- Draw the ribbon of one pair, or remove it when it has no room on screen.
---@param item DiffRibbon.Connector
---@param pair DiffRibbon.Pair
---@param hunk_list DiffRibbon.Hunk[]
---@param colors DiffRibbon.Palette
local function draw_pair(item, pair, hunk_list, colors)
  local left, right = geometry.viewport(pair.left), geometry.viewport(pair.right)
  local placement = geometry.placement(left, right, config.options.width)

  -- Kitty can only address so many rows, so taller overlays are skipped.
  if not placement or placement.height > kitty.max_cells then
    return item:hide()
  end

  item:draw(geometry.ribbons(hunk_list, left, right, placement), placement, colors)
end

--- Draw every ribbon as a Kitty image in a floating window over its pair.
---@param items DiffRibbon.Decoration[]
local function draw_kitty(items)
  -- These read the Normal highlight, so they run in a diff window whatever has focus.
  vim.api.nvim_win_call(items[1].pair.right, function() overlay.set_images(all_image_ids()) end)

  for index, item in ipairs(items) do
    draw_pair(state.connectors[index], item.pair, item.hunks, item.palette)
  end

  -- A layout with fewer windows than before leaves ribbons that no longer have a pair.
  hide_ribbons(#items + 1)
end

--- Let Neovide draw every ribbon whose windows sit side by side.
---@param items DiffRibbon.Decoration[]
local function draw_neovide(items)
  -- A Kitty UI may have shown ribbons before Neovide connected. Their placeholders mean nothing here.
  hide_ribbons()

  neovide.show(vim
    .iter(items)
    :map(
      ---@param item DiffRibbon.Decoration
      ---@return DiffRibbon.NeovidePair?
      function(item)
        local left, right = geometry.viewport(item.pair.left), geometry.viewport(item.pair.right)
        if not geometry.placement(left, right, config.options.width) then
          return nil
        end

        ---@diagnostic disable-next-line: missing-return-value
        return {
          pair = item.pair,
          toplines = { left = left.top_line, right = right.top_line },
          ribbons = geometry.window_ribbons(item.hunks, left, right),
          palette = item.palette,
        }
      end
    )
    :totable())
end

--- Bring the ribbons and gutter colors in line with the current diff view.
local function render()
  local view = enabled() and source.view(config.options.layouts)
  if not view then
    return deactivate()
  end
  activate()
  filler.remove()

  local window_pairs = view.pairs
  local hunk_lists = current_hunks(view)
  local use_neovide = neovide.available()
  local items = {}
  for index, pair in ipairs(window_pairs) do
    -- Each pair needs its connector before the image highlights are set.
    if not use_neovide then
      connector_at(index)
    end
    items[index] = { pair = pair, hunks = hunk_lists[index], palette = palette.resolve(pair) }
  end

  -- This reads the LineNr highlight, so it runs in a diff window whatever has focus.
  vim.api.nvim_win_call(window_pairs[1].right, function() decorate(items) end)

  if use_neovide then
    draw_neovide(items)
  else
    draw_kitty(items)
  end
end

--- Schedule a redraw. Many events arrive together while scrolling, so they share one redraw.
function M.refresh() timer:start(config.options.debounce, 0, vim.schedule_wrap(render)) end

-- Last lines and screen rows seen in each diff window, to notice a fold that opens or closes.
---@type table<integer, string>
local fold_shapes = {}

--- Neovim has no event for folds, so this runs on each redraw of a window. Opening or closing
--- a fold changes the last line in view or the rows the text takes, so the ribbons follow it.
---@param _ 'win'
---@param window integer
---@param buffer integer
---@param top_row integer
---@param bottom_row integer
---@return false
local function watch_folds(_, window, buffer, top_row, bottom_row)
  if not (state.active and vim.wo[window].diff) then
    return false
  end

  local last_row = math.min(bottom_row, vim.api.nvim_buf_line_count(buffer) - 1)
  local rows = vim.api.nvim_win_text_height(window, { start_row = top_row, end_row = last_row }).all
  local shape = table.concat({ top_row, last_row, rows }, ':')
  if fold_shapes[window] ~= shape then
    fold_shapes[window] = shape
    M.refresh()
  end

  -- No marks to draw, so Neovim can skip the line callbacks.
  return false
end

--- Make every connector draw a new image on the next redraw.
local function invalidate_images()
  vim.iter(state.connectors):each(
    ---@param item DiffRibbon.Connector
    function(item) item:invalidate() end
  )
end

--- Use a new cell size after a font change, where the terminal cannot report it.
---@param width number
---@param height number
function M.set_cell_size(width, height)
  config.options.cell_size = { width = width, height = height }
  invalidate_images()
  M.refresh()
end

--- Handle `:DiffRibbonCellSize {width} {height}`, or show the size in use without arguments.
---@param command vim.api.keyset.create_user_command.command_args
local function cell_size_command(command)
  local measured = kitty.cell_size()
  if #command.fargs == 0 then
    local size = measured or config.options.cell_size
    local origin = measured and 'measured by the terminal' or 'set by hand'
    local text = size and ('%dx%d, %s'):format(size.width, size.height, origin) or 'not set'
    return vim.notify('Cell size: ' .. text, vim.log.levels.INFO)
  end

  local width, height = tonumber(command.fargs[1]), tonumber(command.fargs[2])
  if not (width and height and width > 0 and height > 0) then
    return vim.notify('Usage: :DiffRibbonCellSize {width} {height}', vim.log.levels.ERROR)
  end
  M.set_cell_size(width, height)

  -- The size reported by the terminal always wins, so a value set by hand would have no effect.
  if measured then
    vim.notify('The terminal reports its own cell size, so this value is not used', vim.log.levels.WARN)
  end
end

--- Turn the ribbons, gutter colors and filler removal off or back on.
---@return boolean on
function M.toggle()
  state.paused = not state.paused
  M.refresh()
  return not state.paused
end

---@param options? DiffRibbon.Options
function M.setup(options)
  config.setup(options)

  local group = vim.api.nvim_create_augroup('diff-ribbon', { clear = true })

  -- Scrolling and resizing draw right away: these events run just before Neovim draws the screen,
  -- so the text and the ribbon move in the same frame instead of the ribbon lagging behind.
  vim.api.nvim_create_autocmd({ 'WinScrolled', 'WinResized' }, {
    group = group,
    callback = function()
      timer:stop()
      render()
    end,
  })

  -- Other changes to the view or the text can wait for the shared redraw. A UI that connects
  -- to a running Neovim, such as Neovide, gets the ribbons drawn the way it supports.
  vim.api.nvim_create_autocmd({
    'UIEnter',
    'WinEnter',
    'WinClosed',
    'TabEnter',
    'BufWinEnter',
    'DiffUpdated',
    'TextChanged',
    'TextChangedI',
    'VimResized',
  }, { group = group, callback = M.refresh })

  vim.api.nvim_set_decoration_provider(vim.api.nvim_create_namespace('diff-ribbon-folds'), { on_win = watch_folds })

  -- New colors need a new image and new gutter highlights.
  vim.api.nvim_create_autocmd('ColorScheme', {
    group = group,
    callback = function()
      invalidate_images()
      state.decorations_key = nil
      overlay.reset_highlights()
      M.refresh()
    end,
  })

  -- Put 'diffopt' back and clear the images before Neovim quits.
  vim.api.nvim_create_autocmd('VimLeavePre', { group = group, callback = deactivate })

  vim.api.nvim_create_user_command('DiffRibbonCellSize', cell_size_command, {
    nargs = '*',
    desc = 'Set the pixel size of one terminal cell, or show the size in use',
  })
end

return M
