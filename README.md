# Space Lens

Space Lens is a native macOS disk usage explorer written in SwiftUI. Follow storage totals down to individual files, including hidden folders, app support data and caches. Review items in Finder or move eligible items to Trash.

## Build and run

Use a Mac with macOS 14 or later, Xcode or its Command Line Tools, and Swift 5.9 or newer. No third-party packages are required. From the project directory, run

```sh
./build.sh
open "Space Lens.app"
```

The script builds for the current architecture and ad hoc signs the app for local use. You can move the app to Applications. Quit the app before rebuilding. The build is not notarized for distribution.

## Explore storage

- Start with **Scan Mac Data** for the writable startup volume. Use **System Volume** for the root filesystem. Press ⌘O for a specific folder or another disk.
- Select a sidebar location and click **Start Scanning**. App Support, Containers, Group Containers, Developer and Caches are inside your user Library. Adding these totals to Home or Mac Data would count them twice.
- The colored strip shows the eight largest entries as shares of the current folder. Gray includes everything else and folder metadata. Each row’s bar compares its size with the largest item before filtering.
- Double-click a folder to explore it. Use the path menu to jump back or ⌘[ to go up. **Largest files** shows up to 250 regular files with allocated space across the entire scan. The name filter applies to the current list.
- Press ⌘R to refresh. The app also refreshes after moving an item to Trash. It keeps your folder, filter and view when possible. If the folder disappears, it opens the closest remaining parent.

## Access and privacy

Scans run locally. Space Lens reads file metadata and keeps the scan tree in memory. Large scans and in-place refreshes can use substantial memory. The app has no analytics or network service.

Full Disk Access is optional. Click the skipped count to inspect up to 500 paths that were excluded. For broader access, choose **Open Full Disk Access Settings** on Overview, add or enable Space Lens, then quit and reopen it. You may need to repeat this after a rebuild or a change of bundle identifier. Some paths can still be inaccessible.

## Cleanup

Select an item and check the full path in the confirmation dialog. In-app Trash is limited to eligible items inside your home folder. System paths, symbolic links, folders with skipped contents and several sensitive locations are read-only. Use Finder to inspect them.

Moving a folder affects its entire contents. Quit affected apps first. App support folders and containers can hold irreplaceable data. Changes to synced files can propagate to other devices. Space Lens never empties Trash. Use Finder’s **Put Back** to restore an item.

## How sizes are counted

Space Lens sums allocated blocks, including directory metadata. Each scan stays on one device, skips symbolic link targets and counts a hard-linked file at its first encountered name. Scans can change as files are modified. APFS shared blocks, snapshots, purgeable space, other volumes and access restrictions can make totals differ from disk usage. Folder sizes do not reproduce Apple’s categories or predict exactly how much space cleanup will free.

## Development

Run `./test.sh` to exercise the scanner, Trash eligibility checks and refresh behavior. Both test suites create temporary fixtures under `.build` and remove those fixtures when finished. They do not move files to the system Trash.

The build uses the included `Tools/App.icns`. To regenerate it from the drawing code, run these commands from the project directory.

```sh
swift Tools/Icon.swift
iconutil -c icns .build/App.iconset -o Tools/App.icns
```

## License

[MIT](LICENSE) © 2026 worldwalker2000
