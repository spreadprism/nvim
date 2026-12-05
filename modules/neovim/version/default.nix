# The repo commit the config was built from, exposed to lua through nixInfo (no init.lua):
#   nixInfo(nil, "info", "rev")       full hash, "<hash>-dirty" when built from a dirty tree
#   nixInfo(nil, "info", "shortRev")  short hash, "<short>-dirty" likewise
# Unknown (e.g. built from a plain path, not a git checkout) gives "unknown".
{self, ...}: {
  flake.wrappers.neovim = {
    info = {
      rev = self.rev or self.dirtyRev or "unknown";
      shortRev = self.shortRev or self.dirtyShortRev or "unknown";
    };
  };
}
