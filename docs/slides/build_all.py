"""Regenerate every slide diagram (SVG + 3840x2160 PNG) in this folder."""
import os
import runpy

HERE = os.path.dirname(os.path.abspath(__file__))
NAMES = ["system_wiring", "system_wiring_camera", "controls", "module_tree", "fsm_dino_game", "fsm_jump_detect",
         "morse_tree", "nn_mlp", "bandwidth",
         "fsm_bg_capture",
         "fsm_frame_rx",
         "fsm_uart_rx",
         "fsm_uart_tx",
         "fsm_hc05_at_tx",
         "fsm_morse_entry_fsm",
         "fsm_morse_rx_fsm",
         "fsm_sccb_write",
         "fsm_ov7670_init",
         "fsm_cam_frontend"]

if __name__ == "__main__":
    os.chdir(HERE)
    for name in NAMES:
        runpy.run_path(os.path.join(HERE, name + ".py"), run_name="__main__")
