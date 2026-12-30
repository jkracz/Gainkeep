"""Rebuilds every file in models/ from MakeHuman's base body. Takes about a minute."""

import os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
for step in (
    ["bake.py"],
    ["swell.py"],
    ["figures.py"],
    ["hair.py", "man", "short"],
    ["hair.py", "woman", "ponytail", "ponytail-lying"],
):
    subprocess.run([sys.executable, *step], cwd=HERE, check=True)
