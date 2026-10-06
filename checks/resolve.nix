# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/resolve.nix — Layer 1: ../lib/resolve.nix against fixtures,
# independent of the real catalogue.
#
# Extracted verbatim from checks/default.nix `resolveExpectations` (7 entries,
# same order). The real catalogue has no `aur = true` entry and no
# `arch = null` entry today, so both branches are exercised here rather than
# left unproven.
{
  lib,
  resolve,
  allFixtures,
  repoEntry,
  aurEntry,
}:
[
  {
    name = "package-resolve/arch-excludes-aur-and-nixpkgs-only-entries";
    ok = resolve.archPackages allFixtures == [ "repoapp" ];
  }
  {
    name = "package-resolve/aur-holds-only-aur-entries";
    ok = resolve.aurPackages allFixtures == [ "aurapp" ];
  }
  {
    name = "package-resolve/arch-and-aur-never-emit-a-null";
    # A null pacman name must never reach a package list -- `pacman -S` would be handed a literal
    # "null" and fail the whole transaction, taking every other package in the converge with it.
    ok =
      !(builtins.elem null (resolve.archPackages allFixtures))
      && !(builtins.elem null (resolve.aurPackages allFixtures));
  }
  {
    name = "package-resolve/unavailable-on-arch-reports-the-nixpkgs-only-entry";
    ok = resolve.unavailableOnArch allFixtures == [ "onlyapp" ];
  }
  {
    name = "package-resolve/unavailable-on-arch-ignores-entries-that-do-have-arch";
    ok =
      resolve.unavailableOnArch [
        repoEntry
        aurEntry
      ] == [ ];
  }
  {
    name = "package-resolve/arch-and-nixpkgs-only-partitions-are-disjoint";
    ok =
      let
        namesWithArch = map (t: t.name) (lib.filter (t: t.arch != null) allFixtures);
      in
      lib.intersectLists namesWithArch (resolve.unavailableOnArch allFixtures) == [ ];
  }
  {
    name = "package-resolve/empty-selection-resolves-to-empty-everywhere";
    ok =
      resolve.archPackages [ ] == [ ]
      && resolve.aurPackages [ ] == [ ]
      && resolve.unavailableOnArch [ ] == [ ];
  }
]
