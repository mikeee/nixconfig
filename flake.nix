{
  description = "Multi-machine NixOS flake with Home Manager, roles, overlays, and CI";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    nixos-hardware.url = "github:NixOS/nixos-hardware";
    "1password-shell-plugins".url = "github:1Password/shell-plugins";
    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";
    nixos-wsl.inputs.nixpkgs.follows = "nixpkgs";
    goodix53x5-libfprint = {
      url = "github:seaweeduk/goodix53x5-libfprint/32e17c417e4c6c296f735e442eaf0dbd0200a7b2";
      flake = false;
    };
  };

  outputs = inputs@{ nixpkgs, home-manager, nixos-hardware, nixos-wsl, ... }:
    let
      stateVersion = "25.11";
      stateVersionModule = { ... }: {
        system.stateVersion = stateVersion;
      };
      mkHost = { system, modules }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            onepassword-shell-plugins = inputs."1password-shell-plugins";
            goodix53x5-src = inputs.goodix53x5-libfprint;
          };
          modules = [
            home-manager.nixosModules.home-manager
            stateVersionModule
          ] ++ modules;
        };
    in {
      nixosConfigurations = {
        atlas = mkHost {
          system = "x86_64-linux";
          modules = [
            nixos-hardware.nixosModules.dell-xps-15-9570
            # To enable the NVIDIA GPU, uncomment the line below and comment out common-gpu-nvidia-disable
            # nixos-hardware.nixosModules.dell-xps-15-9570-nvidia
            nixos-hardware.nixosModules.common-gpu-nvidia-disable
            ./hosts/atlas/default.nix
          ];
        };
        vm-x86_64 = mkHost {
          system = "x86_64-linux";
          modules = [
            ./hosts/vm-x86_64/default.nix
          ];
        };
        vm-aarch64 = mkHost {
          system = "aarch64-linux";
          modules = [
            ./hosts/vm-aarch64/default.nix
          ];
        };
        wsl = mkHost {
          system = "x86_64-linux";
          modules = [
            nixos-wsl.nixosModules.default
            ./hosts/wsl/default.nix
          ];
        };
      };
    };
}
