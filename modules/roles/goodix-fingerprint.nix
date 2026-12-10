{ config, lib, pkgs, goodix53x5-src, ... }:

let
  cfg = config.hardware.goodix53x5;

  goodixLibfprint = pkgs.libfprint.overrideAttrs (old: {
    pname = "libfprint-goodix53x5";

    version = "1.94.10";
    src = pkgs.fetchFromGitLab {
      domain = "gitlab.freedesktop.org";
      owner = "libfprint";
      repo = "libfprint";
      rev = "0c97a47d8ef405cd577b87058c1e89cae9d242e7";
      hash = "sha256-aNBUIKY3PP5A07UNg3N0qq+2cwb6Fk67oKQcXgr2G/4=";
    };

    patches = (old.patches or [ ]) ++ [
      "${goodix53x5-src}/patches/libfprint/libfprint-update-result.patch"
      "${goodix53x5-src}/patches/libfprint/libfprint-goodix53x5-usb-persist.patch"
      "${goodix53x5-src}/patches/libfprint/libfprint-idle-suspend-notify.patch"
    ];

    buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.libdeflate ];

    postPatch = (old.postPatch or "") + ''
      mkdir -p libfprint/drivers/goodix53x5
      cp -R --no-preserve=mode ${goodix53x5-src}/drivers/goodix53x5/. libfprint/drivers/goodix53x5/

      cp --no-preserve=mode ${goodix53x5-src}/tests/test-goodix53x5-milan-*.[ch] tests/
      for d in native-study native-preprocess native-match; do
        mkdir -p tests/$d
        cp -R --no-preserve=mode ${goodix53x5-src}/tests/$d/fixtures tests/$d/
      done

      patch -p1 < ${goodix53x5-src}/meson-integration.patch

      substituteInPlace libfprint/drivers/goodix53x5/device/session.c \
        --replace-fail '        if (self->psk_imported)' \
'#ifndef GOODIX53X5_ALLOW_PSK_RESET
        if (TRUE)
#else
        if (self->psk_imported)
#endif'
    '';

    env = (old.env or { }) // lib.optionalAttrs cfg.allowPskReset {
      NIX_CFLAGS_COMPILE = "-DGOODIX53X5_ALLOW_PSK_RESET";
    };
  });

  allowedPamServices = [ "gdm-fingerprint" ];

  deniedPamServices = [
    "sudo" "su" "su-l" "runuser" "runuser-l" "login" "sshd" "polkit-1" "doas"
    "passwd" "chsh" "chfn" "chpasswd" "newusers" "groupadd" "useradd"
    "gdm-password" "gdm-launch-environment" "gdm-autologin"
    "cups" "systemd-user" "other" "vlock" "xscreensaver" "i3lock" "i3lock-color"
    "swaylock" "hyprlock" "greetd" "lightdm" "sddm" "kde" "screen"
    "systemd-run0" "usermod" "userdel" "groupmod" "groupdel" "groupmems" "xlock"
  ];
in
{
  options.hardware.goodix53x5 = {
    enable = lib.mkEnableOption "Goodix 53x5 fingerprint reader (GNOME screen unlock only)";

    allowPskReset = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Allow the driver to overwrite the sensor's stored pre-shared key with
        the public all-zero key when it does not match. This is a persistent
        write to the device and may break Windows Hello pairing on a dual-boot.
        With the default (false) the driver refuses, and the reader will only
        work once the sensor already holds a key the driver can use.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.fprintd = {
      enable = true;
      package = pkgs.fprintd.override { libfprint = goodixLibfprint; };
    };

    security.pam.services =
      lib.genAttrs deniedPamServices (_: { fprintAuth = lib.mkForce false; })
      // { gdm-fingerprint.fprintAuth = lib.mkForce true; };

    programs.dconf.profiles.gdm.databases = [{
      settings."org/gnome/login-screen".enable-fingerprint-authentication = false;
    }];

    assertions = [
      {
        assertion =
          let
            enabled = lib.attrNames (lib.filterAttrs
              (_: s: (s.fprintAuth or false)) config.security.pam.services);
          in lib.all (n: lib.elem n allowedPamServices) enabled;
        message = ''
          goodix53x5: fingerprint authentication must only be enabled for
          ${lib.concatStringsSep ", " allowedPamServices}, but these PAM
          services also have fprintAuth enabled: ${lib.concatStringsSep ", "
            (lib.filter (n: !(lib.elem n allowedPamServices))
              (lib.attrNames (lib.filterAttrs
                (_: s: (s.fprintAuth or false)) config.security.pam.services)))}
          Add them to deniedPamServices in modules/roles/goodix-fingerprint.nix.
        '';
      }
    ];
  };
}
