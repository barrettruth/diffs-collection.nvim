# diffs-collection.nvim

File comparisons, repository review, and conflict resolution for
[diffs.nvim](https://forge.barrettruth.com/barrettruth/diffs.nvim).

| Component | Description | Screenshot |
| --- | --- | --- |
| [diffs-diff](#diffs-diff) | File and buffer comparisons with `:Diff` | [Preview](https://github.com/user-attachments/assets/cf6ee989-4f43-4593-8434-92c8fa14d610) |
| [diffs-review](#diffs-review) | Repository review with `:Review` | [Preview](https://github.com/user-attachments/assets/db10fc60-8d97-48a3-9ca4-95e9bc5cb5e7) |
| [diffs-conflict](#diffs-conflict) | Conflict highlighting and resolution | [Preview](https://github.com/user-attachments/assets/6052c0e4-0480-4f91-ac42-b1423fde05bc) |

<img width="1721" height="1035" alt="image" src="https://github.com/user-attachments/assets/92d0d94f-b460-4458-9f24-6c43b0bdea05" />

## Installation

> [!NOTE]
> Initialize the `vim.g.diffs_*` tables for the components you want
> before loading either plugin. Load `diffs.nvim` first, then `diffs-collection.nvim`.

For example, to enable all three components with `vim.pack` (Neovim 0.12+):

```lua
vim.g.diffs_diff = {}
vim.g.diffs_review = { layout = 'split' }
vim.g.diffs_conflict = {}

vim.pack.add({
  'https://forge.barrettruth.com/barrettruth/diffs.nvim',
  'https://forge.barrettruth.com/barrettruth/diffs-collection.nvim',
}, { load = true })
```

## Configuration

Define a component's `vim.g.diffs_*` table before loading the plugin to enable it.

### diffs-diff

Compare files, buffers, and Git objects with `:Diff`. Enable with default settings:

```lua
vim.g.diffs_diff = {
  layout = 'unified', -- 'unified', 'stacked', or 'split'
  difftastic = false, -- true or { args = {} } to enable Difftastic
}
```

See `:help g:diffs_diff` for more information.

### diffs-review

Review repository changes with `:Review`. Enable with default settings:

```lua
vim.g.diffs_review = {
  layout = 'unified', -- 'unified', 'stacked', or 'split'
}
```

See `:help g:diffs_review` for more information.

### diffs-conflict

Highlight and resolve conflict markers in the working buffer. Enable with:

```lua
vim.g.diffs_conflict = {}
```

See `:help g:diffs_conflict` for more information.

## Hunk actions

Run `:Review ++layout=unified HEAD`. From the top of the review, press `]c` to
jump to the first hunk. Press `]c` again to skip to the next hunk, or use `]C`
to walk through changed blocks. Use `dp`/`do` to stage/unstage.

| Key | Action |
| --- | --- |
| `]c` / `[c` | Next / previous hunk |
| `]C` / `[C` | Next / previous block of changed lines |
| `dp` | Stage the current hunk or visual selection |
| `do` | Unstage the current hunk or visual selection |

See `:help diffs-collection-actions` for more information.

## Documentation

```vim
:help diffs-collection
```
