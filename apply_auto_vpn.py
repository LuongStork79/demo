#!/usr/bin/env python3
"""Private, reproducible source overlay for pinned nvbik SideStore."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent
def patch(root):
    paths = {
        "ui": root / "SideStore/Views/Settings/Advanced/UserCustomizations/UserCustomizationsView.swift",
        "scene": root / "AltStore/SceneDelegate.swift",
        "apps": root / "AltStore/My Apps/MyAppsViewController.swift",
        "delegate": root / "AltStore/AppDelegate.swift",
    }
    files = {k: p.read_text() for k, p in paths.items()}
    def insert(key, anchor, replacement):
        if files[key].count(anchor) != 1:
            raise ValueError(f"Unsupported source layout: {paths[key]}: {anchor!r}")
        files[key] = files[key].replace(anchor, replacement, 1)
    marker = "                // Section 0: APPEARANCE & THEMES\n"
    insert("ui", marker, '''                #if !os(tvOS)
                NavigationLink(destination: SSAutoVPNRefreshView()) {
                    SwiftUI.Label("Auto VPN Refresh", systemImage: "arrow.triangle.2.circlepath")
                        .foregroundColor(.white)
                        .padding(16)
                }
                #endif
''' + marker)
    files["ui"] += "\n" + (ROOT / "AutoVPNRefresh.swift").read_text()
    anchor = '        debugLog("[SceneDelegate] sceneDidBecomeActive() invoked")\n'
    insert("scene", anchor, anchor + '''        #if !os(tvOS)
        SSAutoVPNRefresh.shared.foregroundDidActivate()
        #endif
''')
    anchor = '''    @IBAction func refreshAllApps(_ sender: UIBarButtonItem)
    {
'''
    insert("apps", anchor, anchor + '''        #if !os(tvOS)
        if SSAutoVPNRefresh.shared.enabled {
            Task { @MainActor in await SSAutoVPNRefresh.shared.run(automatic: false) }
            return
        }
        #endif
''')
    anchor = "        _ = try? AppManager.shared.backgroundRefresh(installedApps, completionHandler: refreshAppsCompletionHandler)\n"
    insert("delegate", anchor, "        _ = try? AppManager.shared.backgroundRefresh(installedApps, presentsNotifications: true, completionHandler: refreshAppsCompletionHandler)\n")
    for k, p in paths.items():
        p.write_text(files[k])
        print(f"Patched {p}")

if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: apply_auto_vpn.py SIDESTORE_CHECKOUT")
    patch(Path(sys.argv[1]))
