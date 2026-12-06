#!/usr/bin/env python3
"""Download the selected CC0 medieval tent into the game camp asset folder."""

from pathlib import Path
from urllib.request import Request, urlopen

URL = "https://grab3d.com/dl/medieval-tent/medieval-tent.glb"
DESTINATION = Path(__file__).resolve().parents[1] / "art/environment/camp/medieval_tent.glb"


def main() -> int:
    request = Request(URL, headers={"User-Agent": "SilverhartSaga3D-AssetImporter/1.0"})
    with urlopen(request, timeout=60) as response:
        data = response.read()
    if len(data) < 1024 or data[:4] != b"glTF":
        raise RuntimeError("Downloaded file is not a valid binary glTF (GLB).")
    DESTINATION.parent.mkdir(parents=True, exist_ok=True)
    DESTINATION.write_bytes(data)
    print(f"Installed CC0 medieval tent: {DESTINATION} ({len(data):,} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
