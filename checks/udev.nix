# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/udev.nix — udev rule rendering, enable/disable projection, and
# inventory validation (both planes, both test directions).
#
# Extracted verbatim from checks/default.nix `expectations` (17 entries, same
# order); no assertion added, removed, or reworded. Receives shared fixtures
# as explicit plain arguments.
{
  lib,
  rules,
  enabled,
  disabled,
  ambiguous,
  duplicate,
  slashName,
  quoteName,
  smEnabled,
  smQuoteName,
  failedAssertions,
}:
[
  {
    name = "serial-bearing device matches on its serial";
    ok = lib.hasInfix ''ATTRS{serial}=="C1V51706C2"'' rules;
  }
  {
    name = "every declared device gets its NIXUSB_NAME stamped";
    ok =
      lib.hasInfix ''ENV{NIXUSB_NAME}="hyperx"'' rules
      && lib.hasInfix ''ENV{NIXUSB_NAME}="shure-mv5c"'' rules;
  }
  {
    name = "a serial-less device emits no serial matcher at all";
    # Its rule must not carry an empty ATTRS{serial}=="" that would match nothing.
    ok = !(lib.hasInfix ''ATTRS{serial}==""'' rules);
  }
  {
    name = "tags are exported colon-separated";
    ok = lib.hasInfix ''ENV{NIXUSB_TAGS}="audio:headset"'' rules;
  }
  {
    name = "symlinks land in a per-device directory keyed by kernel name";
    ok = lib.hasInfix ''SYMLINK+="usb/by-name/hyperx/%k"'' rules;
  }
  {
    name = "a device that asked for no symlinks gets none";
    ok = !(lib.hasInfix "usb/by-name/shure-mv5c" rules);
  }
  {
    name = "rules reach services.udev when enabled";
    ok = enabled.config.services.udev.extraRules == rules;
  }
  {
    name = "rules are NOT written to udev when disabled";
    ok = disabled.config.services.udev.extraRules == "";
  }
  {
    name = "the inventory stays readable by consumers even when disabled";
    # This is the whole point: sibling modules read nixusb.devices at eval time regardless.
    ok = disabled.config.nixusb.devices ? hyperx;
  }
  {
    name = "two serial-less devices of the same model are REJECTED";
    # Both guards fire here, and correctly so: with `serial = null` the two entries also collapse
    # to the same identity key, so the duplicate check trips alongside the ambiguity check.
    ok = builtins.length (failedAssertions ambiguous.config) >= 1;
  }
  {
    name = "the same physical identity declared twice is REJECTED";
    ok = builtins.length (failedAssertions duplicate.config) >= 1;
  }
  {
    name = "a valid inventory raises no assertion";
    ok = failedAssertions enabled.config == [ ];
  }
  {
    name = "a device name containing '/' is REJECTED (would silently nest a SYMLINK directory)";
    ok = builtins.length (failedAssertions slashName.config) >= 1;
  }
  {
    name = ''a device name containing '"' is REJECTED (would break out of the udev rule's quoting)'';
    ok = builtins.length (failedAssertions quoteName.config) >= 1;
  }
  {
    name = "system-manager plane: rules reach environment.etc when enabled (same shared options.nix)";
    ok = smEnabled.config.environment.etc."udev/rules.d/70-nixusb-by-name.rules".text == rules;
  }
  {
    name = "system-manager plane: a valid inventory raises no assertion";
    ok = failedAssertions smEnabled.config == [ ];
  }
  {
    name = ''system-manager plane: a device name containing '"' is REJECTED too (shared assertion, not NixOS-only)'';
    ok = builtins.length (failedAssertions smQuoteName.config) >= 1;
  }
]
