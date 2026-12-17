"""Headless Blender CLI entrypoint exporting all GTA HK hero landmarks & neon signs."""

from __future__ import annotations

import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

from generators import (
    build_bank_of_china_tower,
    build_hkcec_wan_chai,
    build_hsbc_main_building,
    build_neon_signs,
    build_star_ferry_pier,
    build_the_peak_tower,
    build_two_ifc,
)

DEFAULT_OUTPUT = HERE.parents[2] / "game" / "assets" / "landmarks"


def main() -> int:
    out_dir = Path(sys.argv[sys.argv.index("--") + 1]).resolve() if "--" in sys.argv else DEFAULT_OUTPUT
    out_dir.mkdir(parents=True, exist_ok=True)

    exported = [
        build_bank_of_china_tower(out_dir),
        build_two_ifc(out_dir),
        build_hsbc_main_building(out_dir),
        build_hkcec_wan_chai(out_dir),
        build_the_peak_tower(out_dir),
        build_star_ferry_pier(out_dir),
        *build_neon_signs(out_dir),
    ]
    for path in exported:
        print(f"Exported {path.name} ({path.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
