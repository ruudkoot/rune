#!/usr/bin/env python3
"""Generate a clean Windows Sandbox (.wsb) manifest for isolated OOXML validation.

Maps input corpora read-only and disables networking so untrusted or fuzzed
OOXML/CFB files never touch the host filesystem or network.
"""
import argparse
import os
import xml.etree.ElementTree as ET


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--input-win-dir", required=True, help="Windows path mapped read-only into sandbox")
    ap.add_argument("--output-win-dir", required=True, help="Windows path mapped writable for verdict logs")
    ap.add_argument("--command", default="powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\\ooxml-in\\run_in_sandbox.ps1")
    ap.add_argument("--out-wsb", required=True, help="Output .wsb file path")
    args = ap.parse_args()

    cfg = ET.Element("Configuration")
    ET.SubElement(cfg, "VGpu").text = "Disable"
    ET.SubElement(cfg, "Networking").text = "Disable"
    ET.SubElement(cfg, "AudioInput").text = "Disable"
    ET.SubElement(cfg, "VideoInput").text = "Disable"
    ET.SubElement(cfg, "ClipboardRedirection").text = "Disable"
    ET.SubElement(cfg, "PrinterRedirection").text = "Disable"

    mfs = ET.SubElement(cfg, "MappedFolders")
    mf_in = ET.SubElement(mfs, "MappedFolder")
    ET.SubElement(mf_in, "HostFolder").text = args.input_win_dir
    ET.SubElement(mf_in, "SandboxFolder").text = "C:\\ooxml-in"
    ET.SubElement(mf_in, "ReadOnly").text = "true"

    mf_out = ET.SubElement(mfs, "MappedFolder")
    ET.SubElement(mf_out, "HostFolder").text = args.output_win_dir
    ET.SubElement(mf_out, "SandboxFolder").text = "C:\\ooxml-out"
    ET.SubElement(mf_out, "ReadOnly").text = "false"

    lc = ET.SubElement(cfg, "LogonCommand")
    ET.SubElement(lc, "Command").text = args.command

    os.makedirs(os.path.dirname(os.path.abspath(args.out_wsb)), exist_ok=True)
    ET.ElementTree(cfg).write(args.out_wsb, encoding="utf-8", xml_declaration=False)
    print(f"Wrote Windows Sandbox manifest: {args.out_wsb}")


if __name__ == "__main__":
    main()
