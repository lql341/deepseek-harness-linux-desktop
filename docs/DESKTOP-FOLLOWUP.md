English | [中文](DESKTOP-FOLLOWUP.zh-CN.md)

# Desktop platform follow-up

Reviewed against upstream `dsh-v0.2.2-rc.5` on 2026-11-29. This is an implementation and evidence inventory, not a claim of complete platform parity.

## Stable baseline and published package

[rc.2 to rc.5](https://github.com/deepseek-ai/deepseek-harness/compare/dsh-v0.2.1-rc.2...dsh-v0.2.1-rc.5) contains 19 commits; the desktop directory changes only its package version. Shared client improvements arrive with rc.5, but that does not establish newer native-shell capabilities.

`v0.2.1-rc.5-linux.2` is the first release built from the full series and the first signed one; `v0.2.1-rc.5-linux.1` precedes patches 0007 to 0011. Source, CI candidate and release status must be checked separately.

## Base migration to dsh-v0.2.2-rc.5

The pinned base moved from `dsh-v0.2.2-rc.1` to `dsh-v0.2.2-rc.5`, 1587 upstream commits later; `apps/desktop` alone changes 171 files, 77 of them non-merge commits under `src/` and `scripts/`. The newer base renames the installer channel from `latest` to `stable` and moves the updater HTTP executor under `src/updates/electron-updater/`, so patch 0001 now merges both instead of replacing them.

The series re-applies to that base as six patches (0001 to 0006) and produces patched tree `d7fa60c215aa07bec6a5baf09cd0f248eebe2849`; `git apply --3way` of the whole series on the pinned tag reproduces it locally.

The rc.2→rc.5 line is largely shared code plus three desktop-shell areas a Linux build must stay aligned with: a Host-driven startup appearance (the theme now comes from Host settings instead of a local cache), a settings-file reload and channel model that also drives the mandatory policy check after a switch, and staged release rollout plus website-installer publication in the packaging scripts. The Linux port keeps its own release feed and does not adopt the macOS/Windows publication path.

The newer base already ships what three earlier patches carried as backports, so they are gone: the plugin operation history (previously patch 0009), the recovery menus and update views (previously patch 0007), and the update-presentation split. What remains is Linux-specific work: the port itself, the update gates, the SCNet setup actions, the settings-owned update and SCNet actions, and the signed release trust path, plus one packaging fix: the newer base keeps `lib/operation-report-worker.js` inside `app.asar`, and a native Worker thread needs the physical file, so patch 0006 unpacks it and rewrites the entry path.

Local evidence for this series, recorded before any publish run on 2026-11-29: full `pnpm run typecheck` passes all five gates; `vitest run apps/desktop packages/client/ui-settings-general` reports 2438 passing tests with one failure, `prepare-runtime-patches`, which only times out when the host is busy and passes alone in the same tree; `pnpm --dir apps/desktop run check:package` resolves `linux-x64 0.2.2-rc.5`; the deb builds as `deepseek-harness-0.2.2-rc.5-linux-amd64.deb` at 295935468 bytes with `dsh-scnet@0.6.18`, SHA256 `432ace62135d9892f6fb3569dd4368112c605491f2a5b62c360be2f28d928523`, with the Linux dependency set, `tray.png`, the unpacked `lib/operation-report-worker.js` and `landlock-run`, and the `dsh://` desktop entry. On that deb, `ci/scnet-release-audit.mjs` passes on all six checks without an explicit version argument, because it now reads the bundle version from the packaged runtime (56 bundle files match the signed descriptor), `ci/desktop-operation-audit.mjs` runs the packaged manager, diagnostic parser and physical Worker successfully, the packaged Electron in Node mode reports Electron 44.7.0 and Node 24.21.0, and the packaged manifest names `com.deepseek.harness`, channel `nightly` and the upstream homepage. A publish run for the next tag is the gate that turns this evidence into a release.

## Implemented in the published series

| Patch | Capability | Validation |
| --- | --- | --- |
| 0007 | Localized visible DevTools menu, native shortcuts/F12, preserved Linux Show Window/quit and SCNet actions | Menu tests cover Linux/macOS/Windows and English/Chinese |
| 0007 | Retrieve crash reports; pending/failed/saved states, delayed writes, visible reveal failure and retained path | Retrieval does not stop tasks or restart; focused recovery tests |
| 0007 | Isolated owner-attached update views, no independent native activation, caption/native-frame/fullscreen handling, input/lifetime cleanup, cancellation and mandatory-view recovery | Focused lifecycle/navigation tests plus Linux main/keyboard/updater/SCNet integration |
| 0008 | Repair Configure SCNet's external-Python ASAR path; unpack the whole Bundle, preserve terminal output and reject spawn failure | Source tests and package audit require physical file hashes and external Python help execution |
| 0009 | Correlated management events, validated Host IPC, a bounded local journal across Host restarts, and an isolated diagnostic-report Worker | Full verification in [run 41293513453](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41293513453): 19 suites and 475 tests, typecheck, deb build, SCNet audit and installed Xvfb session |
| 0010 | Linux menu actions: Check for Updates uses the Git-release package path and asks before installing, and Manage dsh Command is shown on Linux | Full verification in [run 41300916542](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41300916542): 19 suites and 478 tests, typecheck, deb build and installed Xvfb session |
| 0011 | Release trust chain: Ed25519-signed `SHA256SUMS` verified before a privileged install; `desktop-policy.json` support floor; Linux badge and urgent notification; Linux leaves fullscreen before hiding | Full verification in [run 41309525902](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41309525902): 19 suites and 486 tests, typecheck, deb build and installed Xvfb session |

Patch 0007 passed 254 tests across eight suites, full typecheck, build, deb audit and installed Xvfb session in [run 41273560891](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41273560891). Merged main passed [run 41274912984](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41274912984). Patch 0008 then passed 268 tests across ten suites, full typecheck, deb build, physical SCNet payload and external Python acceptance, and the installed session in [run 41278271808](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41278271808). The 26-page bilingual documentation check and eleven guard tests passed [run 41278271805](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41278271805). PR #6 merged as `c23d3cb6c849307d6eaaa2640016ec9b26436c8c`. Patch 0009 then passed 475 tests across 19 suites, full typecheck, deb build and the installed Xvfb session in [run 41293513453](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41293513453), and merged as `c4605797d7cdc3b4bdda31c098210b8e26134ec0`. Patch 0010 then passed 478 tests across 19 suites, full typecheck, deb build and the installed Xvfb session in [run 41300916542](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41300916542), and merged as `66ce96ebc7601c80b48be6b63b9e2f069c135a36`. Patch 0011 then passed 486 tests across 19 suites, full typecheck, deb build and the installed Xvfb session in [run 41309525902](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41309525902) and merged as `32a509c`. `v0.2.1-rc.5-linux.2` was published from that merge in [run 41311729795](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41311729795); its downloaded bytes verify against the pinned key with `node ci/verify-release-signature.mjs`.

The published bytes then passed the manual acceptance suite in [run 41317916316](https://github.com/lql341/deepseek-harness-linux-desktop/actions/runs/41317916316): signed-manifest download and installed session, upgrade from `v0.2.1-rc.5-linux.1` with the AppArmor-hardened launch, the headless Wayland smoke, Debian 13 installation, and a candidate upgrade with profile migration. Real focus, dragging, tray, notification and HiDPI checks remain a real-desktop pass with `ci/real-desktop-acceptance.sh`.

History is local and bounded to two 256 KiB segments; report collection reads at most 64 KiB/100 records and appends at most 64 KiB after the independent basic report has been saved. Raw install specifications, credentials and package-manager output are excluded. Omission counters and a completion marker describe partial collection; absent records do not prove that no operation occurred.

## Remaining work

| Capability | Dependency and exit gate |
| --- | --- |
| CUA installation and permissions | The [macOS provider](https://github.com/deepseek-ai/deepseek-harness/tree/ce7073d51254c26cd63b22a60835b8f948deb447/packages/experimental/cua-macos) uses macOS APIs; Linux needs a native control/permission implementation and separate X11/Wayland approval, refusal, retry and revocation tests |
| New file actions and dragging | Development file-actions/file-drag modules require shared file-action, drag and Host resource APIs absent from rc.5; backport provider, consumer and lifecycle together, including trusted-window IPC and temporary-file cleanup |
| Real desktop acceptance | Run `ci/real-desktop-acceptance.sh` on actual X11/Wayland sessions; it records focus, caption dragging/resizing, tray, notifications, CLI, deep links, setup and update confirmation |

Linux PolicyKit installation and SCNet integrations must remain covered during future backports. macOS Dock/traffic lights, Windows installers and Linux compositor/keyring APIs have distinct implementations. Do not replace missing platform evidence with typecheck or a copied menu item.

## References

- [Pinned base](../ci/upstream-base-tag)
- [Linux workflow](../.github/workflows/linux-desktop-verify.yml)
- [Publish workflow](../.github/workflows/publish-linux-desktop.yml)
- [Linux guide](../LINUX-DESKTOP.md)
- [Desktop platform parity](DESKTOP-PARITY.md)
- [dsh-superagent add-on decision](roadmap/ADR-0002-dsh-superagent-bundle.md)
