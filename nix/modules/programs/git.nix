{ ... }:
{
  flake.modules.homeManager.git =
    { config, ... }:
    {
      programs.git = {
        enable = true;
        signing.format = null;
        settings = {
          user.name = config.systemConstants.adminName;
          user.email = config.systemConstants.adminEmail;
          init.defaultBranch = "master";
          push.autoSetupRemote = true;
          pull.rebase = true;
          fetch.prune = true;
          rerere.enabled = true;
          merge.conflictStyle = "zdiff3";
          diff.algorithm = "histogram";
        };

        # The repo's tracked hooks (.githooks/), resolved against the work tree
        includes = [
          {
            condition = "gitdir:~/dotfiles/";
            contents.core.hooksPath = ".githooks";
          }
        ];
      };
    };
}
