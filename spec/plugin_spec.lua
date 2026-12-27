require('spec.helpers')

local function child(lines)
  local script = vim.fn.tempname() .. '.lua'
  vim.fn.writefile(lines, script)
  local result = vim.fn.system({
    vim.v.progpath,
    '--headless',
    '-u',
    'spec/minimal_init.lua',
    '-l',
    script,
  })
  local status = vim.v.shell_error
  vim.fn.delete(script)
  assert.are.equal(0, status, result)
end

describe('collection commands', function()
  it('dispatches file and repository comparisons through separate Ex commands', function()
    child({
      'vim.g.diffs_diff = {}',
      'vim.g.diffs_review = {}',
      "vim.cmd('runtime plugin/diffs-collection.lua')",
      "local commands = require('diffs-collection.commands')",
      'local object, base',
      'commands.diff = function(args) object = args[1] end',
      'commands.review = function(spec) base = spec.base end',
      "vim.cmd('Diff review')",
      "assert(object == 'review' and base == nil)",
      "vim.cmd('Review HEAD')",
      "assert(base == 'HEAD')",
    })
  end)

  it('compares escaped file paths through Ex and reloads changed content', function()
    child({
      'vim.g.diffs_diff = {}',
      "vim.cmd('runtime plugin/diffs-collection.lua')",
      'local dir = vim.fn.tempname()',
      "vim.fn.mkdir(dir, 'p')",
      "local left = dir .. '/old file.lua'",
      "local right = dir .. '/new file.lua'",
      "vim.fn.writefile({ 'local value = 1' }, left)",
      "vim.fn.writefile({ 'local value = 2' }, right)",
      "vim.cmd('Diff files ' .. vim.fn.fnameescape(left) .. ' ' .. vim.fn.fnameescape(right))",
      'local buf = vim.api.nvim_get_current_buf()',
      "local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\\n')",
      "assert(text:find('-local value = 1', 1, true), text)",
      "assert(text:find('+local value = 2', 1, true), text)",
      "vim.fn.writefile({ 'local value = 3' }, right)",
      "vim.cmd('edit')",
      "text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\\n')",
      "assert(text:find('+local value = 3', 1, true), text)",
      "assert(not text:find('+local value = 2', 1, true), text)",
      "vim.fn.delete(dir, 'rf')",
    })
  end)

  it('uses deletion colors for base numbers when DiffText has only a background', function()
    child({
      'vim.g.diffs_conflict = {}',
      "vim.api.nvim_set_hl(0, 'DiffChange', { bg = 0x565f73 })",
      "vim.api.nvim_set_hl(0, 'DiffText', { bg = 0x52494e })",
      "vim.api.nvim_set_hl(0, 'diffRemoved', { fg = 0xd08080 })",
      "vim.cmd('runtime plugin/diffs-collection.lua')",
      "local base = vim.api.nvim_get_hl(0, { name = 'DiffsConflictBaseNr' })",
      "local theirs = vim.api.nvim_get_hl(0, { name = 'DiffsConflictTheirsNr' })",
      'assert(base.fg == 0xd08080 and theirs.fg == 0x80a0c0)',
      "assert(base.bg == vim.api.nvim_get_hl(0, { name = 'DiffsConflictBase' }).bg)",
    })
  end)

  it('allows review without the Diff command or conflict attachment', function()
    child({
      'vim.g.diffs_review = {}',
      "vim.cmd('runtime plugin/diffs-collection.lua')",
      "assert(vim.fn.exists(':Diff') == 0)",
      "assert(vim.fn.exists(':Review') == 2)",
      'local path = vim.fn.tempname()',
      "vim.fn.writefile({ '<<<<<<< ours', 'old', '=======', 'new', '>>>>>>> theirs' }, path)",
      "vim.cmd('edit ' .. vim.fn.fnameescape(path))",
      "assert(package.loaded['diffs-collection.conflict'] == nil)",
      "assert(vim.fn.maparg('<Plug>(diffs-conflict-ours)', 'n') == '')",
      'vim.fn.delete(path)',
    })
  end)

  it('refreshes Git comparisons without replacing the quickfix list', function()
    child({
      'vim.g.diffs_diff = {}',
      "vim.cmd('runtime plugin/diffs-collection.lua')",
      'local repo = vim.fn.tempname()',
      "assert(vim.system({ 'git', 'init', '-q', repo }):wait().code == 0)",
      'vim.cmd.cd(repo)',
      "vim.fn.writefile({ 'base' }, 'file.txt')",
      "assert(vim.system({ 'git', 'add', 'file.txt' }):wait().code == 0)",
      "vim.fn.writefile({ 'changed' }, 'file.txt')",
      "vim.cmd('edit file.txt')",
      'local src = vim.api.nvim_get_current_buf()',
      "vim.cmd('Diff')",
      'local buf = vim.api.nvim_get_current_buf()',
      "vim.fn.setqflist({}, ' ', { title = 'build' })",
      "vim.fn.writefile({ 'external' }, 'file.txt')",
      'if not (vim._watch and vim._watch.active) then',
      "  vim.cmd('checktime ' .. src)",
      "  vim.cmd('edit')",
      'end',
      'assert(vim.wait(2000, function()',
      "  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false)):find('+external', 1, true)",
      'end))',
      "assert(vim.fn.getqflist({ title = 1 }).title == 'build')",
      'vim.api.nvim_buf_delete(buf, {})',
      "vim.fn.delete(repo, 'rf')",
    })
  end)

  it('discards stale session views without closing ordinary splits', function()
    local repo = vim.fn.tempname()
    local session = vim.fn.tempname()
    assert.are.equal(0, vim.system({ 'git', 'init', '-q', repo }):wait().code)
    assert.are.equal(
      0,
      vim
        .system({
          'git',
          '-C',
          repo,
          '-c',
          'user.name=Test',
          '-c',
          'user.email=test@example.com',
          '-c',
          'commit.gpgsign=false',
          'commit',
          '--allow-empty',
          '-qm',
          'base',
        })
        :wait().code
    )
    vim.fn.writefile({ 'one' }, repo .. '/one')
    vim.fn.writefile({ 'two' }, repo .. '/two')
    child({
      'vim.g.diffs_review = {}',
      "vim.cmd('runtime plugin/diffs-collection.lua')",
      ('vim.cmd.cd(%q)'):format(repo),
      "vim.cmd('edit one | vsplit two | Review HEAD')",
      'local review = vim.api.nvim_get_current_buf()',
      'vim.cmd.tabnew()',
      'vim.api.nvim_win_set_buf(0, review)',
      "vim.cmd('badd diffs://review:old')",
      ('vim.cmd.mksession(%q)'):format(session),
      "assert(vim.api.nvim_get_current_buf() == review and vim.b.diffs_source.kind == 'review')",
      'assert(#vim.api.nvim_list_tabpages() == 2)',
    })
    child({
      'vim.g.diffs_review = {}',
      "vim.cmd('runtime plugin/diffs-collection.lua')",
      ('vim.cmd.source(%q)'):format(session),
      'assert(vim.wait(1000, function()',
      '  for _, buf in ipairs(vim.api.nvim_list_bufs()) do',
      "    if vim.api.nvim_buf_get_name(buf):match('^diffs://') then return false end",
      '  end',
      '  return true',
      'end))',
      'assert(#vim.api.nvim_list_tabpages() == 1)',
      "assert(vim.fn.winnr('$') == 2)",
      'local names = { vim.fn.bufname(vim.fn.winbufnr(1)), vim.fn.bufname(vim.fn.winbufnr(2)) }',
      'table.sort(names)',
      "assert(vim.deep_equal(names, { 'one', 'two' }), vim.inspect(names))",
      "assert(not vim.fn.execute('messages'):find('without diffs_source metadata', 1, true))",
      "vim.cmd('Review HEAD')",
      "assert(vim.b.diffs_source.kind == 'review')",
    })
  end)

  it('keeps a comparison repopulated by a session hook', function()
    child({
      'vim.g.diffs_diff = {}',
      "vim.cmd('runtime plugin/diffs-collection.lua')",
      "vim.cmd('file diffs://review:custom')",
      'local session = vim.fn.tempname()',
      'vim.cmd.mksession(session)',
      'vim.cmd.bwipeout()',
      "vim.api.nvim_create_autocmd('SessionLoadPost', { once = true, callback = function()",
      "  local buf = vim.fn.bufnr('diffs://review:custom')",
      "  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { 'restored content' })",
      '  vim.bo[buf].modified = false',
      'end })',
      'vim.cmd.source(session)',
      'local done = false',
      'vim.schedule(function() done = true end)',
      'assert(vim.wait(1000, function() return done end))',
      "assert(vim.api.nvim_get_current_line() == 'restored content')",
    })
  end)
end)
