# Win10/11 Preinstall Tool

**Publisher: ListSnap (listsnap.ai)** - a free tool. The GitHub repo is the download mirror. — pre-install Windows 10 or 11 to a USB drive, drop it in a laptop, done

**Set up Windows 10 or 11 on a bare drive without sitting through Setup.** Works with both Windows 10 and Windows 11 ISOs — the tool detects which one you picked (the hardware-check bypass is applied for Windows 11 only; Windows 10 does not need it).
Connect any hard drive or SSD over USB, pick your ISO, pick the edition, pick the drive — the tool partitions it (GPT/UEFI), applies the Windows 11 image, writes the boot files, and pre-answers the entire first-boot setup. Fit the drive into the laptop, power on, and it lands on the desktop by itself, signed in and ready.

Made for refurbishers, repair shops, IT techs and anyone who rebuilds PCs in batches.

## Why use it
- **No USB-boot babysitting** — no installer screens, no clicking through region / keyboard / privacy pages
- **Works on older laptops** — built-in bypass for the TPM 2.0, Secure Boot, CPU and RAM checks
- **No Microsoft account** — creates a local administrator automatically (user `ABC`, **no password** — set one later in Settings if you want one)
- **Safe by design** — the tool only accepts USB-attached drives and asks for explicit confirmation before erasing; your internal drives are never listed
- **Carry your tools with it** — drop .exe / .msi installers into the included `Installers` folder and they arrive in `C:\Installers` on the new system
- **Two modes in one app** — pre-install to a USB-attached drive, OR make a bootable install USB stick (boots the target PC and installs unattended onto its Disk 0)
- **Simple window app** — pick a mode, an ISO, an edition and a drive; a detailed step-by-step guide is included

## How it works
1. Double-click `Start-App.bat` (administrator), pick your Windows 11 ISO
2. Pick the edition (Home / Pro — read straight from your ISO) and the target USB drive
3. Click **Start Pre-install**, wait for DONE, fit the drive into the laptop, power on

First boot finishes on its own: region (Canada), keyboard, privacy and account screens are all answered, and the machine lands on the desktop logged in as ABC.

## Requirements
- A working Windows 10/11 PC to run the tool
- Your own Windows 11 ISO (free to download from Microsoft — this tool does **not** include Windows and does not include a product key; activate with the machine's own licence)
- Target drive 64 GB or larger, in a USB enclosure or on a USB adapter
- Target laptop with UEFI boot and SATA mode set to AHCI

## Honest note about the free version
This tool is free, supported by two optional extras from the same team: desktop shortcuts and a one-time welcome page for **AnglerPlan.com** (fishing spots & bite forecasts) and **ListSnap.ai** (AI eBay listing tool). They are **on by default and can be switched off with one untick in the app** — with the box unticked, the install is 100% clean. The shortcuts and welcome page can also be deleted after setup; nothing depends on them.

## Notes
- One pre-installed drive completes its first boot in one machine only; re-run the tool for the next machine.
- Always eject the drive safely and never boot it on the PC that prepared it.
- Tested at file level; we recommend a first trial on one laptop before batch use.

---

*Win11 Preinstall Tool is an independent utility and is not affiliated with Microsoft. Windows is a trademark of the Microsoft group of companies.*
