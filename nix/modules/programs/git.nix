{ ... }:
{
  flake.modules.homeManager.git =
    { config, ... }:
    {
      programs.git = {
        enable = true;
        # `git tag -s` and `git commit -S` sign with the host's own SSH key (no gpg here);
        # nothing is signed by default.
        signing = {
          format = "ssh";
          key = "~/.ssh/id_ed25519.pub";
        };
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
