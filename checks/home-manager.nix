# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/home-manager.nix — Layer 3 (Home Manager plane): published rules byte-identical to the
# NixOS plane's, gated publication with the inventory still readable, the package layer independent
# of `nixusb.enable` with anti-shadowing, and the shared assertions firing on this plane.
{
  lib,
  hmEnabled,
  hmDisabled,
  hmAmbiguous,
  hmSlashName,
  hmPkg,
  hmPkgOff,
  fixture,
  enabled,
  disabled,
  rules,
  failedAssertions,
}:
[
  {
    name = "home-manager/publishes-rules-byte-identical-to-nixos-plane";
    ok = hmEnabled.config.programs.nixusb.rules == enabled.config.nixusb.rules;
  }
  {
    name = "home-manager/disabled-publishes-no-rules-but-inventory-stays-readable";
    # Compared against the NixOS `disabled` evaluation of the same fixture, not the raw fixture
    # attrset: evaluated devices carry submodule defaults (serial/host null, tags []) that the
    # raw fixture omits, so a raw comparison can never hold on either plane.
    ok =
      hmDisabled.config.programs.nixusb.rules == ""
      && hmDisabled.config.nixusb.devices == disabled.config.nixusb.devices;
  }
  {
    name = "home-manager/never-installs-usbutils-from-nixpkgs-shadowing-pacman";
    ok =
      hmPkg.config.nixusb.packageNames == [ "usbutils" ]
      && !(lib.any (p: p.pname or null == "usbutils") hmPkg.config.home.packages);
  }
  {
    name = "home-manager/disabling-the-group-selects-nothing";
    ok = hmPkgOff.config.nixusb.packageNames == [ ];
  }
  {
    name = "home-manager/ambiguous-model-assertion-fires";
    ok =
      let
        msgs = failedAssertions hmAmbiguous.config;
      in
      msgs != [ ] && lib.any (m: lib.hasInfix "more than one device with no `serial`" m) msgs;
  }
  {
    name = "home-manager/unsafe-name-assertion-fires";
    ok =
      let
        msgs = failedAssertions hmSlashName.config;
      in
      msgs != [ ] && lib.any (m: lib.hasInfix "not a safe udev identifier" m) msgs;
  }
]
