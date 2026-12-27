if vim.g.loaded_diffs_collection then
  return
end

local config = require('diffs-collection.config')
local diff_enabled = config.get_diff() ~= false
local review_enabled = config.get_review() ~= false
local conflict_enabled = config.get_conflict() ~= false
vim.g.loaded_diffs_collection = true

local function commands()
  return require('diffs-collection.commands')
end

local function command(name, callback, opts)
  if vim.fn.exists(':' .. name) == 2 then
    vim.notify('[diffs-collection]: Command already exists: ' .. name, vim.log.levels.WARN)
    return
  end
  opts.force = false
  vim.api.nvim_create_user_command(name, callback, opts)
end

local function mapping(name, callback, description)
  vim.keymap.set('n', '<Plug>(diffs-' .. name .. ')', callback, { desc = description })
end

if diff_enabled then
  command('Diff', function(opts)
    commands().diff_command(opts.fargs, opts.smods.vertical)
  end, {
    nargs = '*',
    bar = true,
    complete = function(...)
      return commands().complete_diff_command(...)
    end,
    desc = 'Compare a file with Git or compare two files',
  })
  mapping('diff', function()
    commands().diff(nil, false)
  end, 'Unified diff (horizontal)')
  mapping('diff-vertical', function()
    commands().diff(nil, true)
  end, 'Unified diff (vertical)')
end

if review_enabled then
  command('Review', function(opts)
    commands().review_command(opts.fargs, opts.smods.vertical)
  end, {
    nargs = '*',
    bar = true,
    complete = function(...)
      return commands().complete_review_command(...)
    end,
    desc = 'Review repository changes',
  })
  mapping('review-open-split', function()
    commands().review_split()
  end, 'Open review file in split diff')
  mapping('review-toggle-layout', function()
    commands().review_toggle_layout()
  end, 'Toggle review layout')
  mapping('review-next-file', function()
    for _ = 1, vim.v.count1 do
      commands().review_next_file()
    end
  end, 'Next file in review split')
  mapping('review-prev-file', function()
    for _ = 1, vim.v.count1 do
      commands().review_prev_file()
    end
  end, 'Previous file in review split')
  mapping('review-select-file', function()
    commands().select_review_file()
  end, 'Pick a file in the review split')
end

if diff_enabled or review_enabled then
  local group = vim.api.nvim_create_augroup('diffs_collection_views', { clear = true })
  local watching = {}

  local function watch(buf)
    local source = vim.b[buf].diffs_source
    if watching[buf] or not source or not source.repo_root or source.side == 'left' then
      return
    end

    local dir, heads = unpack(vim.fn.systemlist({
      'git',
      '-C',
      source.repo_root,
      'rev-parse',
      '--path-format=absolute',
      '--git-dir',
      '--git-path',
      'refs/heads',
    }))
    if vim.v.shell_error ~= 0 then
      return
    end

    local pending
    local function refresh()
      pending = nil
      local win = watching[buf] and vim.fn.win_findbuf(buf)[1]
      if not win then
        return
      end

      local src = source.worktree_buf
      if src and vim.api.nvim_buf_is_loaded(src) and not vim.bo[src].modified then
        vim.cmd('checktime ' .. src)
      end
      vim.api.nvim_win_call(win, function()
        local view = vim.fn.winsaveview()
        commands().read_buffer(buf, { quickfix = false })
        vim.fn.winrestview(view)
      end)
    end

    local stop = vim._watch.watchdirs({
      { path = source.repo_root },
      { path = dir, pattern = '**/{HEAD,index,packed-refs}' },
      { path = heads },
    }, {
      debounce = 50,
      exclude_pattern = { '**/.git', '**/.git/{logs,modules,objects,refs,worktrees}' },
    }, function()
      pending = pending or vim.defer_fn(refresh, 50)
    end)

    watching[buf] = true
    vim.api.nvim_create_autocmd('BufUnload', {
      buffer = buf,
      once = true,
      callback = function()
        stop()
        watching[buf] = nil
      end,
    })
  end

  local window_options = {}
  local inherited_options = {}
  vim.api.nvim_create_autocmd('WinNew', {
    group = group,
    callback = function()
      local source = vim.fn.win_getid(vim.fn.winnr('#'))
      local saved = window_options[source]
      if saved then
        inherited_options[vim.api.nvim_get_current_win()] = {
          options = saved,
          buffer = vim.api.nvim_win_get_buf(source),
        }
      end
    end,
  })
  vim.api.nvim_create_autocmd('BufEnter', {
    group = group,
    callback = function(args)
      local win = vim.api.nvim_get_current_win()
      local inherited = inherited_options[win]
      if not inherited or args.buf == inherited.buffer then
        return
      end
      inherited_options[win] = nil
      if vim.api.nvim_buf_get_name(args.buf):match('^diffs://') then
        return
      end
      for name, value in pairs(inherited.options) do
        vim.api.nvim_set_option_value(name, value, { win = win, scope = 'local' })
      end
    end,
  })
  vim.api.nvim_create_autocmd('BufWinEnter', {
    group = group,
    pattern = 'diffs://*',
    callback = function(args)
      if vim._watch and vim._watch.active then
        watch(args.buf)
      end
      if vim.api.nvim_buf_get_name(args.buf):match('^diffs://split:') then
        return
      end
      local win = vim.api.nvim_get_current_win()
      window_options[win] = {
        statuscolumn = vim.wo[win].statuscolumn,
        number = vim.wo[win].number,
        relativenumber = vim.wo[win].relativenumber,
      }
      vim.wo[win][0].statuscolumn = ''
      vim.wo[win][0].number = false
      vim.wo[win][0].relativenumber = false
    end,
  })
  vim.api.nvim_create_autocmd('BufWinLeave', {
    group = group,
    pattern = 'diffs://*',
    callback = function()
      local win = vim.api.nvim_get_current_win()
      local saved = window_options[win]
      if saved then
        window_options[win] = nil
        for name, value in pairs(saved) do
          vim.api.nvim_set_option_value(name, value, { win = win, scope = 'local' })
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd('WinClosed', {
    group = group,
    callback = function(args)
      window_options[tonumber(args.match)] = nil
      inherited_options[tonumber(args.match)] = nil
    end,
  })
  local session_views = {}
  local function discard_placeholder(buf, name)
    if not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_buf_get_name(buf) ~= name then
      return
    end
    local lines = vim.api.nvim_buf_get_lines(buf, 0, 2, false)
    if vim.bo[buf].modified or #lines > 1 or (lines[1] or '') ~= '' then
      return
    end
    local source, err = require('diffs-collection.generated').source(buf)
    if source or err then
      return
    end
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
      if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
        pcall(vim.api.nvim_win_close, win, false)
      end
    end
    if vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_delete(buf, {})
    end
  end

  vim.api.nvim_create_autocmd({ 'BufAdd', 'BufReadCmd' }, {
    group = group,
    pattern = 'diffs://*',
    callback = function(args)
      if vim.g.SessionLoad == 1 then
        session_views[args.buf] = args.match
      end
      if args.event ~= 'BufReadCmd' then
        return
      end
      vim.cmd(
        ('lockmarks lua require("diffs-collection.commands").read_buffer(%d, { quickfix = %s })'):format(
          args.buf,
          tostring(vim.b[args.buf].diffs_source ~= nil)
        )
      )
    end,
  })
  vim.api.nvim_create_autocmd('SessionLoadPost', {
    group = group,
    callback = function()
      if not next(session_views) then
        return
      end
      local views = session_views
      session_views = {}
      vim.schedule(function()
        for buf, name in pairs(views) do
          discard_placeholder(buf, name)
        end
      end)
    end,
  })
  vim.api.nvim_create_autocmd('OptionSet', {
    group = group,
    pattern = 'diffopt',
    callback = function()
      commands().on_diffopt_changed()
    end,
  })
  mapping('diff-open-source', function()
    require('diffs-collection.hunks').open_source(vim.api.nvim_get_current_buf())
  end, 'Open source file from generated diff')
  mapping('refresh', function()
    commands().refresh()
  end, 'Refresh the current diff buffer')
  if diff_enabled then
    vim.api.nvim_create_autocmd('FileType', {
      group = group,
      pattern = 'fugitive',
      callback = function(args)
        require('diffs-collection.fugitive').setup_keymaps(args.buf)
      end,
    })
  end
end

if conflict_enabled then
  require('diffs-conflict').setup()
  for _, kind in ipairs({ 'conflict', 'merge' }) do
    for _, side in ipairs({ 'ours', 'theirs', 'both', 'none' }) do
      mapping(kind .. '-' .. side, function()
        if config.get_conflict() then
          require('diffs-collection.' .. kind)['resolve_' .. side](vim.api.nvim_get_current_buf())
        end
      end, 'Resolve ' .. kind .. ': ' .. side)
    end
    for _, direction in ipairs({ 'next', 'prev' }) do
      mapping(kind .. '-' .. direction, function()
        require('diffs-collection.' .. kind)['goto_' .. direction](vim.api.nvim_get_current_buf())
      end, 'Navigate ' .. kind .. ': ' .. direction)
    end
  end
end
