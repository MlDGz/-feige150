#!/usr/bin/env python3
"""Inject the factory Wi-Fi password from CI without committing it to the repository."""
from pathlib import Path
import os

root = Path(__file__).resolve().parents[1]
password = os.environ.get("FEIGE_WIFI_PASSWORD", "")

def swift_string(value: str) -> str:
    escaped = (value.replace("\\", "\\\\")
                    .replace('"', '\\"')
                    .replace("\n", "\\n")
                    .replace("\r", "\\r")
                    .replace("\t", "\\t"))
    return f'"{escaped}"'

target = root / "App" / "FactoryWiFiPreset.swift"
target.write_text(f'''import Foundation

/// Built-in Wi-Fi preset. CI injects the password from a GitHub Secret before generating
/// the Xcode project; the public source repository intentionally contains no password.
enum FactoryWiFiPreset {{
    static let ssid = "kt_ap_00B868"
    static let password = {swift_string(password)}
    static let channel: UInt8 = 36
    static let isOpen = false
}}
''', encoding="utf-8")
