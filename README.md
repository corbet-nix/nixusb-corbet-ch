# nixusb

The host's USB device inventory as declared data, plus a stable, enumeration-independent identity
stamped onto every device node those devices create.

`nixusb` is one repository in the `nix*` family, where each repository owns one concern. This
repository owns the USB device inventory, its udev projection, and the host's USB inspection
tooling.

## The problem

The kernel names USB-backed device nodes by enumeration order, not by hardware identity:

```
/dev/snd/card1     /dev/video0     /dev/ttyUSB0     /dev/sdb
```

That ordering is not stable across a reboot, a replug, a dock hotplug, or a kernel update, and it
is not stable across two machines with the same devices attached. A consumer that hardcodes one
of those names is bound to the wrong device after any of those events.

This is the same failure class the `nixgpu` sibling solved for DRM with its `stable-device-paths`
module. `nixusb` is the USB-side counterpart: it keeps the same shape but identifies devices by
USB vendor ID, product ID, and serial instead of by PCI address.

## Inventory

The inventory is declared under `nixusb.devices` and keyed by the stable name each device should
be known by:

```nix
nixusb.devices = {
  headset = {
    vendorId = "1234";
    productId = "5678";
    serial = "EXAMPLE-SERIAL";
    description = "USB headset";
    tags = [ "audio" "headset" ];
  };

  microphone = {
    vendorId = "1234";
    productId = "9999";
    # No serial: identified by model alone.
    description = "USB microphone";
    tags = [ "audio" "microphone" ];
  };
};
```

`nixusb.devices` is readable at evaluation time whether or not `nixusb.enable` is set. Its primary
consumer is other modules, not udev, so a sibling can read the table to learn which USB devices a
host has and what each is called. Consumers should read it defensively so `nixusb` remains an
optional input:

```nix
let
  devices = config.nixusb.devices or { };
  audio = lib.filterAttrs (_: d: builtins.elem "audio" d.tags) devices;
in ...
```

At runtime the same table is projected onto udev. `ATTRS{}` walks the parent chain, so one rule per
device stamps `NIXUSB_NAME` on the USB device and on every child node it creates (`sound`,
`video4linux`, `tty`, `hidraw`, `block`) without enumerating them:

```
ACTION!="remove", ATTRS{idVendor}=="1234", ATTRS{idProduct}=="5678", ATTRS{serial}=="EXAMPLE-SERIAL", ENV{NIXUSB_NAME}="headset", ENV{NIXUSB_TAGS}="audio:headset", TAG+="nixusb"
```

Optional stable paths can be added per device. The generated symlink keeps the kernel name as the
leaf:

```nix
nixusb.devices.headset.symlinkSubsystems = [ "sound" ];
```

This yields a per-device directory such as:

```
/dev/usb/by-name/headset/controlC1
/dev/usb/by-name/headset/pcmC1D0p
/dev/usb/by-name/headset/pcmC1D0c
```

A directory is used rather than a flat symlink because one USB device routinely creates several
nodes in one subsystem, and a flat link would have them overwrite each other.

## Identity and ambiguity

A device is identified by `vendorId:productId`, optionally narrowed by `serial`. A device with a
serial keeps the same name whichever host and port it is plugged into. A device without a serial
is identified by model alone, which works while exactly one such device exists.

Three conditions fail the build through assertions, regardless of whether `nixusb.enable` is set:

- Two devices declared with the same `vendorId:productId:serial` pair.
- Two serial-less devices declared with the same `vendorId:productId`.
- A device name that does not match `[A-Za-z0-9][A-Za-z0-9_-]*`. The name is written verbatim into
  a udev rule as an environment value and into a symlink path segment.

A malformed inventory is rejected whether or not it is projected onto udev, because the failure it
prevents is two devices non-deterministically claiming each other's name.

## Planes

All planes import the same `modules/options.nix` and `modules/packages.nix`, so the inventory, its
assertions, and the package catalogue are shared. Only the projection and the package backend
differ.

| Host | Module | Projection |
|---|---|---|
| NixOS | `nixosModules.default` | `services.udev.extraRules` |
| Arch / CachyOS (system-manager) | `systemManagerModules.default` | `environment.etc."udev/rules.d/70-nixusb-by-name.rules"` |
| Home Manager | `homeManagerModules.default` | publishes `nixusb.rules` as `programs.nixusb.rules`; installs nixpkgs-only tools into `home.packages` |

Home Manager cannot write `/etc/udev/rules.d`, so its rules are published as data for a host
wrapper to consume and only entries with no Arch package are installed from nixpkgs.

The udev rules are not retroactive on first apply: existing device nodes keep the identity they
were or were not already given. Replug the device, or reload and trigger udev:

```
udevadm control --reload-rules && udevadm trigger --subsystem-match=usb
```

## Package layer

The package layer is independent of `nixusb.enable`, which gates only the udev projection. It is
controlled by `nixusb.tools.<group>.enable`. The catalogue in `lib/catalogue.nix` currently defines
one group, `inspection`, enabled by default, containing `usbutils` (`lsusb`).

Each catalogue entry carries two channel names: an Arch package name (or `null` when Arch has
none) and a nixpkgs attribute name. The two backends use them differently:

- **NixOS** (`modules/install.nix`): installs every selected `nixusb.packageNames` entry from
  nixpkgs into `environment.systemPackages`, and asserts that every selected attribute exists.
- **Arch / system-manager** (`system-manager/default.nix`): publishes `nixusb.archPackages` and
  `nixusb.aurPackages` for the host's own reconciler, and installs from nixpkgs only the entries in
  `nixusb.unavailableOnArch`. An entry with an Arch package is never also installed from nixpkgs,
  so it cannot be shadowed by a second copy on `PATH`.

The published Arch lists are not wired to a reconciler here. A host connects them, for example:

```nix
nixarch.packages.pacman = config.nixusb.archPackages;
nixarch.packages.aur = config.nixusb.aurPackages;
```

## Options

Types are `lib.types` values. `strMatching` is an abbreviation for `lib.types.strMatching`.

### Device inventory (`modules/options.nix`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixusb.enable` | bool | `false` | Write the generated udev rules on the active plane. |
| `nixusb.devices` | attribute set of submodules | `{ }` | USB device inventory keyed by stable name. |
| `nixusb.devices.<name>.vendorId` | `strMatching "[0-9a-f]{4}"` | required | USB vendor ID, four lowercase hex digits. |
| `nixusb.devices.<name>.productId` | `strMatching "[0-9a-f]{4}"` | required | USB product ID, four lowercase hex digits. |
| `nixusb.devices.<name>.serial` | `nullOr (strMatching "[A-Za-z0-9._:-]+")` | `null` | USB serial, or `null` for a device that reports none. |
| `nixusb.devices.<name>.description` | str | the device's attribute name | Human-readable description; documentation only. |
| `nixusb.devices.<name>.tags` | list of `strMatching "[a-z0-9][a-z0-9-]*"` | `[ ]` | Consumer tags exported as colon-separated `NIXUSB_TAGS`. |
| `nixusb.devices.<name>.symlinkSubsystems` | list of `strMatching "[a-z0-9_-]+"` | `[ ]` | Subsystems for which to create paths under `/dev/usb/by-name/<name>/`. |
| `nixusb.devices.<name>.host` | `nullOr str` | `null` | Host the device normally belongs to; documentation only. |
| `nixusb.rules` | lines | generated from the inventory | Generated udev rules; internal and read-only. |

### Package layer (`modules/packages.nix`)

`nixusb.tools` is generated from the groups in `lib/catalogue.nix`. There is one group today,
`inspection`.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixusb.tools.inspection.enable` | bool | `true` | Select the USB inspection tooling (`usbutils`). |
| `nixusb.want` | list of attribute sets | resolved selection | Resolved package entries; internal and read-only. |
| `nixusb.packageNames` | list of str | resolved selection | Selected nixpkgs attribute names; read-only. |
| `nixusb.archPackages` | list of str | resolved selection | Selected pacman package names; read-only. |
| `nixusb.aurPackages` | list of str | resolved selection | Selected AUR package names; read-only. |
| `nixusb.unavailableOnArch` | list of str | resolved selection | Selected entries with no Arch package, named by nixpkgs attribute; read-only. |

## Usage

A minimal NixOS consumer:

```nix
{
  inputs.nixusb.url = "git+https://git.corbet.ch/corbet-nix/nixusb-corbet-ch.git?allRefs=1";

  outputs = { self, nixpkgs, nixusb, ... }: {
    nixosConfigurations."host-a" = nixpkgs.lib.nixosSystem {
      modules = [
        nixusb.nixosModules.default
        ./configuration.nix
      ];
    };
  };
}
```

```nix
# configuration.nix
{ ... }:
{
  nixusb = {
    enable = true;
    devices = {
      headset = {
        vendorId = "1234";
        productId = "5678";
        serial = "EXAMPLE-SERIAL";
        description = "USB headset";
        tags = [ "audio" "headset" ];
      };
    };
  };
}
```

A system-manager host imports `nixusb.systemManagerModules.default` instead. The `nixusb.devices`
block is identical; only the projection differs.

## Detecting devices

`nix run .#detect-devices` reads `/sys/bus/usb/devices` and prints a `nixusb.devices` block to
review and paste into a configuration. It skips entries whose product string contains `root hub`
and entries with no product string. Generated names are derived from the product string and are
guesses that should be reviewed; a device that reports no serial is emitted without a `serial`
field.

## Outputs

The flake exposes these outputs. `apps`, `checks`, and `formatter` are generated for
`x86_64-linux` and `aarch64-linux`:

| Output | Provides |
|---|---|
| `nixosModules.nixusb`, `nixosModules.default` | Inventory, assertions, package layer, and the NixOS udev projection. |
| `systemManagerModules.nixusb`, `systemManagerModules.default` | The same inventory and package layer with the system-manager projection and Arch package backend. |
| `homeManagerModules.nixusb`, `homeManagerModules.default` | The same inventory and package layer with the Home Manager publication described above. |
| `apps.<system>.detect-devices` | `nix run .#detect-devices`: prints a reviewable `nixusb.devices` block for the current machine. |
| `checks.<system>.purity` | Pure evaluation checks, described below. |
| `formatter.<system>` | `nixfmt-rfc-style`. |

There are no `packages` or `lib` outputs.

## Checks and tests

`checks.<system>.purity` is a single derivation produced by `checks/default.nix`. It evaluates the
modules with `lib.evalModules` and collects expectations from five files. If any expectation
fails, evaluation throws with the names of the failures; otherwise it builds a small derivation
that records the number of checks passed. No VM or host action is involved.

| File | Expectations | Verifies |
|---|---|---|
| `checks/udev.nix` | 17 | Rule text for serial and serial-less devices, tag formatting, symlink rendering, the enabled projection on both planes, the disabled projection on NixOS, rejection of ambiguous and duplicate inventories on the NixOS plane, and rejection of unsafe names on both planes. |
| `checks/resolve.nix` | 7 | `lib/resolve.nix` channel partitioning using fixtures with repository, AUR, and nixpkgs-only entries. |
| `checks/policy.nix` | 4 | The real catalogue through `modules/packages.nix`: every entry has a nixpkgs name that exists, default selection yields `usbutils`, and disabling the group yields nothing. |
| `checks/backends.nix` | 9 | The real NixOS and Arch backends: NixOS installs `usbutils`, the package layer is independent of `nixusb.enable`, and the Arch backend publishes `archPackages` while installing nothing from nixpkgs for the current catalogue. |
| `checks/home-manager.nix` | 6 | The Home Manager plane: published rules byte-identical to the NixOS plane's, gated publication with the inventory still readable, the package layer independent of `nixusb.enable` with anti-shadowing, and the shared assertions firing on this plane. |

`nix flake check` evaluates and builds these checks. Continuous integration selects the same work
through `.ci/ccid.toml`: the `verify` job runs the `native` and `list` checks on pushes to `main`,
pull requests, and manual dispatch; the `heavy` job runs the `all-systems` checks on manual
dispatch only. `.ci/run-cached.sh` executes the selected checks through the pinned `ccid` runner.

## Integration with sibling repositories

Flake inputs are `nixpkgs` (nixos-unstable) and `system-manager` (numtide, with its `nixpkgs`
following this repository's). No other `nix*` family repository is an input, and no sibling
repository currently lists `nixusb` as an input.

Within the family, the inventory is intended to be read by other modules as described above, and
the Arch package backend publishes lists for a host to wire to `nixarch`. Those are data contracts
only; there is no flake-level dependency on `nixarch`.

## Licence

Outbound licence is `MIT OR Apache-2.0`. See `LICENSE-MIT` and `LICENSE-APACHE`; every source file carries `SPDX-License-Identifier: MIT OR Apache-2.0`.
