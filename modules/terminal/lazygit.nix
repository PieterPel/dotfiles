let
  module = "lazygit";
in
{
  flake.modules.homeManager.${module} =
    { config
    , lib
    , pkgs
    , ...
    }:
    let
      cfg = config.modules.terminal.${module};
      lazygitBin = lib.getExe pkgs.lazygit;
    in
    {
      options.modules.terminal.${module} = {
        enable = lib.mkEnableOption "Enable ${module}.";
      };
      config = lib.mkIf cfg.enable (lib.mkMerge [
        {
          programs.lazygit.enable = true;

          programs.tmux.extraConfig = lib.mkAfter ''
            bind g display-popup -E -w 90% -h 90% -d "#{pane_current_path}" "${lazygitBin}"
          '';
        }

        (lib.mkIf config.modules.terminal.zellij.enable {
          modules.terminal.zellij.extraTmuxKeybinds = ''
            bind "g" {
              Run "${lazygitBin}" { floating true; close_on_exit true; }
              SwitchToMode "Normal";
            }
          '';
        })
      ]);
    };
}
