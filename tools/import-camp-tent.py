#!/usr/bin/env python3
"""Download the CC BY 4.0 Canvas Ridge Tent for the camp presentation."""

from pathlib import Path
from urllib.request import Request, urlopen

URL = "https://vinish-models.pages.dev/tents-and-canopies/canvas-ridge-tent.glb"
DESTINATION = Path(__file__).resolve().parents[1] / "art/environment/camp/canvas_ridge_tent.glb"


def main() -> int:
    request = Request(URL, headers={"User-Agent": "SilverhartSaga3D-AssetImporter/1.0"})
    with urlopen(request, timeout=60) as response:
        data = response.read()
    if len(data) < 100_000 or data[:4] != b"glTF":
        raise RuntimeError("Downloaded file is not the expected Canvas Ridge Tent GLB.")
    DESTINATION.parent.mkdir(parents=True, exist_ok=True)
    DESTINATION.write_bytes(data)
    print(f"Installed Canvas Ridge Tent: {DESTINATION} ({len(data):,} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
