# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/fixtures.nix — shared fixtures and plain helpers for the nixusb checks.
#
# Single source for every evaluator, fixture inventory, and evaluated config
# the property groups below read. Extracted verbatim from checks/default.nix
# (pre-split 480 lines); no assertion, default, or inventory changed here.
# Property groups receive what they need as explicit plain function arguments,
# never `_module.args`, and define no fixture of their own.
{
  lib,
  pkgs,
  nixusbModule,
  systemManagerModule,
  homeManagerModule,
}:
let
  # Evaluate the NixOS module standalone. `services.udev.extraRules` is stubbed as a plain option so
  # we don't have to drag in all of nixpkgs' NixOS module set just to read our own output back.
  #
  # `specialArgs.pkgs` and the `environment.systemPackages` stub are here for the PACKAGE layer
  # (../modules/install.nix, pulled in transitively through `nixusbModule` -- see ../modules/
  # default.nix): that module's `{ config, lib, pkgs, ... }:` signature needs a real `pkgs` to
  # resolve nixpkgs attribute names against, and its `environment.systemPackages` assignment needs
  # somewhere to land. Passing the REAL `pkgs` this checks file already receives (not a stub) is
  # what lets the checks below prove an actual nixpkgs attribute resolves, not just that some value
  # was assigned.
  evalNixusb =
    devices: extra:
    lib.evalModules {
      specialArgs = { inherit pkgs; };
      modules = [
        nixusbModule
        {
          options.services.udev.extraRules = lib.mkOption {
            type = lib.types.lines;
            default = "";
          };
          options.assertions = lib.mkOption {
            type = lib.types.listOf lib.types.unspecified;
            default = [ ];
          };
          options.environment.systemPackages = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [ ];
          };
        }
        ({ ... }: { nixusb.devices = devices; })
        extra
      ];
    };

  # Same idea, for system-manager's plane (`system-manager/default.nix`): it imports the SAME
  # `../modules/options.nix` `nixusbModule` does -- one definition of `nixusb.devices` and its
  # assertions, shared by both planes -- and projects the rules onto `environment.etc` instead of
  # `services.udev.extraRules`. Stubbing `environment.etc` the same way `services.udev.extraRules`
  # is stubbed above evaluates the REAL `systemManagerModule`, at the same near-zero pure-eval cost,
  # without pulling in `systemManagerLib.makeSystemConfig` (see default.nix header for why not).
  # Same `specialArgs.pkgs` / `environment.systemPackages` stub reasoning as evalNixusb above --
  # ../system-manager/default.nix's own Arch backend for the package layer lives in THIS module,
  # not a separate imported file, and needs both.
  evalNixusbSystemManager =
    devices: extra:
    lib.evalModules {
      specialArgs = { inherit pkgs; };
      modules = [
        systemManagerModule
        {
          options.environment.etc = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submodule {
                options.text = lib.mkOption {
                  type = lib.types.lines;
                  default = "";
                };
              }
            );
            default = { };
          };
          options.assertions = lib.mkOption {
            type = lib.types.listOf lib.types.unspecified;
            default = [ ];
          };
          options.environment.systemPackages = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [ ];
          };
        }
        ({ ... }: { nixusb.devices = devices; })
        extra
      ];
    };

  # Same idea, for the Home Manager plane (`home-manager/default.nix`): it imports the SAME
  # `../modules/options.nix`/`../modules/packages.nix` the other planes do and publishes the rules
  # under `programs.nixusb.rules` instead of a system path. Stubbing `home.packages` and
  # `programs.nixusb.rules` evaluates the REAL `homeManagerModule` at the same near-zero pure-eval
  # cost, without a real Home Manager evaluation -- matching how the system-manager plane above is
  # stubbed rather than run through its real engine.
  evalNixusbHomeManager =
    devices: extra:
    lib.evalModules {
      specialArgs = { inherit pkgs; };
      modules = [
        homeManagerModule
        {
          options.home.packages = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [ ];
          };
          # `programs.nixusb.rules` is deliberately NOT stubbed here: the Home Manager plane
          # declares it itself (home-manager/default.nix), and redeclaring it in this stub is a
          # duplicate-declaration error at eval.
          options.assertions = lib.mkOption {
            type = lib.types.listOf lib.types.unspecified;
            default = [ ];
          };
        }
        ({ ... }: { nixusb.devices = devices; })
        extra
      ];
    };

  fixture = {
    hyperx = {
      vendorId = "03f0";
      productId = "06be";
      serial = "EXAMPLE001";
      description = "HyperX Cloud III S Wireless headset";
      tags = [
        "audio"
        "headset"
      ];
      symlinkSubsystems = [ "sound" ];
    };
    shure-mv5c = {
      vendorId = "14ed";
      productId = "1010";
      description = "Shure MV5C USB microphone";
      tags = [
        "audio"
        "microphone"
      ];
    };
  };

  enabled = evalNixusb fixture { nixusb.enable = true; };
  disabled = evalNixusb fixture { nixusb.enable = false; };

  rules = enabled.config.nixusb.rules;

  smEnabled = evalNixusbSystemManager fixture { nixusb.enable = true; };

  hmEnabled = evalNixusbHomeManager fixture { nixusb.enable = true; };
  hmDisabled = evalNixusbHomeManager fixture { nixusb.enable = false; };

  hmAmbiguous = evalNixusbHomeManager {
    mic-a = {
      vendorId = "14ed";
      productId = "1010";
    };
    mic-b = {
      vendorId = "14ed";
      productId = "1010";
    };
  } { nixusb.enable = true; };

  hmSlashName = evalNixusbHomeManager {
    "my/cam" = {
      vendorId = "1234";
      productId = "5678";
    };
  } { nixusb.enable = true; };

  hmPkg = evalNixusbHomeManager { } { };
  hmPkgOff = evalNixusbHomeManager { } { nixusb.tools.inspection.enable = false; };

  # Collect the messages of assertions that actually FAILED, the way a NixOS build would.
  failedAssertions = cfg: map (a: a.message) (builtins.filter (a: !a.assertion) cfg.assertions);

  ambiguous = evalNixusb {
    mic-a = {
      vendorId = "14ed";
      productId = "1010";
    };
    mic-b = {
      vendorId = "14ed";
      productId = "1010";
    };
  } { nixusb.enable = true; };

  duplicate = evalNixusb {
    one = {
      vendorId = "03f0";
      productId = "06be";
      serial = "EXAMPLE001";
    };
    two = {
      vendorId = "03f0";
      productId = "06be";
      serial = "EXAMPLE001";
    };
  } { nixusb.enable = true; };

  # Regression guard for the udev-injection fix in modules/options.nix (`name` -- the attrset key --
  # used to go bare into ENV{NIXUSB_NAME} and SYMLINK+="usb/by-name/<name>/%k"). Both directions are
  # exercised: a `/`-bearing name (silent SYMLINK path nesting) and a `"`-bearing name (breaks the
  # udev rule's own quoting) must each trip the `invalidNames` assertion below, and an ordinary name
  # must not.
  slashName = evalNixusb {
    "my/cam" = {
      vendorId = "1234";
      productId = "5678";
    };
  } { nixusb.enable = true; };

  quoteName = evalNixusb {
    "weird\"name" = {
      vendorId = "1234";
      productId = "5678";
    };
  } { nixusb.enable = true; };

  # Same hostile name, evaluated through the system-manager plane -- proves the shared assertion
  # actually fires there too, not just on the NixOS side (system-manager is nixusb's documented
  # Arch target, and had zero coverage of its own before this).
  smQuoteName = evalNixusbSystemManager {
    "weird\"name" = {
      vendorId = "1234";
      productId = "5678";
    };
  } { nixusb.enable = true; };

  catalogue = import ../lib/catalogue.nix { };
  resolve = import ../lib/resolve.nix { inherit lib; };

  outPathOf = n: (lib.getAttrFromPath (lib.splitString "." n) pkgs).outPath;

  allCatalogueEntries = lib.concatMap (g: lib.attrValues catalogue.tools.${g}.packages) (
    lib.attrNames catalogue.tools
  );

  # ── Layer 1 fixtures: ../lib/resolve.nix against fixtures, independent of the real catalogue ─
  # The real catalogue has no `aur = true` entry and no `arch = null` entry today, so both branches
  # are exercised here rather than left unproven.
  repoEntry = {
    name = "repoapp";
    arch = "repoapp";
    nixpkgs = "repoapp";
  };
  aurEntry = {
    name = "aurapp";
    arch = "aurapp";
    aur = true;
    nixpkgs = "aurapp";
  };
  nixpkgsOnlyEntry = {
    name = "onlyapp";
    arch = null;
    nixpkgs = "onlyapp";
  };
  allFixtures = [
    repoEntry
    aurEntry
    nixpkgsOnlyEntry
  ];

  # ── Layer 2: ../modules/packages.nix (policy only) against the REAL catalogue, via
  #    lib.evalModules -- cheap enough to run without either backend's installer.
  evalPolicy =
    extra:
    (lib.evalModules {
      modules = [
        ../modules/packages.nix
        extra
      ];
    }).config;

  policyBare = evalPolicy { };
  policyOff = evalPolicy { nixusb.tools.inspection.enable = false; };

  # ── Layer 3 fixtures: the real backends -- ../modules/install.nix (pulled in transitively
  #    through nixusbModule, see ../modules/default.nix) and ../system-manager/default.nix's Arch
  #    half (pulled in through systemManagerModule) -- evaluated for what they actually RENDER,
  #    against the REAL pkgs this checks file was called with. An empty device inventory ({ }) is
  #    used throughout: the claims under test here are entirely about the package layer, which is
  #    independent of nixusb.devices.
  pkgNixos = evalNixusb { } { };
  pkgNixosOff = evalNixusb { } { nixusb.tools.inspection.enable = false; };
  pkgNixosUdevOff = evalNixusb { } { nixusb.enable = false; };
  pkgArch = evalNixusbSystemManager { } { };
in
{
  inherit
    evalNixusb
    evalNixusbSystemManager
    evalNixusbHomeManager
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
    smEnabled
    failedAssertions
    ambiguous
    duplicate
    slashName
    quoteName
    smQuoteName
    catalogue
    resolve
    outPathOf
    allCatalogueEntries
    repoEntry
    aurEntry
    nixpkgsOnlyEntry
    allFixtures
    evalPolicy
    policyBare
    policyOff
    pkgNixos
    pkgNixosOff
    pkgNixosUdevOff
    pkgArch
    ;
}
