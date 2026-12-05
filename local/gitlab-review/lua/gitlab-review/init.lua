local conversation = require('gitlab-review.ui.conversation')
local display = require('gitlab-review.ui.display')
local highlights = require('gitlab-review.ui.highlights')
local hints = require('gitlab-review.ui.hints')
local jump = require('gitlab-review.diffview.jump')
local notify = require('gitlab-review.notify')
local panel = require('gitlab-review.ui.panel')
local picker = require('gitlab-review.ui.picker')
local reply = require('gitlab-review.reply')
local review = require('gitlab-review.review')
local state = require('gitlab-review.state')
local view = require('gitlab-review.diffview.view')
local viewed = require('gitlab-review.diffview.viewed')

---@class GitlabReview
local M = {}

--- Load the comments of the merge request for the branch checked out in the current diffview.
---@public
function M.load() review.load() end

--- Fetch the threads of the loaded merge request again.
---@public
function M.reload() review.reload() end

--- Open or close the panel listing every thread, including those not tied to a file line.
---@public
function M.toggle_panel()
  local current = state.current
  if not current then
    return notify.warn('Load the comments first')
  end
  panel.toggle(current.merge_request, current.discussions)
end

--- Show the line of the panel thread under the cursor in the diffview.
--- A comment on a removed line opens on the old side, every other one on the new side.
---@public
function M.jump()
  local discussion = panel.is_current() and panel.under_cursor()[1]
  if not (discussion and discussion.position) then
    return notify.warn('No comment on a file line under the cursor')
  end
  jump.to(discussion)
end

--- Write a reply to the thread under the cursor, in the diff or in the panel.
---@public
function M.reply() reply.start() end

--- Open the thread of the cursor line under that line, with the cursor in its reply section.
---@public
function M.focus() reply.focus() end

--- List every thread in a picker. Choosing one shows its line in the diff, or its place in the
--- panel for a thread on the whole merge request.
---@public
function M.pick()
  local current = state.current
  if not current then
    return notify.warn('Load the comments first')
  end
  picker.open(current, function(discussion)
    if discussion.position then
      jump.to(discussion)
    else
      panel.reveal(current.merge_request, current.discussions, discussion)
    end
  end)
end

--- Number of comment threads shown in `buffer`, or nil when the comments are not loaded in it.
---@public
---@param buffer integer
---@return integer?
function M.count(buffer) return hints.count(buffer) end

-- Names shown when the display changes.
---@type table<GitlabReview.DisplayMode, string>
local mode_names = { all = 'all opened', hover = 'on hover' }

--- Switch between every comment opened in the diff and only the one under the cursor.
---@public
function M.cycle_display() notify.info('Comments ' .. mode_names[display.cycle(view.windows())]) end

--- Hide the comment windows in the diff, or show them again. The hints in the gutter stay.
---@public
function M.toggle_hidden()
  local hidden = display.toggle_hidden(view.windows())
  notify.info(hidden and 'Comments hidden' or 'Comments shown')
end

--- Mark the file shown in the diff as viewed, or back as not viewed.
---@public
function M.toggle_viewed() viewed.toggle() end

---@type table<string, fun()>
local subcommands = {
  load = M.load,
  reload = M.reload,
  panel = M.toggle_panel,
  reply = M.reply,
  focus = M.focus,
  pick = M.pick,
  display = M.cycle_display,
  hide = M.toggle_hidden,
  viewed = M.toggle_viewed,
}

--- Whether one of the windows is a normal window. Comment windows resize themselves, so their own
--- changes must not trigger another redraw.
---@param windows integer[]
---@return boolean
local function has_normal_window(windows)
  return vim.iter(windows):any(
    function(window) return vim.api.nvim_win_is_valid(window) and vim.api.nvim_win_get_config(window).relative == '' end
  )
end

--- Windows that scrolled. Neovim names them as the keys of the event, next to an `all` summary
--- that is left out because it is not a number.
---@return integer[]
local function scrolled_windows()
  return vim.iter(vim.tbl_keys(vim.v.event)):map(function(key) return tonumber(key) end):totable()
end

---@param group integer Group cleared on every setup, so the events never run twice
local function create_autocmds(group)
  vim.api.nvim_create_autocmd('ColorScheme', { group = group, callback = highlights.apply })

  -- Draw again when diffview shows another file or another layout, or when its tab comes back.
  vim.api.nvim_create_autocmd('User', {
    group = group,
    pattern = { 'DiffviewDiffBufWinEnter', 'DiffviewViewEnter', 'DiffviewViewPostLayout' },
    callback = review.render,
  })
  -- The new side is often the real file, so the comments must not stay once diffview is gone.
  vim.api.nvim_create_autocmd('User', {
    group = group,
    pattern = { 'DiffviewViewLeave', 'DiffviewViewClosed' },
    callback = review.clear,
  })
  -- On hover, the comment window follows the cursor.
  vim.api.nvim_create_autocmd('CursorMoved', { group = group, callback = display.update })
  -- Opened comments move with their lines when the diff scrolls.
  vim.api.nvim_create_autocmd('WinScrolled', {
    group = group,
    callback = function()
      if has_normal_window(scrolled_windows()) then
        display.reposition()
        conversation.reposition()
      end
    end,
  })
  -- A new window width changes how the comments wrap, so they are built again.
  vim.api.nvim_create_autocmd('WinResized', {
    group = group,
    callback = function()
      if has_normal_window(vim.v.event.windows or {}) then
        review.render()
      end
    end,
  })
end

local function create_command()
  vim.api.nvim_create_user_command('GitlabReview', function(command)
    local action = subcommands[command.args]
    if not action then
      return notify.error('Usage: :GitlabReview load|reload|panel|pick|reply|focus|display|hide|viewed')
    end
    action()
  end, {
    nargs = 1,
    complete = function() return vim.tbl_keys(subcommands) end,
    desc = 'Show and answer GitLab merge request comments in diffview',
  })
end

--- Create the command, the colors and the events that keep the comments in step with diffview.
---@public
function M.setup()
  highlights.apply()
  create_autocmds(vim.api.nvim_create_augroup('gitlab-review', { clear = true }))
  create_command()
end

return M
