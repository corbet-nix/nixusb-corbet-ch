# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/backends.nix — Layer 3: the real backends rendered against the REAL
# pkgs (NixOS install.nix via nixusbModule, Arch half via systemManagerModule).
#
# Extracted verbatim from checks/default.nix `backendExpectations` (9 entries,
# same order). An empty device inventory ({ }) is used throughout: the claims
# under test here are entirely about the package layer, which is independent
# of nixusb.devices.
{
  lib,
  outPathOf,
  pkgNixos,
  pkgNixosOff,
  pkgNixosUdevOff,
  pkgArch,
  failedAssertions,
}:
[
  {
    name = "package-install/nixos-installs-usbutils-from-nixpkgs";
    ok = lib.elem (outPathOf "usbutils") (
      map (p: p.outPath) pkgNixos.config.environment.systemPackages
    );
  }
  {
    name = "package-install/nixos-raises-no-assertion-for-the-real-catalogue";
    ok = failedAssertions pkgNixos.config == [ ];
  }
  {
    name = "package-install/nixos-disabling-the-group-installs-nothing";
    ok = pkgNixosOff.config.environment.systemPackages == [ ];
  }
  {
    name = "package-install/nixos-package-layer-is-independent-of-nixusb.enable";
    # nixusb.enable gates ONLY the udev projection (options.nix/nixos.nix). With it OFF, the
    # package layer must still install -- proving the two halves are genuinely decoupled rather
    # than accidentally sharing one gate.
    ok = lib.elem (outPathOf "usbutils") (
      map (p: p.outPath) pkgNixosUdevOff.config.environment.systemPackages
    );
  }
  {
    name = "package-arch/publishes-archPackages-for-usbutils";
    ok = lib.elem "usbutils" pkgArch.config.nixusb.archPackages;
  }
  {
    name = "package-arch/publishes-no-aurPackages-for-the-real-catalogue";
    ok = pkgArch.config.nixusb.aurPackages == [ ];
  }
  {
    name = "package-arch/raises-no-assertion-for-the-real-catalogue";
    ok = failedAssertions pkgArch.config == [ ];
  }
  # THE hard invariant: on an Arch host the package comes from pacman and NOTHING from nixpkgs.
  # usbutils has a live Arch source (the archPackages check above proves it), so it must never
  # also appear in this backend's own environment.systemPackages -- that would be a second,
  # PATH-losing copy shadowed by the very pacman package this backend just published.
  {
    name = "package-arch/never-installs-usbutils-from-nixpkgs-shadowing-pacman";
    ok =
      !(lib.elem (outPathOf "usbutils") (map (p: p.outPath) pkgArch.config.environment.systemPackages));
  }
  {
    name = "package-arch/environment-systemPackages-is-empty-today";
    # Sharpened form of the invariant above, for TODAY's catalogue specifically: usbutils is the
    # only entry and it has a live Arch source, so unavailableOnArch is empty and this backend
    # should install literally nothing from nixpkgs.
    ok = pkgArch.config.environment.systemPackages == [ ];
  }
]
