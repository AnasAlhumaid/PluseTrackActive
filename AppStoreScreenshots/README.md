# App Store screenshots

## Run from Xcode (built into the app)

1. In Xcode, choose scheme **PulseTrack Export Screenshots**.
2. Pick any **iPhone Simulator** (e.g. iPhone 16 Pro).
3. Press **Run** (▶).

The app will:
- Load **dummy data** (9,842 steps, filled rings, charts — no Health permission needed)
- Save **3 PNGs** to the simulator’s **Documents/Screenshots/** folder
- Show the folder path on screen and in the **Xcode console**

### Copy PNGs to your Mac

In Xcode console, look for lines like:
`[PulseTrack] Screenshot: /Users/.../Documents/Screenshots/screenshot_01_top.png`

Or: **Window → Devices and Simulators → your simulator → PulseTrack → gear → Download Container…** → open `AppData/Documents/Screenshots/`.

### Build all required iPhone sizes (1242×2688, 1284×2778 + landscape)

```bash
cd ~/Developer/iOS/iOSApps/PulseTrack

# Optional: fresh simulator capture (needs Xcode)
./AppStoreScreenshots/capture_and_build.sh

# Generate 3× Arabic + 3× English at all 4 App Store sizes
python3 AppStoreScreenshots/generate_all_appstore_sizes.py AppStoreScreenshots/app-capture.png
```

Output folder:

`AppStoreScreenshots/All_Sizes/`

| Folder | Size |
|--------|------|
| `ar/6.7_portrait` | **1284 × 2778** |
| `ar/6.5_portrait` | **1242 × 2688** |
| `ar/6.7_landscape` | **2778 × 1284** |
| `ar/6.5_landscape` | **2688 × 1242** |
| `en/...` | Same sizes (English headlines) |

Upload the PNGs to App Store Connect → **iPhone 6.5"** and **6.7"** (portrait and landscape if enabled).

---

## Preview only (no auto-save)

Scheme **PulseTrack Screenshots** → Run → browse the app with dummy data, **Cmd + S** manually.

---

## Edit dummy numbers

`PulseTrack/Services/MockActivityDataService.swift`
