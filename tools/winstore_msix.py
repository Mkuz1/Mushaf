"""Lays out the Microsoft Store (MSIX) package of the Windows app, ready for `makeappx pack`.

Copies the Flutter release folder, writes AppxManifest.xml (identity reserved in Partner Center:
MKOUSSA.MushafMadinahQuran, Store ID 9P88QHDM88C8) and the tile images, made from the app icon.
The Store signs the package, so no certificate is needed.

    python tools/winstore_msix.py <flutter Release dir> <version x.y.z> <layout dir>
"""
import os
import shutil
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICON = os.path.join(ROOT, "flutter_app", "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset", "icon-1024.png")

IDENTITY = "MKOUSSA.MushafMadinahQuran"
PUBLISHER = "CN=2831AD8F-4C5D-4819-B3C6-C0668A097CEA"
PUBLISHER_NAME = "MKOUSSA"
STORE_NAME = "Mushaf — Madinah Quran"   # must match the name reserved in Partner Center

# name: (width, height, share of the tile's height the icon fills)
TILES = {
    "StoreLogo": (50, 50, 1.0),
    "Square44x44Logo": (44, 44, 1.0),
    "SmallTile": (71, 71, 1.0),
    "Square150x150Logo": (150, 150, 1.0),
    "Wide310x150Logo": (310, 150, 1.0),
    "LargeTile": (310, 310, 1.0),
}

MANIFEST = """<?xml version="1.0" encoding="utf-8"?>
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
         xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10"
         xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities"
         IgnorableNamespaces="uap rescap">
  <Identity Name="{identity}" Publisher="{publisher}" Version="{version}.0" ProcessorArchitecture="x64"/>
  <Properties>
    <DisplayName>{store_name}</DisplayName>
    <PublisherDisplayName>{publisher_name}</PublisherDisplayName>
    <Logo>Assets\\StoreLogo.png</Logo>
  </Properties>
  <Dependencies>
    <TargetDeviceFamily Name="Windows.Desktop" MinVersion="10.0.17763.0" MaxVersionTested="10.0.26100.0"/>
  </Dependencies>
  <Resources>
    <Resource Language="en-US"/>
    <Resource Language="ar-SA"/>
    <Resource Language="fr-FR"/>
  </Resources>
  <Applications>
    <Application Id="Mushaf" Executable="Mushaf.exe" EntryPoint="Windows.FullTrustApplication">
      <uap:VisualElements DisplayName="Mushaf" Description="The Madinah Mushaf with recitation, translation and tafsir"
                          BackgroundColor="#03241D"
                          Square150x150Logo="Assets\\Square150x150Logo.png" Square44x44Logo="Assets\\Square44x44Logo.png">
        <uap:DefaultTile Wide310x150Logo="Assets\\Wide310x150Logo.png" Square71x71Logo="Assets\\SmallTile.png"
                         Square310x310Logo="Assets\\LargeTile.png"/>
      </uap:VisualElements>
    </Application>
  </Applications>
  <Capabilities>
    <Capability Name="internetClient"/>
    <rescap:Capability Name="runFullTrust"/>
  </Capabilities>
</Package>
"""


def main(release, version, layout):
    if os.path.exists(layout):
        shutil.rmtree(layout)
    shutil.copytree(release, layout)
    assets = os.path.join(layout, "Assets")
    os.makedirs(assets, exist_ok=True)
    icon = Image.open(ICON).convert("RGBA")
    back = icon.getpixel((4, 4))
    for name, (w, h, share) in TILES.items():
        s = int(min(w, h) * share)
        tile = Image.new("RGBA", (w, h), back)
        tile.alpha_composite(icon.resize((s, s), Image.LANCZOS), ((w - s) // 2, (h - s) // 2))
        tile.save(os.path.join(assets, f"{name}.png"))
    with open(os.path.join(layout, "AppxManifest.xml"), "w", encoding="utf-8") as f:
        f.write(MANIFEST.format(identity=IDENTITY, publisher=PUBLISHER, version=version,
                                store_name=STORE_NAME, publisher_name=PUBLISHER_NAME))
    print("MSIX layout ready in", layout)


if __name__ == "__main__":
    main(*sys.argv[1:4])
