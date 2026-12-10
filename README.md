# nixconfig

Multi-machine NixOS flake for NixOS 25.11 with Home Manager, roles, overlays, and CI.

## Hosts
- atlas
- vm-x86_64
- vm-aarch64
- wsl (NixOS-WSL)

Home Manager is enabled for all hosts, including VMs and WSL.

If you build multiple hosts in one run, do not rely on the generic `result` symlink. Use a host-specific out-link instead:

```sh
nix --extra-experimental-features 'nix-command flakes' build \
	--out-link result-<host> \
	.#nixosConfigurations.<host>.config.system.build.toplevel
```

The `tests/build.sh` helper already does this, removes any stale generic `result` link, and writes outputs like `result-vm-x86_64`.

## Applying the Flake
To apply the flake to a specific host:

```sh
nixos-rebuild switch --flake github:mikeee/nixconfig#<host>
```
Replace `<host>` with one of the host names above.

## Fresh Machine
Every flake input is public, so a fresh machine installs straight from GitHub with no credentials:

```sh
sudo nixos-install --flake github:mikeee/nixconfig#<host>
```

The private `mikeee/dotfiles` repo is not a flake input. After the first login, the `dotfiles-sync` user service clones it over SSH to `~/dotfiles` and links `~/.config/nvim` to `~/dotfiles/.config/nvim`. On `atlas`, SSH authenticates with the YubiKey's OpenPGP authentication key through `gpg-agent`: plug the key in at login and enter its PIN when asked. If the key was not plugged in, replug it (this retriggers the sync) or run `systemctl --user start dotfiles-sync`.

## CI
Builds and checks are run via GitHub Actions. See `.github/workflows/ci-upstream-nix.yml`.

## Structure
- `flake.nix`: Flake entrypoint
- `hosts/`: Host configurations
- `modules/packages/`: Package module space (currently empty)
- `modules/roles/`: Role modules
- `overlays/`: Package overlays
- `tests/`: Build and activation tests
- `.github/workflows/`: CI workflows

## Neovim Config Source

Neovim config for user `mike` lives in the private `mikeee/dotfiles` repo at `.config/nvim`. It is cloned to `~/dotfiles` at runtime by the `dotfiles-sync` user service (see Fresh Machine) and `~/.config/nvim` is a symlink to the checkout, so it is editable in place. An existing real `~/.config/nvim` directory is left alone.

## Local Flake Build & Apply

To build and apply your locally written flake for a specific host, use:

```sh
sudo nixos-rebuild switch --flake .#<host>
```

To build and set the next-boot generation (without switching immediately), use:

```sh
sudo nixos-rebuild boot --flake .#<host>
```
