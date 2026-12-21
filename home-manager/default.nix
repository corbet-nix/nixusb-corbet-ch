# SPDX-License-Identifier: MIT OR Apache-2.0
# Home Manager plane: Home Manager has no udev surface -- udev reads only system directories
# (/etc/udev/rules.d), which a per-user configuration cannot write. So this plane follows the
# system-manager backend's "publish, do not install system paths" contract: it imports the same
# ../modules/options.nix and ../modules/packages.nix both other planes import, publishes the
# rendered rules as data under `programs.nixusb.rules` for a host wrapper or sibling module to
# consume, and installs into `home.packages` only the entries with no Arch package at all --
# exactly the system-manager plane's `nixpkgsOnly` rule and anti-shadowing rule, restated for the
# Home Manager surface. The inventory, its (ungated) assertions, and the catalogue are the same
# shared files; there is exactly one definition of `nixusb.devices` in this repository.
#
# The anti-shadowing rule, same as system-manager/default.nix: an entry with an Arch name installed
# from nixpkgs too would sit on `PATH` behind the distro copy and never win, so it is published via
# `nixusb.archPackages`/`aurPackages` (computed by ../modules/packages.nix) and installed from
# nowhere here; only `nixpkgsOnly` entries land in `home.packages`. The package layer is ungated on
# `nixusb.enable`, exactly as both existing backends behave; only the rules publication is gated.
{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.nixusb;

  # The only entries this plane may touch with nixpkgs. Filtered from `cfg.want` directly (not
  # re-derived from `packageNames`) so a bug that changed what gets installed here could not also
  # quietly change what the option reports.
  nixpkgsOnly = lib.filter (t: t.arch == null) cfg.want;

  path = name: lib.splitString "." name;
  resolves = t: lib.hasAttrByPath (path t.nixpkgs) pkgs;
  missing = lib.filter (t: !(resolves t)) nixpkgsOnly;
in
{
  imports = [
    ../modules/options.nix
    ../modules/packages.nix
  ];

  options.programs.nixusb.rules = lib.mkOption {
    type = lib.types.lines;
    internal = true;
    readOnly = true;
    description = ''
      The generated udev rules, published as data for a host wrapper to consume. Home Manager
      cannot write `/etc/udev/rules.d` (udev reads only system directories), so this plane
      publishes the rules here instead of installing them. Gated on `nixusb.enable`: when
      disabled, this is `""` while `nixusb.devices` stays readable.
    '';
  };

  config = {
    # A single conditional assignment, not `lib.mkIf cfg.enable` plus a declaration `default`:
    # this option is read-only, and a default definition plus any second definition counts as
    # "set multiple times" at eval (proven). One assignment discharges that: the published value
    # is `cfg.rules` when enabled and `""` when disabled.
    programs.nixusb.rules = if cfg.enable then cfg.rules else "";

    assertions = [
      {
        assertion = missing == [ ];
        message = ''
          nixusb: ${toString (builtins.length missing)} nixpkgs-only package(s) do not exist in
          this nixpkgs: ${lib.concatStringsSep ", " (map (t: t.nixpkgs) missing)}.

          This is a catalogue problem, not a host problem -- a package was renamed or dropped
          upstream. Fix ../lib/catalogue.nix so every host gets the correction, rather than pinning
          an older nixpkgs or omitting the entry on one machine.
        '';
      }
    ];

    home.packages = map (t: lib.getAttrFromPath (path t.nixpkgs) pkgs) (
      lib.filter resolves nixpkgsOnly
    );
  };
}
