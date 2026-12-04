#!/usr/bin/env python3
# Matrix rain for the eww panel. Prints one JSON list of lines per frame.
import json, random, time

COLS, ROWS = 44, 12
CHARS = "0123456789ABCDEFZ#$%*+=?:"
HEAD = "#f0e6e0"   # bright tip of each drop
TAIL = "#e8a9a5"   # sakura trail

def new_drop():
    return {"y": random.randint(-ROWS, 0), "len": random.randint(3, 8),
            "speed": random.choice([1, 1, 2])}

drops = [new_drop() for _ in range(COLS)]

while True:
    lines = []
    for r in range(ROWS):
        row = []
        for d in drops:
            if r == d["y"]:
                row.append(f'<span color="{HEAD}">{random.choice(CHARS)}</span>')
            elif d["y"] - d["len"] < r < d["y"]:
                row.append(f'<span color="{TAIL}">{random.choice(CHARS)}</span>')
            else:
                row.append(" ")
        lines.append("".join(row))
    print(json.dumps(lines), flush=True)
    for i, d in enumerate(drops):
        d["y"] += d["speed"]
        if d["y"] - d["len"] > ROWS:
            drops[i] = new_drop()
    time.sleep(0.08)
