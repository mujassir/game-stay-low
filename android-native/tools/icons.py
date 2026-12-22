#!/usr/bin/env python3
"""Turns Material Symbols (Rounded, weight 700) SVGs into vector drawables.

    npm pack @material-symbols/svg-700 && tar xf material-symbols-svg-700-*.tgz
    python3 -I tools/icons.py package/rounded app/src/main/res/drawable
"""
import pathlib
import re
import sys

FILLED = """
play_arrow map all_inclusive directions_run target backpack shopping_bag trophy help settings home
local_fire_department crown star favorite heart_broken lock lock_open chevron_left chevron_right
arrow_forward arrow_back close check replay my_location flag sports_score fast_forward schedule
keyboard_tab_rtl ac_unit swap_vert swap_horiz broken_image water_drop visibility_off
keyboard_double_arrow_right cloud sunny raven landscape local_florist eco bug_report air tornado
account_balance construction park bubble_chart bedtime bolt set_meal waves pan_tool_alt public
""".split()
OUTLINED = ["star"]


def convert(svg: str) -> str:
    path = re.fullmatch(r'<svg[^>]*viewBox="0 -960 960 960"[^>]*><path d="([^"]+)"/></svg>\s*', svg).group(1)
    return (
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:width="24dp" android:height="24dp" android:viewportWidth="960" android:viewportHeight="960">\n'
        '    <group android:translateY="960">\n'
        f'        <path android:fillColor="#FFFFFFFF" android:pathData="{path}" />\n'
        "    </group>\n</vector>\n"
    )


source, target = map(pathlib.Path, sys.argv[1:])
for name in FILLED:
    (target / f"ic_{name}.xml").write_text(convert((source / f"{name}-fill.svg").read_text()))
for name in OUTLINED:
    (target / f"ic_{name}_outline.xml").write_text(convert((source / f"{name}.svg").read_text()))
