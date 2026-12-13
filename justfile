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

# run :checkhealth [pkg] headless in nvim_dev and print the report to stdout (e.g. `just checkhealth which-key`)
checkhealth pkg="":
  nvim_dev --headless "+checkhealth {{ pkg }}" "+lua local n = -1; vim.wait(10000, function() if vim.bo.filetype ~= 'checkhealth' then return false end; local c = vim.api.nvim_buf_line_count(0); if c > 1 and c == n then return true end; n = c end, 200)" "+lua io.stdout:write(table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n') .. '\n')" "+qa!"

# run gooseman's fake servers for test/http/*.http: HTTP echo on :18080, gRPC on :50051 (Ctrl-C stops both)
serve:
  #!/usr/bin/env bash
  trap 'kill 0' EXIT
  gooseman_http_server 18080 &
  gooseman_grpc_server localhost:50051 &
  wait

# run test/http/{curl,grpcurl}.http headless in nvim_dev (`:Honk all`) against `just serve`'s servers, started here
test-http:
  #!/usr/bin/env bash
  set -u
  trap 'kill $(jobs -p) 2>/dev/null' EXIT
  gooseman_http_server 18080 >/dev/null 2>&1 &
  gooseman_grpc_server localhost:50051 >/dev/null 2>&1 &
  for _ in $(seq 50); do
    (exec 3<>/dev/tcp/127.0.0.1/18080 && exec 4<>/dev/tcp/127.0.0.1/50051) 2>/dev/null && break
    sleep 0.1
  done
  status=0
  for file in test/http/curl.http test/http/grpcurl.http; do
    echo "== $file"
    nvim_dev --headless "$file" "+Honk env local" "+Honk all" || status=1
  done
  exit $status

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
