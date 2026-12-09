# 用法（在 final/ 底下執行）：
#   make            跑全部 testbench 與頂層編譯檢查
#   make link       只跑某一個（codec typer vga_sync pixel vga_top uart link light_filter optical chess hc05_at frame_rx span_buffer silhouette divider frame_stats jump_detect game_rom dino_game bg_capture dino web）
#   make lint       只檢查各頂層能不能編譯
#   make clean      清掉 sim/build 與 sim/waves 的產物
# 需要 Icarus Verilog（iverilog / vvp）。波形存在 sim/waves/，可用 GTKWave 開。

IVFLAGS = -g2005 -Wall -Wno-timescale
BUILD   = sim/build
WAVES   = sim/waves

MORSE_ENC := rtl/morse/morse_encode.v
MORSE_DEC := rtl/morse/morse_decode.v
FSM       := rtl/morse/morse_entry_fsm.v
BTN       := rtl/input/button_cond.v
DISP      := rtl/display/seg7_char.v rtl/display/text_buffer.v
UART      := rtl/uart/uart_rx.v rtl/uart/uart_tx.v
VGA       := rtl/vga/vga_sync.v rtl/vga/pixel_test_gen.v

# 打字機與通訊頂層共用的子模組
TYPER_SRC := rtl/top/morse_typer_top.v $(BTN) $(FSM) $(DISP) $(MORSE_DEC)
LINK_SRC  := rtl/top/morse_link_top.v $(UART) $(BTN) $(FSM) $(DISP) $(MORSE_DEC)

OPTICAL   := rtl/optical/light_filter.v rtl/optical/ms_tick.v rtl/optical/morse_rx_fsm.v
CHESS_SRC := rtl/top/vga_chess_top.v rtl/vga/vga_sync.v rtl/vga/chess_gen.v
AT_SRC    := rtl/top/hc05_at_top.v rtl/uart/hc05_at_tx.v rtl/uart/hc05_resp.v \
             $(UART) rtl/input/button_cond.v rtl/display/seg7_char.v
SIL       := rtl/silhouette/frame_rx.v rtl/silhouette/span_buffer.v rtl/silhouette/silhouette_gen.v
SIL_SRC   := rtl/top/silhouette_top.v $(SIL) $(UART) rtl/vga/vga_sync.v rtl/display/seg7_char.v
JUMP      := rtl/jump/frame_stats.v rtl/jump/jump_detect.v
CAM       := rtl/camera/sccb_write.v rtl/camera/ov7670_init.v rtl/camera/ov7670_capture.v \
             rtl/camera/dual_clock_ram.v rtl/camera/cam_frontend.v \
             rtl/camera/cam_raw_line.v rtl/camera/cam_dump.v
GAME      := rtl/game/dino_game.v rtl/game/dino_render.v rtl/game/game_rom.v rtl/game/bg_rom.v \
             rtl/game/bg_capture.v
DINO_SRC  := rtl/top/dino_top.v $(GAME) $(JUMP) $(CAM) $(SIL) $(UART) rtl/vga/vga_sync.v \
             rtl/display/seg7_char.v rtl/input/button_cond.v
OPT_SRC   := rtl/top/morse_optical_rx_top.v $(OPTICAL) $(MORSE_DEC) $(DISP)

.PHONY: all lint clean snap dino dino_cam ov7670_init ov7670_capture cam_frontend cam_dump sprites game_rom dino_game bg_capture divider frame_stats jump_detect frame_rx span_buffer silhouette hc05_at codec typer vga_sync pixel vga_top uart link light_filter optical chess web

all: codec typer vga_sync pixel vga_top uart link light_filter optical chess hc05_at frame_rx span_buffer silhouette divider frame_stats jump_detect ov7670_init ov7670_capture cam_frontend cam_dump game_rom dino_game bg_capture dino dino_cam web lint

# 編譯 -> 在 sim/waves 底下執行（vcd 會存在那裡）-> 印出 PASS/FAIL -> 有 FAIL 就讓 make 失敗
define RUN
@mkdir -p $(BUILD) $(WAVES)
@iverilog $(IVFLAGS) -o $(BUILD)/$@.out $^
@cd $(WAVES) && vvp $(CURDIR)/$(BUILD)/$@.out > $(CURDIR)/$(BUILD)/$@.log
@grep -E 'PASS|FAIL' $(BUILD)/$@.log | sed 's/^/[$@] /'
@! grep -q FAIL $(BUILD)/$@.log
endef

codec: tb/tb_morse_codec.v $(MORSE_ENC) $(MORSE_DEC)
	$(RUN)

typer: tb/tb_morse_typer.v $(TYPER_SRC)
	$(RUN)

vga_sync: tb/tb_vga_sync.v rtl/vga/vga_sync.v
	$(RUN)

pixel: tb/tb_pixel_test_gen.v rtl/vga/pixel_test_gen.v
	$(RUN)

vga_top: tb/tb_vga_test_top.v rtl/top/vga_test_top.v $(VGA)
	$(RUN)

uart: tb/tb_uart.v $(UART)
	$(RUN)

link: tb/tb_morse_link.v $(LINK_SRC)
	$(RUN)

light_filter: tb/tb_light_filter.v rtl/optical/light_filter.v
	$(RUN)

optical: tb/tb_morse_optical_rx.v $(OPT_SRC)
	$(RUN)

chess: tb/tb_vga_chess.v $(CHESS_SRC)
	$(RUN)

hc05_at: tb/tb_hc05_at.v $(AT_SRC)
	$(RUN)

frame_rx: tb/tb_frame_rx.v rtl/silhouette/frame_rx.v
	$(RUN)

span_buffer: tb/tb_span_buffer.v rtl/silhouette/span_buffer.v
	$(RUN)

silhouette: tb/tb_silhouette_top.v $(SIL_SRC)
	$(RUN)

divider: tb/tb_divider.v rtl/jump/divider.v
	$(RUN)

frame_stats: tb/tb_frame_stats.v rtl/jump/frame_stats.v
	$(RUN)

ov7670_init: tb/tb_ov7670_init.v rtl/camera/ov7670_init.v rtl/camera/sccb_write.v
	$(RUN)

ov7670_capture: tb/tb_ov7670_capture.v tb/ov7670_model.v rtl/camera/ov7670_capture.v rtl/camera/dual_clock_ram.v
	$(RUN)

cam_frontend: tb/tb_cam_frontend.v rtl/camera/cam_frontend.v
	$(RUN)

cam_dump: tb/tb_cam_dump.v rtl/camera/cam_dump.v rtl/uart/uart_tx.v
	$(RUN)

jump_detect: tb/tb_jump_detect.v rtl/jump/jump_detect.v
	$(RUN)

# 素材：assets/ -> rtl/game/game_rom.v、bg_rom.v（改了素材要跑一次再 commit）
sprites:
	@python3 tools/make_sprites.py

bg_capture: tb/tb_bg_capture.v rtl/game/bg_capture.v
	$(RUN)

game_rom: tb/tb_game_rom.v rtl/game/game_rom.v rtl/game/bg_rom.v
	$(RUN)

dino_game: tb/tb_dino_game.v rtl/game/dino_game.v
	$(RUN)

dino: tb/tb_dino_top.v $(DINO_SRC)
	$(RUN)

dino_cam: tb/tb_dino_cam.v tb/ov7670_model.v $(DINO_SRC)
	$(RUN)

# 遊戲畫面截圖（報告用），圖在 sim/snap/
SNAPS := ready run over countdown doggy hero run_big
snap: tb/snap_dino.v rtl/game/dino_render.v rtl/game/game_rom.v rtl/game/bg_rom.v
	@mkdir -p sim/snap $(BUILD)
	@iverilog $(IVFLAGS) -o $(BUILD)/snap.out $^
	@cd sim/snap && vvp $(CURDIR)/$(BUILD)/snap.out > /dev/null && python3 -I $(CURDIR)/tools/ppm_to_png.py $(SNAPS) && rm -f $(addsuffix .txt,$(SNAPS))
	@echo "[snap] sim/snap/: $(addsuffix .png,$(SNAPS))"

# 手機端網頁：摩斯表要和 Verilog 編碼表一致，時間軸符合 ITU 規則
web:
	@node tools/test_morse_flash.js

# 各個可以當 Quartus Top-level entity 的頂層：確認編譯得過、沒有警告
lint:
	@mkdir -p $(BUILD)
	@iverilog $(IVFLAGS) -s morse_typer_top -o $(BUILD)/lint_typer.out $(TYPER_SRC)
	@iverilog $(IVFLAGS) -s morse_bt_top    -o $(BUILD)/lint_bt.out    rtl/top/morse_bt_top.v   $(LINK_SRC)
	@iverilog $(IVFLAGS) -s morse_wire_top  -o $(BUILD)/lint_wire.out  rtl/top/morse_wire_top.v $(LINK_SRC)
	@iverilog $(IVFLAGS) -s vga_test_top    -o $(BUILD)/lint_vga.out   rtl/top/vga_test_top.v   $(VGA)
	@iverilog $(IVFLAGS) -s morse_optical_rx_top -o $(BUILD)/lint_optical.out $(OPT_SRC)
	@iverilog $(IVFLAGS) -s vga_chess_top -o $(BUILD)/lint_chess.out $(CHESS_SRC)
	@iverilog $(IVFLAGS) -s hc05_at_top -o $(BUILD)/lint_at.out $(AT_SRC)
	@iverilog $(IVFLAGS) -s silhouette_top -o $(BUILD)/lint_sil.out $(SIL_SRC)
	@iverilog $(IVFLAGS) -s dino_top -o $(BUILD)/lint_dino.out $(DINO_SRC)
	@echo "[lint] 9 top-levels compile OK"

clean:
	rm -rf $(BUILD) $(WAVES)/*.vcd
