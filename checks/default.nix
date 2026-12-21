# SPDX-License-Identifier: MIT OR Apache-2.0
# Pure evaluation checks — no VM, no host, no build of anything that acts on a machine.
#
# Everything nixusb produces is a pure function of nixusb.devices, so the entire contract is
# checkable by evaluating the module and reading the result back. Both directions are proven: the
# rules that SHOULD be generated are, and the inventories that MUST be rejected are.
#
# `systemManagerLib` (numtide/system-manager's own `lib`, e.g. `makeSystemConfig`) is accepted but
# deliberately NOT used below: it builds a real `nixpkgs.hostPlatform` closure, pulls in `userborn`,
# and `callPackage`s system-manager's own engine just to produce a `linkFarm` derivation -- exactly
# the "VM, host, build" weight this file's header rules out. `systemManagerModule` (the actual
# system-manager plane module, `system-manager/default.nix`) is what gives real coverage cheaply:
# plain `lib.evalModules` over it, same shape as `evalNixusb` below, exercises the REAL module the
# same way -- see `evalNixusbSystemManager` in ./fixtures.nix.
#
# Layout: shared evaluators and fixtures live in ./fixtures.nix (single source, explicit plain
# arguments, no `_module.args`); each property group below defines only its own expectation list
# (`./udev.nix`, `./resolve.nix`, `./policy.nix`, `./backends.nix`, `./home-manager.nix`, in that order). This file is
# thin assembly: concatenate in the original order and force at eval. No assertion moved, weakened,
# or duplicated; the package-layer split (resolve/policy/backends) mirrors the sibling nixfs repo.
{
  pkgs,
  nixpkgs,
  nixusbModule,
  systemManagerModule,
  homeManagerModule,
  systemManagerLib ? null,
}:
let
  lib = nixpkgs.lib;

  fixtures = import ./fixtures.nix {
    inherit
      lib
      pkgs
      nixusbModule
      systemManagerModule
      homeManagerModule
      ;
  };

  expectations = import ./udev.nix {
    inherit lib;
    inherit (fixtures)
      rules
      enabled
      disabled
      ambiguous
      duplicate
      slashName
      quoteName
      smEnabled
      smQuoteName
      failedAssertions
      ;
  };

  resolveExpectations = import ./resolve.nix {
    inherit lib;
    inherit (fixtures)
      resolve
      allFixtures
      repoEntry
      aurEntry
      ;
  };

  policyExpectations = import ./policy.nix {
    inherit lib pkgs;
    inherit (fixtures) allCatalogueEntries policyBare policyOff;
  };

  backendExpectations = import ./backends.nix {
    inherit lib;
    inherit (fixtures)
      outPathOf
      pkgNixos
      pkgNixosOff
      pkgNixosUdevOff
      pkgArch
      failedAssertions
      ;
  };

  homeManagerExpectations = import ./home-manager.nix {
    inherit lib;
    inherit (fixtures)
      hmEnabled
      hmDisabled
      hmAmbiguous
      hmSlashName
      hmPkg
      hmPkgOff
      fixture
      enabled
      disabled
      rules
      failedAssertions
      ;
  };

  allExpectations =
    expectations
    ++ resolveExpectations
    ++ policyExpectations
    ++ backendExpectations
    ++ homeManagerExpectations;

  failures = builtins.filter (e: !e.ok) allExpectations;
  report = lib.concatMapStringsSep "\n" (f: "  - ${f.name}") failures;
in
{
  purity =
    if failures != [ ] then
      throw ''
        nixusb checks FAILED (${toString (builtins.length failures)}/${toString (builtins.length allExpectations)}):
        ${report}
      ''
    else
      pkgs.runCommand "nixusb-purity-checks" { } ''
        echo "nixusb: ${toString (builtins.length allExpectations)} checks passed"
        touch $out
      '';
}
