# Per filetype code: every `./<ft>/init.lua` is inlined into init.lua (order 1000, after which-key)
# as the body of a `FileType` autocmd for `<ft>`, so it runs once per buffer of that filetype:
#   vim.api.nvim_create_autocmd("FileType", { pattern = "<ft>", callback = function(...) <body> end })
# The callback args come in as `...`, valid at the top of a file too, so LuaLS sees a typed local:
#   ---@type vim.api.keyset.create_autocmd.callback_args
#   local args = ...
# (`args.buf` is the buffer, use `buffer = args.buf` for keymaps). The body can `return` early. Plugins tied to a filetype live in subdirs (./<ft>/<plugin>/), as normal modules.
{root, ...}: {
  flake.wrappers.neovim = {lib, ...}: let
    filetypes = lib.pipe (builtins.readDir ./.) [
      (lib.filterAttrs (ft: t: t == "directory" && builtins.pathExists (./. + "/${ft}/init.lua")))
      builtins.attrNames
    ];
    wrap = ft: let
      path = ./. + "/${ft}/init.lua";
      body = lib.removeSuffix "\n" (builtins.readFile path);
    in ''
      -- [[ ${lib.removePrefix "${toString root}/" (toString path)} ]]
      vim.api.nvim_create_autocmd("FileType", {
      	pattern = ${builtins.toJSON ft},
      	callback = function(...)
      ${body}
      	end,
      })
    '';
  in {
    initLua.content = lib.mkOrder 1000 (lib.concatMapStrings wrap filetypes);
  };
}
