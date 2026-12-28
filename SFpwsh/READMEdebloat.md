# @CoNNeC SFautomate @CoNNeC – Windows debloat Tool v1.0

Removes selected apps for the current user and disables selected Windows services and optional features on Windows 11.

> **Status:** checked by static analysis only. The script has not been run yet, not even as a dry-run. Test it in a VM with a snapshot first.

| File | Purpose |
|---|---|
| `SFautomate.ps1` | The tool |
| `SFautomate.config.psd1` | Target lists: **edit this file to add or remove items** |
| `tests/Test-Static.ps1` | Safety check that reads the tool without running it |

## First run in the VM

1. Take a VM snapshot. The tool has no rollback.
2. Copy the folder to a place you can write to; the log is saved next to the script.
3. Open **Windows PowerShell** (not PowerShell 7) as administrator, from the account you want to clean up.
4. Preview:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\SFautomate.ps1 -WhatIf
   ```

5. Read the overview and the log, then run it for real:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\SFautomate.ps1
   ```

6. Run it a second time. Everything changed before should now show as SKIPPED.

Add `-Module Applications`, `-Module Services` or `-Module Features` to run one part. Add `-Confirm` to be asked before each change.

## Administrator rights

| Module | Not elevated | Elevated |
|---|---|---|
| Applications | works | works, if elevated with the **same** account |
| Services, Features | every item SKIPPED, also in a dry-run | works |

If PowerShell was elevated with a different account, "current user" would be the wrong person. The tool detects this and skips all apps. In that case, run `-Module Applications` in a normal window, and the other two in the elevated one.

## Side effects to know about

- **Smart Card:** smart card readers and smart card sign-in stop working. There is no automatic check for this.
- **Remote Access Connection Manager:** Windows VPN stops working. Skipped if a Windows VPN profile exists.
- **Netlogon:** needed for domain sign-in. Skipped on domain-joined computers.
- **Delivery Optimization:** can affect Store and Windows Update downloads. Windows may refuse the change even for administrators; the tool then reports FAILED and does not try to bypass it.
- **Parental Controls:** Family Safety limits are no longer enforced.
- **Xbox Game Bar:** games may show a popup asking for an app to open an `ms-gamingoverlay` link.
- **Media Features:** also turns off Windows Media Player Legacy.
- Windows updates can bring back apps, services or features.

## Undoing changes by hand

The log's `PreviousState` column shows the original state.

- **App:** reinstall from Microsoft Store.
- **Service:** set the old start type in `services.msc`.
- **Feature:** turn it on again in "Turn Windows features on or off".

## Log and exit codes

Each run writes `SFautomate_<date>_<time>_<pid>.csv`, also in a dry-run. It contains the Windows user name and a list of installed desktop programs, so check it before sharing.

`0` = no failures, `1` = at least one item failed, `2` = stopped early. Skipped items do not count as failures.

## Differences from the specification

- **Features:** the text says five, the table lists six. All six are included; set one to `Action = 'Review'` to leave it out.
- **`MSRDC`:** the internal Windows name is `MSRDC-Infrastructure`. Both are accepted.
- **Teams:** the two package names are two entries, so the overview counts 13 apps rather than 12.
- **Publisher check:** apps must also match the expected publisher ID.
- **Services in use:** a service that another running service depends on is skipped, not force-stopped.

## After editing

Run the static check. It is safe on any computer:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-Static.ps1
```
