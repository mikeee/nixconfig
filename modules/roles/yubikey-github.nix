{ lib, pkgs, ... }:
let
  gpgSshSocket = "/run/user/1000/gnupg/S.gpg-agent.ssh";
  sshPublicKeyFile = "~/.ssh/github-yubikey.pub";

  sshKeygenWithGpgAgent = pkgs.writeShellScript "ssh-keygen-gpg-agent" ''
    export SSH_AUTH_SOCK="${gpgSshSocket}"
    exec ${pkgs.openssh}/bin/ssh-keygen "$@"
  '';

  refreshCardKey = pkgs.writeShellScript "yubikey-ssh-refresh" ''
    export PATH=${lib.makeBinPath [ pkgs.gnupg pkgs.openssh pkgs.coreutils pkgs.gawk pkgs.gnugrep ]}
    export SSH_AUTH_SOCK="${gpgSshSocket}"

    grip=""
    for _ in $(seq 1 10); do
      gpg --card-status >/dev/null 2>&1 || true
      grip=$(gpg-connect-agent "SCD KEYINFO --list" /bye \
        | awk '$1 == "S" && $2 == "KEYINFO" { for (i = 3; i <= NF; i++) if ($i == "OPENPGP.3") { print $3; exit } }')
      [ -n "$grip" ] && break
      sleep 1
    done
    [ -n "$grip" ] || exit 0

    mkdir -p "$HOME/.gnupg" "$HOME/.ssh"
    echo "$grip" > "$HOME/.gnupg/sshcontrol"
    chmod 600 "$HOME/.gnupg/sshcontrol"

    ssh-add -L | grep -m1 'cardno:' > "$HOME/.ssh/github-yubikey.pub"
  '';
in
{
  hardware.gpgSmartcards.enable = true;

  programs.gnupg.agent.enableSSHSupport = true;

  programs.ssh.knownHosts."github.com" = {
    hostNames = [ "github.com" ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
  };

  systemd.user.services.yubikey-ssh-refresh = {
    description = "Expose the YubiKey OpenPGP authentication key to gpg-agent and ssh";
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${refreshCardKey}";
      ExecStartPost = "-${pkgs.systemd}/bin/systemctl --user start --no-block dotfiles-sync.service";
    };
  };

  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="1050", TAG+="systemd", ENV{SYSTEMD_USER_WANTS}+="yubikey-ssh-refresh.service"
  '';

  home-manager.users.mike = {
    programs.ssh = {
      enable = true;
      enableDefaultConfig = false;
      settings."github.com" = {
        HostName = "github.com";
        User = "git";
        IdentityAgent = gpgSshSocket;
        IdentityFile = sshPublicKeyFile;
        IdentitiesOnly = true;
      };
    };

    programs.git.settings = {
      user.signingkey = lib.mkForce sshPublicKeyFile;
      gpg.ssh.program = "${sshKeygenWithGpgAgent}";
    };
  };
}
