"""Check the shared Xcode scheme and target membership without building an app."""
from pathlib import Path
import json
import re
import struct
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
project = root / "Islet.xcodeproj"
pbx = (project / "project.pbxproj").read_text()
ids = re.findall(r"\b([A-F0-9]{24}) = \{isa", pbx)
assert len(ids) == len(set(ids)), "Duplicate Xcode object"
assert set(ids) == set(re.findall(r"\b[A-F0-9]{24}\b", pbx)), "Missing Xcode object"
objects = dict(re.findall(r"([A-F0-9]{24}) = (\{isa = [^\n]+)", pbx))
sources = next(obj for obj in objects.values() if "isa = PBXSourcesBuildPhase;" in obj)
group = next(obj for obj in objects.values() if "path = Sources;" in obj)
for swift in (root / "Sources").glob("*.swift"):
    refs = [key for key, obj in objects.items() if f"path = {swift.name};" in obj]
    assert len(refs) == 1 and refs[0] in group, swift.name
    entries = [key for key, obj in objects.items() if f"fileRef = {refs[0]};" in obj]
    assert len(entries) == 1 and entries[0] in sources, swift.name
for key in re.findall(r"[A-F0-9]{24}", sources):
    ref = re.search(r"fileRef = ([A-F0-9]{24})", objects[key])[1]
    path = re.search(r"path = ([a-zA-Z0-9]+\.swift);", objects[ref])[1]
    assert (root / "Sources" / path).is_file(), path
scheme = ET.parse(project / "xcshareddata/xcschemes/Islet.xcscheme")
for build in scheme.findall(".//BuildableReference"):
    assert "PBXNativeTarget" in objects[build.attrib["BlueprintIdentifier"]]
assert pbx.count("MARKETING_VERSION = 3.0;") == 2
assert pbx.count("CURRENT_PROJECT_VERSION = 300;") == 2
assert pbx.count("PRODUCT_BUNDLE_IDENTIFIER = dev.tobewode.islet;") == 2
assets = root / "Sources/Assets.xcassets"
for path in assets.rglob("Contents.json"):
    for image in json.loads(path.read_text()).get("images", []):
        if "filename" in image:
            assert (path.parent / image["filename"]).is_file()
icon = (assets / "AppIcon.appiconset/AppIcon.png").read_bytes()
assert struct.unpack(">II", icon[16:24]) == (1024, 1024)
print("Verified Xcode target membership, shared scheme, version, bundle ID and image assets")
