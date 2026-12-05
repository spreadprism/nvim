set quiet := true

mod bench "scripts/bench"

# list available recipes
default:
  just --list

# render the generated init.lua source (the shipped file is compiled bytecode)
render:
  git add -A
  nix eval --raw .#wrappers.neovim --apply 'w: (w.eval {}).config.initLua.content' 2>/dev/null | bat --file-name=init.lua
