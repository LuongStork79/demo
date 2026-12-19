#!/usr/bin/env python3
"""Add/remove a private diagnostic screen in a local source checkout.

The tool never invokes device services or sends changes to an upstream repository.
It intentionally does not touch app limits, entitlements, or signing.
"""
import argparse
from pathlib import Path
import sys

START = "// BEGIN SSResearchCapabilityProbe (local demo)\n"
END = "// END SSResearchCapabilityProbe (local demo)\n"
TARGETS = {
    "sidestore": (
        "SideStore/Views/Settings/Advanced/UserCustomizations/UserCustomizationsView.swift",
        "                // Section 0: APPEARANCE & THEMES\n",
        '''                // BEGIN SSResearchCapabilityProbe navigation
                NavigationLink(destination: SSResearchCapabilityProbeView()) {
                    SwiftUI.Label("App Limit Lab", systemImage: "checkmark.shield")
                        .foregroundColor(.primary)
                        .padding(16)
                }
                // END SSResearchCapabilityProbe navigation

''',
    ),
    "erosion": (
        "Erosion/ContentView.swift",
        "            List {\n",
        '''                // BEGIN SSResearchCapabilityProbe navigation
                Section {
                    NavigationLink(destination: SSResearchCapabilityProbeView()) {
                        SwiftUI.Label("App Limit Lab", systemImage: "checkmark.shield")
                    }
                }
                // END SSResearchCapabilityProbe navigation

''',
    ),
}


def transform(text, target, source, remove=False):
    _, anchor, navigation = TARGETS[target]
    has_source = START in text or END in text
    has_nav = "// BEGIN SSResearchCapabilityProbe navigation" in text
    block = "\n" + START + source.rstrip() + "\n" + END
    if remove:
        if not has_source and not has_nav:
            return text
        if text.count(block) != 1 or text.count(navigation) != 1:
            raise ValueError("Demo markers differ; refusing to remove unknown content.")
        return text.replace(block, "", 1).replace(navigation, "", 1)
    if has_source or has_nav:
        if text.count(block) == 1 and text.count(navigation) == 1:
            return text
        raise ValueError("A partial or altered demo already exists; refusing to overwrite.")
    if text.count(anchor) != 1:
        raise ValueError("Unsupported source layout; no files changed.")
    if target == "sidestore":
        updated = text.replace(anchor, navigation + anchor, 1)
    else:
        updated = text.replace(anchor, anchor + navigation, 1)
    return updated + block


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=TARGETS)
    parser.add_argument("checkout", type=Path)
    parser.add_argument("--remove", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    file = args.checkout / TARGETS[args.target][0]
    try:
        original = file.read_bytes()
        text = original.decode("utf-8")
        source = (Path(__file__).parent / "CapabilityProbe.swift").read_text(encoding="utf-8")
        updated = transform(text, args.target, source, args.remove)
        if updated == text:
            print("No change needed.")
        elif args.dry_run:
            print(f"Dry run OK: {file}")
        else:
            file.write_bytes(updated.encode("utf-8"))
            print(f"Updated: {file}")
    except (OSError, UnicodeError, ValueError) as error:
        print(f"ABORT: {error}", file=sys.stderr)
        return 1
    return 0

if __name__ == "__main__":
    sys.exit(main())
