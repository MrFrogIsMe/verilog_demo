"""Regenerate every slide diagram (SVG + 3840x2160 PNG) in this folder."""
import os
import runpy

HERE = os.path.dirname(os.path.abspath(__file__))
NAMES = ["system_wiring", "controls", "module_tree", "fsm_dino_game", "fsm_jump_detect",
         "morse_tree", "nn_mlp", "bandwidth"]

if __name__ == "__main__":
    os.chdir(HERE)
    for name in NAMES:
        runpy.run_path(os.path.join(HERE, name + ".py"), run_name="__main__")
