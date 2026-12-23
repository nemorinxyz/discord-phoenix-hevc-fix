# Discord Phoenix HEVC Fix – AMD Radeon Green Screen & Stream Flickering Fix

An open-source, reversible PowerShell workaround for **green flickering, black screens, flashing brightness and corrupted incoming screen shares or webcam feeds in Discord Phoenix on Windows**, tested on an AMD Radeon RX 580 (Polaris). It disables cached H.265 (HEVC) DXVA hardware **decoding capabilities for Phoenix only**, allowing other negotiated codecs such as H.264 (AVC) to remain available. No client mod, driver replacement, registry change, administrator rights, or PC restart is required.

This targets the **viewer-side** issue: other people's streams or cameras appear corrupted on your PC, even when your own outgoing stream looks normal. It is not a general Discord green-screen fix and does not change the encoder used to share your own screen.

> 🤖 AI-assisted project: created with ChatGPT and based on real troubleshooting by [@nemorinxyz](https://github.com/nemorinxyz). See the [AI notice](#ai-notice).
>
> ⚠️ Unofficial, unsupported workaround. A cache edit does not guarantee that Discord will honor it, and compatibility may change with updates. Review the script before running it.

## 📚 Contents

| Section | What's inside |
| --- | --- |
| [Symptoms and evidence](#symptoms-and-evidence) | Who this may help and the observed codec change |
| [Requirements](#requirements) | Supported environment and limitations |
| [Installation](#installation) | Download and run the tool |
| [Usage](#usage) | Automatic detection, status, apply and check |
| [Restore](#restore) | Undo safely and handle updates |
| [How it works](#how-it-works) | The exact cache changes |
| [Troubleshooting](#troubleshooting) | Multiple caches, blocked scripts and persistent artifacts |
| [Safety and terms](#safety-and-terms) | Risks, privacy and limitations |
| [AI notice](#ai-notice) | AI-assisted development disclosure |
| [Contributors](#contributors) | Project owner and AI assistance |

## Symptoms and evidence

Incoming screen shares or cameras may flicker green, alternating between dark and bright frames, or show mostly black frames with colored pixels. Outgoing streams can remain normal. In one real-world troubleshooting session on a Radeon RX 580, updating the graphics driver and lowering the stream resolution did not resolve the corruption.

| | Before | After the workaround |
| --- | --- | --- |
| Incoming codec | H.265 (HEVC) | H.264 (AVC) |
| Decoder | DXVA / D3D11 | Windows Media Foundation (`wmf`) |
| Hardware decoding | Yes | Yes |
| Result | Corrupted/flashing video | Stream displayed normally |

Observed on Windows with an AMD Radeon RX 580 (PCI vendor/device `1002:67df`), AMD Windows driver `31.0.21927.6001`, and Phoenix host build `2.0.101989`. The sanitized observations above are from the manual workaround. On December 23, 2026, the project owner additionally reported that the corrected quick-install PowerShell command completed successfully on their Windows PC. This is single-device validation, not broad compatibility testing. No original user logs, identifiers or personal paths are included.

If a mobile or web participant joining the call makes the corruption disappear, codec negotiation may have changed; the exact cause of that behavior has not been independently established. In the affected RX 580 case, the Phoenix logs identified `dxva h265` as the selected decoder. The workaround was followed by successful playback using H.264.

Related community reports: [Discord Phoenix screensharing corruption (Reddit)](https://www.reddit.com/r/discordapp/comments/1yhujco/discord_phoenixs_screensharing_makes_a_glitched/). That discussion also covers outgoing encoder issues, which this tool is not designed to address.

## Requirements

- Windows with Windows PowerShell 5.1 or later (PowerShell 7 also intended to work).
- Official Discord Phoenix with an existing `hw-caps-v1.json` schema 4 cache; open a stream at least once so the cache is generated.
- Tested hardware family: AMD Polaris device `1002:67df` (specifically an RX 580). Other hardware/builds are unverified.
- Close Discord fully before applying or restoring. No admin privileges are needed.

## Installation

### ⚡ Quick install (PowerShell)

Close Discord completely, including its system tray icon. Open PowerShell as your normal user and paste this command. It downloads the script from a pinned GitHub commit, checks its SHA-256 integrity, and runs the automatic cache detection, backup and fix.

```powershell
$p = Join-Path $env:TEMP 'phoenix-hevc-fix.ps1'; Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/nemorinxyz/discord-phoenix-hevc-fix/97bed6ed7b378b09e76997c4a242599683ea582e/phoenix-hevc-fix.ps1' -OutFile $p -ErrorAction Stop; if ((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne 'D94E76C4926B73E7BB6267C37A52E483474DEE2FBE6CA2184A5F6CE825630084') { throw 'Integrity check failed. Script not executed.' }; Unblock-File -LiteralPath $p -ErrorAction Stop; powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $p -Action Apply
```

If multiple Phoenix caches are found, select the currently used installation from the numbered menu; enter `0` to cancel. Restart Discord normally once the command finishes. No administrator rights or Windows reboot are required.

> 🔒 Review the [pinned PowerShell source](https://github.com/nemorinxyz/discord-phoenix-hevc-fix/blob/97bed6ed7b378b09e76997c4a242599683ea582e/phoenix-hevc-fix.ps1) before running it. The command verifies the exact downloaded version rather than executing whatever happens to be on the latest branch. It unblocks only the verified file and uses a process-scoped execution policy; it does not change system-wide policy. If your organization blocks script execution, respect that policy.

To undo the quick install, close Discord and run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "$env:TEMP\phoenix-hevc-fix.ps1" -Action Restore
```

If the temporary script has been removed, download it again from the pinned source or use the manual installation below, then run `-Action Restore`.

### Manual installation

1. On GitHub, open **Code → Download ZIP**, extract the archive to a folder you can access, and open `phoenix-hevc-fix.ps1` in a text editor to review it.
2. In File Explorer, open the extracted folder, right-click an empty area, then choose **Open in Terminal** (or open PowerShell and use `cd` to navigate there).
3. Run a read-only status check:

   ```powershell
   .\phoenix-hevc-fix.ps1 -Action Status
   ```

4. Close Discord, including its system tray icon. Preview and then apply:

   ```powershell
   .\phoenix-hevc-fix.ps1 -Action Apply -WhatIf
   .\phoenix-hevc-fix.ps1 -Action Apply
   ```

5. Launch Discord normally and watch an incoming stream. You do not need to reboot Windows.

If Windows blocks a downloaded script, review its contents first. See [Troubleshooting](#troubleshooting) for the narrow, temporary execution-policy option.

## Usage

| Command | Behavior |
| --- | --- |
| `-Action Status` | Show detected cache path, cached HEVC state, read-only attribute and backup availability (default). |
| `-Action Check` | Print just `YES` if HEVC decoding is still advertised in the supported cache fields, otherwise `NO`. |
| `-Action Apply` | Validate the schema and GPU, back up the original, edit the decoder fields and mark the cache read-only. |
| `-Action Restore` | Restore exact original bytes and the original read-only state, after verifying the backup key and hash. |
| `-WhatIf` | Preview a write without making changes. |
| `-NoPrompt` | Do not ask for a cache selection; stop if multiple caches exist. Useful for unattended runs. |

The script searches known per-user Discord/Phoenix installation folders under `%LOCALAPPDATA%`. If multiple caches exist, the script prompts you to select one instead of guessing. For unattended use, specify `-CachePath` or `-NoPrompt` (which fails safely on ambiguity):

```powershell
.\phoenix-hevc-fix.ps1 -Action Apply -CachePath "$env:LOCALAPPDATA\Discord\phoenix\hw-caps-v1.json"
```

To check whether H.265 is still advertised in the cache:

```powershell
.\phoenix-hevc-fix.ps1 -Action Check
```

This checks cached capabilities, **not the live decoder**. Runtime logs can independently confirm which decoder the stream uses.

## Restore

Completely close Discord and run:

```powershell
.\phoenix-hevc-fix.ps1 -Action Restore
```

The script keeps an original backup (`hw-caps-v1.json.hevc-fix.bak`) and an integrity metadata file next to the cache. It never silently overwrites a previous backup and refuses to restore across different cache keys. If you already applied a manual edit, the tool cannot reconstruct the pre-edit original; use your own original backup.

Before a Discord or graphics-driver update, restore the original or remove the cache's read-only attribute so Phoenix can probe the new environment normally. If an update changed the cache key, don't restore stale data. Close Discord, allow it to regenerate its cache and retain the old backup separately if needed. Reapply only after verifying that the issue still exists and the new cache format is supported.

## How it works

The workaround changes only the hardware capabilities JSON. It:

- Marks HEVC decode answers as not hardware-supported.
- Removes `H265` from cached decoder codec lists and playback entries.
- Sets `dxva_hevc.main` and `dxva_hevc.main10` to `false`.
- Keeps other codecs and the entire `encoders` object intact.
- Makes the resulting file read-only to reduce the chance of a refresh overwriting it.

A previous attempt removing only the H.265 entry from the codec list failed. Changing the remaining DXVA capability fields, the decode answer and playback entry was followed by a successful H.264/WMF stream in the observed case. This is a working hypothesis; the individual fields were not independently isolated.

The script does not patch executable files, inject code, replace Discord, install a driver, block the probe executable, change ACLs, contact a network service or use Discord authentication data.

## Troubleshooting

- **Cache not found:** Launch Phoenix and watch a stream. The path normally resembles `%LOCALAPPDATA%\Discord\phoenix\hw-caps-v1.json`. The cache may move as Discord changes. Use `-CachePath` if needed.
- **Multiple matches:** Select the current installation from the menu, or pass `-CachePath`. `Check` and `-NoPrompt` require an explicit path when detection is ambiguous. The script won't edit multiple caches automatically.
- **Unsupported schema/GPU:** The script intentionally refuses unrecognized layouts. `-AllowUntestedGpu` opts in to testing another GPU with the same known schema; it does not guarantee compatibility.
- **Script blocked:** After independently reviewing the downloaded code, you can start a temporary PowerShell process with `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned` and unblock just this reviewed script using `Unblock-File .\phoenix-hevc-fix.ps1`. Do not change the machine-wide execution policy. If your organization disallows scripts, respect that policy.
- **Is it my own stream or someone else's?** This workaround is for incoming video decoded on your Windows PC. If your viewers see corruption in your outgoing stream, the problem may instead be with capture or encoding. This tool deliberately leaves those settings alone.
- **Still flickering / no video:** Restore and restart Discord. The official client may select DXVA regardless of cached capabilities. Do not repeatedly lock down directories or patch executables. Report the bug through Discord's official feedback controls.
- **Already manually patched:** Status may report `NO` without a tool backup. Keep your original manual backup; `Apply` will not back up an already-disabled cache as if it were the original.

## Safety and terms

This project is not affiliated with Discord or AMD. It is an experimental cache workaround, not an official supported setting. While it does not use a client mod or modify executable code, Discord's terms and enforcement are outside this project's control; we cannot guarantee account safety or ToS compliance. Review [Discord's Terms of Service](https://discord.com/terms) and prefer official fixes when available.

The read-only attribute can make the capability cache stale; restore before updates. Incoming HEVC functionality may be unavailable, quality or CPU usage may change, and the workaround may stop working. It does not collect, upload or send any data. It requires no network access at runtime.

## AI notice

🤖 This PowerShell implementation, documentation and synthetic test cases were created with assistance from ChatGPT based on a real, manual troubleshooting process. The observed result is user-reported and supported by the codec/decoder log entries. This packaged implementation has not been independently validated on every Windows, GPU or Discord build. Review the source and use at your own discretion. Community reproductions and corrections are welcome; never post raw logs containing account or session identifiers.

## Contributors

- [@nemorinxyz](https://github.com/nemorinxyz) — project owner, original troubleshooting, and real-device validation of the manual workaround.
- **ChatGPT (OpenAI)** — AI-assisted PowerShell implementation, documentation, and synthetic test design.

Licensed under the [MIT License](LICENSE).
