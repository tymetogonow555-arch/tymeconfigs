#!/usr/bin/env python3
"""Generate themed Bongo/Drum Cat SVG frames matching active tyme-theme colors."""

import json
import os
from pathlib import Path
import re
import sys

OUT_ROOT = Path("/tmp/tyme-drumcat")
SHARE = Path.home() / ".local/share"


def load_colors() -> dict:
    # CLI args: primary secondary bg_deep bg_card fg [fg_muted]
    if len(sys.argv) >= 6:
        return {
            "primary": sys.argv[1],
            "secondary": sys.argv[2],
            "bg_deep": sys.argv[3],
            "bg_card": sys.argv[4],
            "fg": sys.argv[5],
            "fg_muted": sys.argv[6] if len(sys.argv) > 6 else sys.argv[2],
        }

    colors = {
        "primary": "#1e90ff",
        "secondary": "#58a6ff",
        "bg_deep": "#0b0f17",
        "bg_card": "#141b2a",
        "fg": "#e6edf3",
        "fg_muted": "#7d8590",
    }
    env_file = SHARE / "tyme-theme.env"
    if env_file.exists():
        txt = env_file.read_text()
        mapping = {
            "TYME_PRIMARY": "primary",
            "TYME_SECONDARY": "secondary",
            "TYME_BG_DEEP": "bg_deep",
            "TYME_BG_CARD": "bg_card",
            "TYME_FG": "fg",
            "TYME_FG_MUTED": "fg_muted",
        }
        for k, dst in mapping.items():
            m = re.search(rf'^{k}="([^"]+)"', txt, flags=re.M)
            if m:
                colors[dst] = m.group(1)
        m_theme = re.search(r'^TYME_THEME="([^"]+)"', txt, flags=re.M)
        if m_theme and m_theme.group(1) == "wall":
            mat = SHARE / "tyme-matugen.json"
            if mat.exists():
                try:
                    data = json.loads(mat.read_text())
                    for k in ("primary", "secondary", "bg_deep", "bg_card", "fg", "fg_muted"):
                        if k in data:
                            colors[k] = data[k]
                except Exception:
                    pass
    return colors


def make_svg(c: dict, pose: str) -> str:
    p = c["primary"]
    s = c["secondary"]
    bg = c["bg_deep"]
    card = c["bg_card"]
    fg = c["fg"]

    head_dy = 0
    head_rot = 0
    if pose == "left":
        head_dy = 1.5
        head_rot = -4
    elif pose == "right":
        head_dy = 1.5
        head_rot = 4
    elif pose == "both":
        head_dy = 3.0
        head_rot = 0

    # Eyes: happy squint on both-hit, bright open on others
    if pose == "both":
        eyes = f"""
        <path d="M 38 35 Q 42 30 46 35" fill="none" stroke="{bg}" stroke-width="2.6" stroke-linecap="round"/>
        <path d="M 64 35 Q 68 30 72 35" fill="none" stroke="{bg}" stroke-width="2.6" stroke-linecap="round"/>
        """
    else:
        eyes = f"""
        <circle cx="42" cy="34" r="3.6" fill="{bg}"/>
        <circle cx="68" cy="34" r="3.6" fill="{bg}"/>
        <circle cx="40.8" cy="32.7" r="1.3" fill="{fg}"/>
        <circle cx="66.8" cy="32.7" r="1.3" fill="{fg}"/>
        """

    # Paws: up vs hitting drumhead
    left_down = pose in ("left", "both")
    right_down = pose in ("right", "both")

    if left_down:
        left_paw = f"""
        <g>
          <path d="M 31 44 Q 28 57 38 61" fill="none" stroke="{p}" stroke-width="8.5" stroke-linecap="round"/>
          <path d="M 31 44 Q 28 57 38 61" fill="none" stroke="{bg}" stroke-width="2" stroke-linecap="round" opacity="0.45"/>
          <ellipse cx="38" cy="61" rx="6.5" ry="4.5" fill="{p}" stroke="{bg}" stroke-width="1.8"/>
          <ellipse cx="38" cy="61.5" rx="3.2" ry="2" fill="{s}"/>
        </g>
        """
    else:
        left_paw = f"""
        <g>
          <path d="M 30 45 Q 20 39 21 31" fill="none" stroke="{p}" stroke-width="8.5" stroke-linecap="round"/>
          <ellipse cx="21" cy="30" rx="5.5" ry="4.8" fill="{p}" stroke="{bg}" stroke-width="1.8"/>
          <circle cx="21" cy="30" r="2.2" fill="{s}"/>
        </g>
        """

    if right_down:
        right_paw = f"""
        <g>
          <path d="M 79 44 Q 82 57 72 61" fill="none" stroke="{p}" stroke-width="8.5" stroke-linecap="round"/>
          <path d="M 79 44 Q 82 57 72 61" fill="none" stroke="{bg}" stroke-width="2" stroke-linecap="round" opacity="0.45"/>
          <ellipse cx="72" cy="61" rx="6.5" ry="4.5" fill="{p}" stroke="{bg}" stroke-width="1.8"/>
          <ellipse cx="72" cy="61.5" rx="3.2" ry="2" fill="{s}"/>
        </g>
        """
    else:
        right_paw = f"""
        <g>
          <path d="M 80 45 Q 90 39 89 31" fill="none" stroke="{p}" stroke-width="8.5" stroke-linecap="round"/>
          <ellipse cx="89" cy="30" rx="5.5" ry="4.8" fill="{p}" stroke="{bg}" stroke-width="1.8"/>
          <circle cx="89" cy="30" r="2.2" fill="{s}"/>
        </g>
        """

    # Beat shockwaves & floating music notes
    fx = ""
    if left_down:
        fx += f"""
        <ellipse cx="38" cy="61" rx="12" ry="5" fill="none" stroke="{s}" stroke-width="1.8" opacity="0.9"/>
        <ellipse cx="38" cy="61" rx="17" ry="7" fill="none" stroke="{p}" stroke-width="1.2" opacity="0.55"/>
        <path d="M 14 50 L 18 46 M 13 56 L 18 55" stroke="{s}" stroke-width="2" stroke-linecap="round"/>
        """
    if right_down:
        fx += f"""
        <ellipse cx="72" cy="61" rx="12" ry="5" fill="none" stroke="{s}" stroke-width="1.8" opacity="0.9"/>
        <ellipse cx="72" cy="61" rx="17" ry="7" fill="none" stroke="{p}" stroke-width="1.2" opacity="0.55"/>
        <path d="M 96 50 L 92 46 M 97 56 L 92 55" stroke="{s}" stroke-width="2" stroke-linecap="round"/>
        """
    if pose == "both":
        fx += f"""
        <text x="10" y="20" font-size="13" font-weight="bold" fill="{s}">♪</text>
        <text x="92" y="19" font-size="14" font-weight="bold" fill="{p}">♫</text>
        """
    elif pose == "left":
        fx += f'<text x="11" y="22" font-size="12" font-weight="bold" fill="{s}">♪</text>'
    elif pose == "right":
        fx += f'<text x="91" y="22" font-size="12" font-weight="bold" fill="{s}">♫</text>'

    # Drum bounce
    drum_dy = 1.8 if pose == "both" else (0.9 if pose in ("left", "right") else 0)

    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 110 92" width="110" height="92">
  <defs>
    <linearGradient id="catFur" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{s}"/>
      <stop offset="45%" stop-color="{p}"/>
      <stop offset="100%" stop-color="{p}"/>
    </linearGradient>
    <linearGradient id="drumBody" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="{card}"/>
      <stop offset="100%" stop-color="{bg}"/>
    </linearGradient>
  </defs>

  <!-- Soft ambient aura -->
  <ellipse cx="55" cy="79" rx="42" ry="8" fill="{p}" opacity="0.16"/>

  <!-- Cat body & head -->
  <g transform="translate(0 {head_dy}) rotate({head_rot} 55 38)">
    <!-- Body -->
    <ellipse cx="55" cy="54" rx="22" ry="15" fill="{p}" stroke="{bg}" stroke-width="2"/>
    <!-- Ears -->
    <polygon points="31,26 28,8 45,18" fill="url(#catFur)" stroke="{bg}" stroke-width="2" stroke-linejoin="round"/>
    <polygon points="79,26 82,8 65,18" fill="url(#catFur)" stroke="{bg}" stroke-width="2" stroke-linejoin="round"/>
    <polygon points="32,23 31,12 41,19" fill="{s}" opacity="0.85"/>
    <polygon points="78,23 79,12 69,19" fill="{s}" opacity="0.85"/>
    <!-- Head -->
    <ellipse cx="55" cy="34" rx="24" ry="19" fill="url(#catFur)" stroke="{bg}" stroke-width="2"/>
    <!-- Forehead stripes -->
    <path d="M 55 16 L 55 21 M 49 17 L 50 21 M 61 17 L 60 21" stroke="{bg}" stroke-width="2" stroke-linecap="round" opacity="0.55"/>
    <!-- Cheeks -->
    <ellipse cx="37" cy="39" rx="3.8" ry="2.2" fill="{fg}" opacity="0.28"/>
    <ellipse cx="73" cy="39" rx="3.8" ry="2.2" fill="{fg}" opacity="0.28"/>
    <!-- Eyes -->
    {eyes}
    <!-- Nose & :3 mouth -->
    <polygon points="55,39 52.5,36.8 57.5,36.8" fill="{bg}"/>
    <path d="M 50 40.5 Q 52.5 43.5 55 40.5 Q 57.5 43.5 60 40.5" fill="none" stroke="{bg}" stroke-width="1.8" stroke-linecap="round"/>
    <!-- Whiskers -->
    <path d="M 27 36 L 34 37 M 26 40 L 34 40" stroke="{bg}" stroke-width="1.4" stroke-linecap="round" opacity="0.6"/>
    <path d="M 83 36 L 76 37 M 84 40 L 76 40" stroke="{bg}" stroke-width="1.4" stroke-linecap="round" opacity="0.6"/>
  </g>

  <!-- Bongo / Drum -->
  <g transform="translate(0 {drum_dy})">
    <!-- Left bongo -->
    <path d="M 22 61 L 25 80 Q 38 86 52 80 L 54 61 Z" fill="url(#drumBody)" stroke="{p}" stroke-width="2"/>
    <path d="M 24 70 Q 38 75 53 70" fill="none" stroke="{s}" stroke-width="1.6" opacity="0.7"/>
    <ellipse cx="38" cy="61" rx="16" ry="7.2" fill="{fg}" stroke="{p}" stroke-width="2.2"/>
    <ellipse cx="38" cy="61" rx="11.5" ry="4.6" fill="none" stroke="{s}" stroke-width="1" opacity="0.55"/>

    <!-- Right bongo -->
    <path d="M 56 61 L 58 80 Q 72 86 85 80 L 88 61 Z" fill="url(#drumBody)" stroke="{p}" stroke-width="2"/>
    <path d="M 57 70 Q 72 75 86 70" fill="none" stroke="{s}" stroke-width="1.6" opacity="0.7"/>
    <ellipse cx="72" cy="61" rx="16" ry="7.2" fill="{fg}" stroke="{p}" stroke-width="2.2"/>
    <ellipse cx="72" cy="61" rx="11.5" ry="4.6" fill="none" stroke="{s}" stroke-width="1" opacity="0.55"/>

    <!-- Center bridge -->
    <rect x="51" y="64" width="8" height="10" rx="2" fill="{p}" stroke="{bg}" stroke-width="1.4"/>
  </g>

  <!-- Beat FX -->
  {fx}

  <!-- Paws -->
  {left_paw}
  {right_paw}
</svg>
"""


def main() -> int:
    c = load_colors()
    tag = re.sub(r"[^0-9a-fA-F]", "", f"{c['primary']}_{c['secondary']}_{c['bg_card']}")[:18] or "default"
    out_dir = OUT_ROOT / tag
    out_dir.mkdir(parents=True, exist_ok=True)
    for pose in ("idle", "left", "right", "both"):
        (out_dir / f"{pose}.svg").write_text(make_svg(c, pose))
    tmp_cur = OUT_ROOT / "current_dir.tmp"
    tmp_cur.write_text(str(out_dir))
    os.replace(tmp_cur, OUT_ROOT / "current_dir")
    print(str(out_dir))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
