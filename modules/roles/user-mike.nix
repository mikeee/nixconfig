{ config, lib, pkgs, ... }:
let
  dotfilesSync = pkgs.writeShellScript "dotfiles-sync" ''
    export PATH=${lib.makeBinPath [ pkgs.git pkgs.openssh pkgs.coreutils ]}
    dir="$HOME/dotfiles"

    if [ -d "$dir/.git" ]; then
      git -C "$dir" pull --ff-only || true
    else
      git clone git@github.com:mikeee/dotfiles.git "$dir" || exit 0
    fi

    mkdir -p "$HOME/.config"
    if [ ! -e "$HOME/.config/nvim" ] || [ -L "$HOME/.config/nvim" ]; then
      ln -sfn "$dir/.config/nvim" "$HOME/.config/nvim"
    fi
  '';
  shellAliases = { };
  gpgInitSnippet = ''
    if [[ -t 1 ]]; then
      export GPG_TTY="$(tty)"
      gpg-connect-agent updatestartuptty /bye >/dev/null
    fi
  '';
in {
  config = {
    users.users.mike = {
      isNormalUser = true;
      description = "mike";
      home = "/home/mike";
      shell = pkgs.zsh;
      extraGroups = [ "networkmanager" "wheel" "onepassword-cli" ];
    };

    programs.zsh.enable = true;

    home-manager.useGlobalPkgs = true;
    home-manager.useUserPackages = true;
    home-manager.backupFileExtension = "backup";
    home-manager.users.mike = {
      home.stateVersion = config.system.stateVersion;
      home.packages = with pkgs; [ vim git gcc ];
      home.sessionVariables.EDITOR = "vim";
      systemd.user.services.dotfiles-sync = {
        Unit = {
          Description = "Clone or update the private dotfiles repo and link the Neovim config";
          After = [ "network-online.target" "yubikey-ssh-refresh.service" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${dotfilesSync}";
        };
        Install.WantedBy = [ "default.target" ];
      };
      systemd.user.services.gpg-agent-startup-refresh = {
        Unit = {
          Description = "Refresh gpg-agent startup tty/display for GUI pinentry";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${pkgs.gnupg}/bin/gpg-connect-agent updatestartuptty /bye";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
      programs.bash = {
        enable = true;
        inherit shellAliases;
        initExtra = gpgInitSnippet;
      };
      programs.git = {
        enable = true;
        settings = {
          user = {
            name = "Mike Nguyen";
            email = "hey@mike.ee";
            signingkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFIsG3aYMiSKMkWQko0AW2nzl+khUYgZ5eDyJeWFCFCX";
          };
          commit = {
            gpgSign = true;
          };
          gpg = {
            format = "ssh";
          };
          push = {
            autoSetupRemote = true;
          };
          url."git@github.com:" = {
            pushInsteadOf = "https://github.com/";
          };
        };
      };
      programs.neovim = {
        enable = true;
        extraPackages = with pkgs; [ unzip wget ];
        plugins = [ pkgs.vimPlugins.lazy-nvim ];
        withRuby = false;
        withPython3 = false;
      };
      programs.zsh = {
        enable = true;
        inherit shellAliases;
        initContent = gpgInitSnippet;
      };
    };
  };
}