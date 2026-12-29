<p align="center">
  <a href="README.zh-CN.md">中文</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="icon/PNG/RouteKitDark.png">
    <img src="icon/PNG/RouteKitLight.png" width="96" alt="RouteKit">
  </picture>
</p>

<h1 align="center">RouteKit</h1>

<p align="center">
  <strong>Manage persistent static routes on macOS.</strong><br>
  A lightweight native tool for dual-NIC, docks, and multi-network setups.
</p>

<p align="center">
  <a href="https://github.com/muzhix/RouteKit/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/muzhix/RouteKit/ci.yml?branch=main&style=flat-square&label=ci"></a>
  &nbsp;
  <a href="https://github.com/muzhix/RouteKit/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/muzhix/RouteKit?style=flat-square&color=C9842A&label=release"></a>
  &nbsp;
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/github/license/muzhix/RouteKit?style=flat-square&color=5C6B7A"></a>
  &nbsp;
  <img alt="Platform" src="https://img.shields.io/badge/platform-macOS%2014%2B-3E4C59?style=flat-square">
  &nbsp;
  <img alt="Swift 6" src="https://img.shields.io/badge/swift-6-C9842A?style=flat-square&logo=swift&logoColor=white">
</p>

<p align="center">
  <img src="docs/demo.gif" width="960" alt="RouteKit tour: static routes, kernel routing table, network interfaces, and route diagnostics.">
</p>

RouteKit is a native macOS app for people who keep more than one network path online: Wi-Fi plus a dock, office Ethernet, or another USB adapter. It treats the macOS network configuration as the source of truth for persistent static routes, then adds naming, grouping, staged writes, snapshots, and egress lookup on top.

Read-only views run without administrator approval. A system write happens after you stage changes and click Apply. RouteKit then re-reads the affected services, stops if the system state drifted, saves a per-service snapshot, and asks for one native authorization. After you quit or uninstall the app, routes already written to macOS stay in place.

The interface defaults to English and can be switched to Simplified Chinese in Settings. RouteKit runs as a local app and asks for authorization only when a write needs it.

## What it does

- Discovers network services and interfaces, including the current default egress.
- Lists persistent static routes already stored by macOS, and lets you name, group, enable, disable, or edit them.
- Stages system-affecting edits in a pending change set, then applies them in one authorization.
- Shows the kernel routing table as a read-only view, with search and origin filters.
- Looks up the egress for an IPv4 address or a domain, including multi-address switching and proxy Fake-IP hints in `198.18.0.0/15`.
- Keeps per-service snapshots so a write or rollback can be undone.

V1 manages IPv4 persistent static routes. Temporary `route add/delete` entries, IPv6 static routes, and dynamic DNS routes are out of scope.

## Install

macOS 14 or later. Apple Silicon and Intel are both supported.

Download `RouteKit-*.dmg` from [Releases](https://github.com/muzhix/RouteKit/releases), open it, and drag RouteKit into Applications.

You can also build a local installer from this repository:

```bash
git clone https://github.com/muzhix/RouteKit.git
cd RouteKit
./scripts/package-app.sh --release
open dist/RouteKit-0.2.3.dmg
```

`package-app.sh` needs the Xcode Command Line Tools (`swift`, `plutil`, `codesign`). A full Xcode install is optional. The default package is ad-hoc signed. If Gatekeeper blocks the first launch, right-click the app in Finder and choose Open, or run:

```bash
xattr -dr com.apple.quarantine dist/RouteKit.app
open dist/RouteKit.app
```

See [docs/local-package-and-test.md](docs/local-package-and-test.md) for Debug packages, universal binaries, and optional Developer ID notarization.

## Quick start

```bash
./scripts/package-app.sh --release
open dist/RouteKit-0.2.3.dmg
```

Then:

1. Open **静态路由**. Existing persistent routes from macOS appear as read-only discovered entries until you edit or disable them.
2. Open **网络接口** and confirm the service that should own the route, for example a dock.
3. Click **新增路由**, enter the destination network, confirm the prefilled gateway, and save it to the pending change set.
4. Review the pending changes, then click **应用变更**. macOS asks for administrator approval once.
5. Open **路由诊断**, enter an IPv4 address or domain, and look up the egress service, interface, and next hop.

Viewing, searching, diagnostics, and edits to names or notes stay on the unprivileged path.

## Features

| Area | What you can do |
| --- | --- |
| Static routes | Add, edit, enable, disable, delete, batch-replace a gateway, import or export JSON |
| Reconciliation | See active, waiting for interface, disabled, discovered, drifted, and orphaned states |
| Safe apply | Preflight re-read, drift stop, per-service snapshot, one authorization, read-after-write check |
| Kernel table | Read-only live IPv4 routes, search, origin and interface filters |
| Diagnostics | IPv4 or domain lookup, multi-address switch, Fake-IP warning, bounded ICMP probe |
| Snapshots | Roll a single network service back to a previous persistent-route set |

A pending change set lives in the current session. If you close the window with unapplied system changes, RouteKit asks whether to apply, discard, or cancel.

## Safety

- The kernel routing table stays read-only, including the default route, connected routes, and VPN/TUN routes.
- Parser failures stop the write. A failed read stops the apply before any overwrite.
- Apply re-reads every affected service before the password prompt. Any external drift stops the write and shows the difference.
- Each write stores an immutable snapshot for that network service. Rollback writes a new snapshot first, so the rollback itself can be undone.
- Administrator approval uses the native macOS dialog, with on-demand authorization for each write.

## Development

```bash
./scripts/check.sh
./scripts/dev-run.sh --stub
```

`check.sh` is the local and CI gate. `--stub` launches a Debug build with fixture data in a temporary directory. Details are in [docs/local-package-and-test.md](docs/local-package-and-test.md). Product rules live in [blueprint.md](blueprint.md).

## License

[MIT](LICENSE)
