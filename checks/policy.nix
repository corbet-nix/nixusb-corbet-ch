# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/policy.nix — Layer 2: ../modules/packages.nix (policy only) against
# the REAL catalogue, via lib.evalModules.
#
# Extracted verbatim from checks/default.nix `policyExpectations` (4 entries,
# same order).
{
  lib,
  pkgs,
  allCatalogueEntries,
  policyBare,
  policyOff,
}:
[
  {
    name = "package-policy/catalogue-every-entry-has-a-nixpkgs-name";
    # nixusb has no third channel (no Flatpak-equivalent), so an entry with neither `arch` nor
    # `nixpkgs` would be undeliverable everywhere.
    ok = lib.all (t: t.nixpkgs != null) allCatalogueEntries;
  }
  {
    name = "package-policy/catalogue-every-nixpkgs-name-exists-in-this-nixpkgs";
    # THE check that catches a renamed or dropped nixpkgs attribute -- a typo or an upstream
    # rename here means a host silently stops getting the tool, discovered only when someone
    # goes looking for a USB device and finds no lsusb.
    ok = lib.all (t: lib.hasAttrByPath (lib.splitString "." t.nixpkgs) pkgs) allCatalogueEntries;
  }
  {
    name = "package-policy/bare-defaults-select-usbutils";
    # tools.inspection.enable defaults true -- the USB domain's own tooling is not a per-host
    # taste pick, so a bare eval already selects it.
    ok =
      policyBare.nixusb.packageNames == [ "usbutils" ]
      && policyBare.nixusb.archPackages == [ "usbutils" ]
      && policyBare.nixusb.aurPackages == [ ]
      && policyBare.nixusb.unavailableOnArch == [ ];
  }
  {
    name = "package-policy/disabling-the-only-group-selects-nothing";
    ok =
      policyOff.nixusb.want == [ ]
      && policyOff.nixusb.packageNames == [ ]
      && policyOff.nixusb.archPackages == [ ]
      && policyOff.nixusb.aurPackages == [ ]
      && policyOff.nixusb.unavailableOnArch == [ ];
  }
]
