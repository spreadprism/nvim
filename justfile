set quiet := true

mod bench "scripts/bench"
mod profile "scripts/profile"

# list available recipes
[private]
list:
  just --list

# render the generated init.lua source (the shipped file is compiled bytecode)
render:
  git add -A
  nix eval --raw .#wrappers.neovim --apply 'w: (w.eval {}).config.initLua.content' 2>/dev/null | bat --file-name=init.lua

# generate .luarc.json (lua-language-server: neovim runtime + every pinned plugin); rerun after changing pins
luarc:
  git add -A
  nix build .#luarc --out-link .luarc.json

# run :checkhealth [pkg] headless in nvim_dev and print the report to stdout (e.g. `just checkhealth which-key`)
checkhealth pkg="":
  nvim_dev --headless "+checkhealth {{ pkg }}" "+lua io.stdout:write(table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n') .. '\n')" "+qa!"

# show upstream drift of the pins without writing the lock (e.g. `just look which-key`)
look *params="":
  tack look {{ params }}

# fetch pins and rewrite the lock; all pins, or only the named ones (e.g. `just update which-key`)
update *params="":
  tack update {{ params }}

# revert the last tack edit to the pins / lock
undo *params="":
  tack undo {{ params }}

# reapply the last tack edit undone by `just undo`
redo *params="":
  tack redo {{ params }}
