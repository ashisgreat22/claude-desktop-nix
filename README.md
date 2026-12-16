# claude-desktop-nix

Packages Anthropic's official Claude Desktop (Linux beta) for NixOS. Anthropic ships it only as a `.deb`;
this repackages that `.deb` (bundled Electron, patched with `autoPatchelfHook`). It is unfree.

Version is pinned in `sources.json`. `./update.sh` bumps it: it checks the repository signing key
fingerprint, verifies the signed `Release` file and the `Packages` indexes against it, then writes the
newest version and `.deb` hashes (x86_64 and aarch64).

## Use it

As a flake input in the NixOS config:

```nix
inputs.claude-desktop.url = "git+https://git.ashisgreat.xyz/penal-colony/claude-desktop-nix";
inputs.claude-desktop.inputs.nixpkgs.follows = "nixpkgs";

# in the module list
{
  nixpkgs.overlays = [ inputs.claude-desktop.overlays.default ];
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "claude-desktop" ];
  environment.systemPackages = [ pkgs.claude-desktop ];
}
```

Or copy `package.nix`, `sources.json` and `update.sh` into the config repo and use
`pkgs.callPackage ./pkgs/claude-desktop/package.nix { }`.

Try without installing: `NIXPKGS_ALLOW_UNFREE=1 nix run .#claude-desktop`.

## Notes

- Chromium's setuid `chrome-sandbox` cannot exist in the store, so it is removed and the user-namespace
  sandbox is used (works on default NixOS).
- Wayland: set `NIXOS_OZONE_WL=1` (the wrapper then passes the Wayland flags).
- The wrapper puts `bubblewrap`, `socat`, `openssh` and `xdg-utils` on `PATH`, which the .deb lists as dependencies/recommends.
- Credentials are stored via libsecret, so run a keyring (`services.gnome.gnome-keyring.enable = true;` or KWallet).
- Not packaged: the GNOME Shell search provider and the apt repository registration done by the .deb's postinst.

## Cowork (not packaged, untested)

Cowork runs a VM and looks for hardcoded FHS paths: `/usr/bin/qemu-system-x86_64`,
`/usr/share/OVMF/OVMF_CODE_4M.fd` (or `OVMF_CODE.fd`) and `/usr/libexec/virtiofsd` or `/usr/bin/virtiofsd`.
It also needs KVM. A NixOS-side shim that should satisfy those paths:

```nix
users.users.<you>.extraGroups = [ "kvm" ];
systemd.tmpfiles.rules = [
  "L+ /usr/bin/qemu-system-x86_64 - - - - ${pkgs.qemu_kvm}/bin/qemu-system-x86_64"
  "L+ /usr/share/OVMF/OVMF_CODE.fd - - - - ${pkgs.OVMF.fd}/FV/OVMF_CODE.fd"
  "L+ /usr/bin/virtiofsd - - - - ${pkgs.virtiofsd}/bin/virtiofsd"
];
```
