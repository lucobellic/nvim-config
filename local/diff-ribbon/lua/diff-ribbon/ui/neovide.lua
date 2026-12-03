--- Ribbons of one pair of windows, ready for Neovide.
---@class DiffRibbon.NeovidePair
---@field pair DiffRibbon.Pair
---@field toplines { left: integer, right: integer } First line each window showed when the rows were measured
---@field ribbons DiffRibbon.Ribbon[] Rows of each side counted in its own window
---@field palette DiffRibbon.Palette

local config = require('diff-ribbon.config')

local M = {}

-- Last message sent and the Neovide it went to, so an unchanged view is not sent again.
-- A Neovide that connects again gets a new channel, so it still receives the ribbons.
---@type { channel: integer, message: table[] }?
local last_sent = nil

--- Whether a Neovide is attached right now and can draw the ribbons itself. Neovim keeps
--- `vim.g.neovide` after Neovide detaches from a server, so the attached UIs are checked too.
---@return boolean
function M.available()
  local channel = vim.g.neovide_channel_id
  if not (vim.g.neovide and channel) then
    return false
  end

  return vim.iter(vim.api.nvim_list_uis()):any(function(ui) return ui.chan == channel end)
end

--- Color as one number, the form Neovide expects.
---@param rgb integer[]
---@return integer
local function to_integer(rgb) return rgb[1] * 0x10000 + rgb[2] * 0x100 + rgb[3] end

--- Ribbons that have a color, each carrying it. A kind without a highlight color has no ribbon.
---@param item DiffRibbon.NeovidePair
---@return table[]
local function colored_ribbons(item)
  return vim
    .iter(item.ribbons)
    :filter(
      ---@param ribbon DiffRibbon.Ribbon
      function(ribbon) return item.palette[ribbon.kind] ~= nil end
    )
    :map(
      ---@param ribbon DiffRibbon.Ribbon
      ---@return table
      function(ribbon)
        ---@diagnostic disable-next-line: missing-return-value
        return {
          color = to_integer(item.palette[ribbon.kind]),
          left_top = ribbon.left_top,
          left_bottom = ribbon.left_bottom,
          right_top = ribbon.right_top,
          right_bottom = ribbon.right_bottom,
        }
      end
    )
    :totable()
end

--- Send `message`, unless Neovide already shows it.
---@param message table[]
local function send(message)
  local channel = vim.g.neovide_channel_id
  if last_sent and last_sent.channel == channel and vim.deep_equal(message, last_sent.message) then
    return
  end
  last_sent = { channel = channel, message = message }

  -- Neovide holds the ribbons until the next screen update, so they move together with the text.
  vim.rpcnotify(vim.g.neovide_channel_id, 'neovide.diff_ribbons', message)
end

--- Replace every ribbon Neovide draws with the ones of `items`.
---@param items DiffRibbon.NeovidePair[]
function M.show(items)
  send(vim
    .iter(items)
    :map(
      ---@param item DiffRibbon.NeovidePair
      ---@return table
      function(item)
        ---@diagnostic disable-next-line: missing-return-value
        return {
          left = item.pair.left,
          right = item.pair.right,
          -- Neovide moves the rows by what each window scrolled since, if it scrolls again.
          left_topline = item.toplines.left,
          right_topline = item.toplines.right,
          columns = config.options.width,
          opacity = config.options.opacity,
          -- Neovide stacks the ribbons among floating windows, as the Kitty overlay is.
          zindex = config.options.zindex,
          ribbons = colored_ribbons(item),
        }
      end
    )
    :totable())
end

--- Remove every ribbon Neovide draws.
function M.clear()
  if M.available() then
    send({})
  end
end

return M
