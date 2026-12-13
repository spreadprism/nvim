# Plan

## Context socket for pi

pi runs in its own TUI in a herdr pane and replaces crust.nvim (see `~/workspace/workbench/PLAN.md`).
It still needs to know what the editor is showing: the file, the cursor, the diagnostics. This
is the neovim half of that: a socket pi can read from and can do nothing else with.

### Decisions

- **A dedicated socket, not neovim's RPC socket.** `$XDG_RUNTIME_DIR/nvim.<pid>.0` can run
  anything in the editor. This one is served from lua (`vim.uv` pipe) and only answers a fixed
  set of queries, so it is read-only by construction.
- **Named after the herdr pane.** A tab can hold several neovims, so each one serves its own
  socket, at `$XDG_RUNTIME_DIR/nvim-context/<session>/<workspace>/<tab>/<pane>.sock` (the ids
  of the `herdr` global, `modules/plugins/navigation/herdr`). A client finds a pane's neovim
  from the pane id, the neovims of a tab by listing its directory: no pids.
- **Only inside a herdr pane.** Without `HERDR_ENV` / `HERDR_PANE_ID` nothing is served.
- **Split of work.** The serving module lives here. The client (a Go CLI and a pi skill) lives in
  the pi repo.

### The module

A feature module like the others (`default.nix` + `init.lua`), next to
`modules/plugins/navigation/herdr`. No plugin pin: it is lua in this repo.

- Starts on `DeferredUIEnter`, so it costs nothing at startup.
- Creates `$XDG_RUNTIME_DIR/nvim-context/<session>/<workspace>/<tab>/`, every level `0700`,
  removes a stale socket left by a crashed instance, binds (`0600`), and removes its socket on
  `VimLeavePre` (then the directories left empty).
- A second neovim in the same pane (started in a `:terminal` of the first) finds the socket
  alive and does not serve (the first one keeps it), with a notification.
- Requests are handled with `vim.schedule`, since the pipe callbacks run outside the main loop.
- `:checkhealth` reports the socket path and whether it is being served.

### Protocol

Implemented in `modules/plugins/navigation/context-socket/init.lua`. One JSON object per line
each way, one request per connection (the server closes it after the answer; a request must
arrive within 5 s and fit in 4 KiB). Lines and columns are 1-based, columns in bytes, `to` is
inclusive. Paths in answers are absolute (`null` for a buffer without a file); a request path
may be absolute or relative to neovim's cwd, symlinks are resolved.

A buffer object (`buf_info`):

```json
{"buf": 3, "path": "/abs/file.lua", "name": "/abs/file.lua", "buftype": "", "filetype": "lua",
 "modified": false, "lines": 120}
```

| Request | Answer |
|---|---|
| `{"q":"context"}` | `{"cwd", "branch" (null when detached / not a repo), "current": buffer, "cursor": {"line","col"}, "selection": null or {"mode": "char"\|"line"\|"block", "start": {"line","col"}, "end": {"line","col"}}, "buffers": [buffer] (listed ones)}` |
| `{"q":"diagnostics"}` | `{"diagnostics": [{"path","buf","line","col","end_line","end_col","severity": "error"\|"warn"\|"info"\|"hint","source","code","message"}]}` for every loaded buffer, sorted by buffer then position |
| `{"q":"diagnostics","path":"..."}` | the same, for that file (empty list when it is not loaded) |
| `{"q":"buffer","path":"..."[,"from":n][,"to":n]}` | buffer + `{"from","to","content": [lines]}`, as in the editor, unsaved changes included |

Errors: `{"error":"..."}` (`unknown query`, `invalid json`, `path required`, `no loaded file
buffer for ...`, `request too long`). There is no query that writes, moves the cursor, or
evaluates anything.

The current buffer / cursor are those of the current window, or of the previous one when the
current window is a float (a picker). `selection` is only set while in visual mode.

### Finding the socket (client side)

Root: `$XDG_RUNTIME_DIR/nvim-context`. `<session>` is `HERDR_SESSION` (`default` without one),
`<workspace>` `HERDR_WORKSPACE_ID`, `<tab>` `HERDR_TAB_ID`, `<pane>` `HERDR_PANE_ID`.

1. A given pane: `<root>/<session>/<workspace>/<tab>/<pane>.sock` (its tab from `herdr pane get`).
2. pi's own tab: `<root>/<session>/<workspace>/<tab>/last`, a symlink to the `<pane>.sock` of
   the neovim of the tab that had focus last; every `*.sock` of that directory is a neovim of
   the tab.
3. Else `<root>/last`: a symlink (relative to the root) to the socket of the neovim that had
   focus last anywhere. Covers pi in a tab of its own.

Both links are set when a neovim starts serving and on every `FocusGained`, and removed with it
when they still point at it. Ids are used as is, except characters outside `[A-Za-z0-9._-]`,
which become `_` (`w1S:t1` -> `w1S_t1`).

### Resolved

- Field names: as above; the Go client follows them.
- `buffer` only returns loaded buffers backed by a file (`buftype` empty, a name): terminal and
  scratch buffers can hold secrets. A file that is not loaded is read from disk by the client.
- pi in neovim's tab or in its own: both work (own tab socket first, then `last`).
- crust.nvim is going to be removed; nothing here depends on it.
