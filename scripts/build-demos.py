#!/usr/bin/env python3
"""Build looping GIFs from the original LQD screenshots with FFmpeg."""

from pathlib import Path
import subprocess


SCREENSHOTS = Path(__file__).resolve().parents[1] / "docs" / "screenshots"
TERMINAL = "101114"
LOG = "121212"


def box(x, y, width, height, color, thickness, when):
    return (
        f"drawbox=x={x}:y={y}:w={width}:h={height}:"
        f"color=0x{color}:t={thickness}:enable='{when}'"
    )


def cover(x, y, width, height, color, until):
    return box(x, y, width, height, color, "fill", f"lt(t,{until})")


def focus(x, y, width, height, start, end):
    return box(x, y, width, height, "ff635b", 2, f"between(t,{start},{end})")


def reveal(x, width, color, cuts, start, interval):
    """Reveal screenshot bands from top to bottom as output arrives."""
    return [
        cover(x, top, width, bottom - top, color, round(start + index * interval, 2))
        for index, (top, bottom) in enumerate(zip(cuts, cuts[1:]))
    ]


def terminal(cuts, start, interval):
    return reveal(16, 960, TERMINAL, cuts, start, interval)


def build_demo(name, duration, filters):
    source = SCREENSHOTS / f"{name}.png"
    target = SCREENSHOTS / f"{name}.gif"
    # Reuse one palette across the GIF so static UI colors stay stable.
    graph = (
        f"{','.join(filters)},split[frames][sample];"
        "[sample]palettegen[palette];[frames][palette]paletteuse=dither=none"
    )
    subprocess.run(
        [
            "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
            "-loop", "1", "-framerate", "12", "-t", str(duration),
            "-i", str(source), "-filter_complex_threads", "1",
            "-filter_complex", graph, "-loop", "0", str(target),
        ],
        check=True,
    )
    print(target.name)


def main():
    build_demo("gui-install", 5.5, [
        *reveal(370, 681, LOG, [132, 152, 174, 194], 1.15, 0.58),
        focus(10, 483, 309, 56, 0.32, 1.04),
        focus(364, 172, 258, 24, 2.35, 3.25),
    ])

    mirror_latencies = [
        (369, 236, 132, "191212"), (547, 242, 120, LOG),
        (726, 236, 120, LOG), (902, 242, 120, LOG),
        (369, 337, 120, LOG), (547, 337, 120, LOG), (726, 332, 120, LOG),
    ]
    build_demo("gui-mirror", 6.4, [
        *[
            cover(x, y, width, 16, color, round(0.9 + index * 0.13, 2))
            for index, (x, y, width, color) in enumerate(mirror_latencies)
        ],
        *reveal(369, 680, LOG, [448, 469, 490, 511, 532, 554], 2.85, 0.23),
        focus(355, 378, 76, 45, 0.25, 0.87),
        focus(435, 378, 122, 45, 2.1, 2.75),
    ])

    build_demo("gui-doctor", 5.8, [
        *reveal(356, 708, "0b0b0b", [223, 270, 317, 413, 509, 603, 700, 796, 892, 987, 1029], 1, 0.19),
        focus(356, 179, 708, 33, 0.24, 0.95),
    ])

    selected_rows = [(180, 0.75), (258, 1.36), (336, 1.97), (375, 2.58)]
    build_demo("terminal-tui", 5.8, [
        *[cover(45, y, 9, 20, TERMINAL, time) for y, time in selected_rows],
        *[focus(28, y, 512, 20, time - 0.36, time + 0.22) for y, time in selected_rows],
        cover(17, 375, 12, 22, TERMINAL, 2.22),
        cover(25, 551, 110, 24, TERMINAL, 2.76),
    ])

    build_demo("terminal-overview", 6.6, [
        *terminal([65, 96, 124, 163, 201, 241], 0.18, 0.35),
        *terminal([278, 316, 453, 513, 654, 690], 2.15, 0.34),
    ])

    build_demo("terminal-preview", 6.4, [
        *terminal([65, 102, 142, 162, 202, 243, 260], 0.18, 0.28),
        *terminal([299, 320, 359, 397, 437, 475, 514], 2.22, 0.28),
    ])

    build_demo("terminal-portable", 6.6, [
        *terminal([65, 85, 104, 125], 0.18, 0.28),
        *terminal([142, 164, 183], 1.32, 0.28),
        *terminal([200, 242, 278, 357, 399, 574], 2.2, 0.37),
    ])


if __name__ == "__main__":
    main()
