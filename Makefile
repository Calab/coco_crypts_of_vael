# Crypts of Vael - CoCo 3 build
#
#   make            build build/vael.dsk: VAEL.BIN (the game) and VAELDATA.DAT (its data file),
#                   and copy it to dist/crypts-of-vael.dsk, the copy to hand out
#                   (on a CoCo: LOADM"VAEL":EXEC)
#   make run        run it in XRoar on an RGB monitor (window), with the disk in drive 0
#   make run-cmp    run it in XRoar on a composite monitor (window)
#                   (AO="..." adds XRoar audio options to either, e.g. AO="-ao-buffer-ms 200")
#   make shot       build a variant that answers the monitor question itself (SHOT_MON, default R)
#                   plus any SHOT_DEFS, run it headless until it reaches SHOT_AT (the SHOT_N'th time),
#                   and save $(SHOTDIR)/$(SHOT_NAME).png
#   make fontshot   the font test screen          -> $(SHOTDIR)/font.png
#   make askshot    the monitor question          -> $(SHOTDIR)/monitor-ask.png
#   make walk       walk WALK frames by the left-hand rule, print draw timings, save the last frame
#   make mazecheck  compare mazes with the web version for SEEDS (needs gjs)
#   make shapes     regenerate src/icons.asm and src/monsters.asm from the reference (needs gjs)
#   make keys       type KEYS (e.g. KEYS="12345//M/T L/" - the seed, the skill (empty = normal), then commands; / = ENTER, ~ = wait a second) instead of
#                   the keyboard, save the final screen -> $(SHOTDIR)/keys.png
#   make tunes      the win and lose tunes as WAVs, played through the player's arithmetic
#                   -> $(SHOTDIR)/tune-lose.wav, tune-win.wav
#   make sfx        every sound effect in turn, played through the engine's arithmetic
#                   -> $(SHOTDIR)/sfx-all.wav (prints the order)
#   make tunetime   check the tune player keeps its samples evenly spaced (TUNE=1 or 2)
#   make profile    where a frame's time goes (see below)
#   make clean
#
# Build options: -D NAME[=value], in DEFS="..." for make / make run, or SHOT_DEFS="..." for shot / keys /
# walk. The release (plain make) uses none. After make -B run DEFS=..., make -B again for the release.
#   TESTCMDS        the X test commands (XXX, XLIGHT, XJUMP, XDEPTH, XINFO); shot and profile add it
#   AUTOMON, AUTOKEYS, AUTOWALK, SEEDVAL, STARTLIGHT=7|4|0, STARTHP=n, BIGHIT, FXHOLD=n, TUNETEST=1|2
#                   headless testing (see CLAUDE.md)
#   FONTTEST, MAZETEST  test screens;  WALLCOL, LADCOL, ITEMCOL=byte  colours to try (decimal)
#   NOFAST, NODOTS, PROF_NOMON, PROF_NOPEEK, PROF_NOLINE, LINELOG  drawing and timing checks

LWASM   = lwasm
XROAR   = xroar
PYTHON  = python3

BUILD   = build
SRC     = src
SHOTDIR = $(HOME)/tmp/vael

DISK        = $(BUILD)/vael.dsk
DIST        = dist/crypts-of-vael.dsk
XROAR_FLAGS = -machine coco3 -ram 128 -load-fd0 $(DISK)
SHOT_AT   ?= framedone   # symbol where the headless run takes its snapshot
SHOT_N    ?= 1           # ...on the N'th time it gets there
SHOT_NAME ?= vael
SHOT_MON  ?= R           # monitor answer baked into the screenshot build: R or C
SHOT_DEFS ?=             # extra lwasm -D options
SHOT_SECS ?= 100         # give up after this many seconds of emulated time
WALK      ?= 40
SEEDS     ?= 0 1 12345 4294967295 VAEL

GENERATED = $(BUILD)/font.asm $(BUILD)/tables.asm $(BUILD)/data.sym $(BUILD)/sfxid.inc $(BUILD)/crylv.asm
SOURCES = $(wildcard $(SRC)/*.asm $(SRC)/*.inc) $(GENERATED)
ASM = $(LWASM) --format=decb -I $(SRC) -I $(BUILD) --symbols

# A build variant's own disk: $(call variant,NAME) after assembling build/NAME.raw gives build/NAME.bin
# and build/NAME.dsk (its data file carries its own copy of the code at $FC00, which calls the game)
define variant
	$(PYTHON) tools/relocate.py $(BUILD)/$(1).raw $(BUILD)/$(1).bin $(BUILD)/$(1).res $(BUILD)/$(1).ovl
	$(PYTHON) tools/joindata.py $(BUILD)/$(1).dat $(BUILD)/data.dat $(BUILD)/$(1).res $(BUILD)/sndbank.dat \
	    $(BUILD)/$(1).ovl $(BUILD)/fx.dat
	$(PYTHON) tools/mkdsk.py $(BUILD)/$(1).dsk VAEL.BIN=$(BUILD)/$(1).bin VAELDATA.DAT=$(BUILD)/$(1).dat:1 >/dev/null
endef
VFLAGS = -machine coco3 -ram 128 -ui null -ao null -no-ratelimit

all: $(DIST)

$(DIST): $(DISK)
	@mkdir -p $(dir $@)
	cp $< $@

$(BUILD):
	mkdir -p $@

$(BUILD)/font.asm: $(SRC)/font.txt tools/font2asm.py | $(BUILD)
	$(PYTHON) tools/font2asm.py $< $@

$(BUILD)/tables.asm: tools/mktables.py | $(BUILD)
	$(PYTHON) $< $@

# The win and lose tunes (events and wave tables for src/tune.asm)
$(BUILD)/tunes.asm: tools/mktunes.py | $(BUILD)
	$(PYTHON) $< $@

# The sound effects (tools/mksfx.py): their segments, their numbers, cry loudness by distance
$(BUILD)/sfx.asm $(BUILD)/sfxid.inc $(BUILD)/crylv.asm: tools/mksfx.py | $(BUILD)
	$(PYTHON) tools/mksfx.py $(BUILD)

# Bank $3D's part of the data file (shapes, tune player) and the addresses the game needs from it
$(BUILD)/data.dat $(BUILD)/data.sym: $(SRC)/data.asm $(SRC)/icons.asm $(SRC)/monsters.asm \
    $(SRC)/tune.asm $(BUILD)/tunes.asm | $(BUILD)
	$(LWASM) --6809 --format=raw -I $(SRC) -I $(BUILD) --list=$(BUILD)/data.lst --symbol-dump=$(BUILD)/data.sym -o $(BUILD)/data.dat $(SRC)/data.asm

# Bank $3E's attack pictures (src/fxpics.asm, from tools/mkfx.py) and HELP text
$(BUILD)/fx.dat: $(SRC)/bank3e.asm $(SRC)/fxpics.asm $(SRC)/helptext.asm | $(BUILD)
	$(LWASM) --format=raw -I $(SRC) -o $@ $(SRC)/bank3e.asm

# Bank $3E's sound effects
$(BUILD)/sndbank.dat: $(SRC)/sndbank.asm $(BUILD)/sfx.asm | $(BUILD)
	$(LWASM) --format=raw -I $(SRC) -I $(BUILD) -o $@ $(SRC)/sndbank.asm

# The data file: bank $3D, then bank $3E (the sound engine's image from vael.bin's build, the sounds,
# the level generator overlay)
$(BUILD)/vaeldata.dat: $(BUILD)/data.dat $(BUILD)/vael.bin $(BUILD)/sndbank.dat $(BUILD)/fx.dat tools/joindata.py
	$(PYTHON) tools/joindata.py $@ $(BUILD)/data.dat $(BUILD)/vael.res $(BUILD)/sndbank.dat $(BUILD)/vael.ovl \
	    $(BUILD)/fx.dat

# Assemble, then move the banked parts to load addresses LOADM can use (tools/relocate.py)
# DEFS: extra lwasm options for trying things, e.g. make -B run DEFS=-DLADCOL=175 (-B forces a rebuild;
# write numbers in decimal, since the shell eats a leading $)
$(BUILD)/vael.bin: $(SOURCES) tools/relocate.py | $(BUILD)
	$(ASM) $(DEFS) --list=$(BUILD)/vael.lst --symbol-dump=$(BUILD)/vael.sym -o $(BUILD)/vael.raw $(SRC)/main.asm
	$(PYTHON) tools/relocate.py $(BUILD)/vael.raw $@ $(BUILD)/vael.res $(BUILD)/vael.ovl

$(DISK): $(BUILD)/vael.bin $(BUILD)/vaeldata.dat tools/mkdsk.py
	$(PYTHON) tools/mktunes.py --check $(BUILD)/data.lst
	$(PYTHON) tools/mkdsk.py $@ VAEL.BIN=$(BUILD)/vael.bin VAELDATA.DAT=$(BUILD)/vaeldata.dat:1

run: $(DISK)
	$(XROAR) $(XROAR_FLAGS) $(AO) -tv-input rgb -run $(BUILD)/vael.bin

run-cmp: $(DISK)
	$(XROAR) $(XROAR_FLAGS) $(AO) -tv-input cmp -run $(BUILD)/vael.bin

shot: $(SOURCES) $(DISK) $(BUILD)/fx.dat | $(BUILD)
	$(ASM) -D TESTCMDS -D AUTOMON=$$(printf '%d' "'$(strip $(SHOT_MON))") $(SHOT_DEFS) --list=$(BUILD)/shot.lst \
	    --symbol-dump=$(BUILD)/shot.sym -o $(BUILD)/shot.raw $(SRC)/main.asm
	$(call variant,shot)
	@addr=$$(awk '$$1=="$(strip $(SHOT_AT))" {sub(/\$$/,"",$$3); print $$3}' $(BUILD)/shot.sym); \
	test -n "$$addr" || { echo "symbol $(SHOT_AT) not found"; exit 1; }; \
	rm -f $(BUILD)/shot.sna; \
	timeout 300 $(XROAR) $(VFLAGS) -load-fd0 $(BUILD)/shot.dsk -run $(BUILD)/shot.bin \
	    -trap pc=0x$$addr -trap-range $(strip $(SHOT_N)) -trap-snap $(BUILD)/shot.sna \
	    -trap-timeout 0 -timeout $(strip $(SHOT_SECS)) >/dev/null 2>&1; \
	test -f $(BUILD)/shot.sna || { echo "program never reached $(SHOT_AT) (0x$$addr)"; exit 1; }
	@mkdir -p $(SHOTDIR)
	$(PYTHON) tools/snap2png.py $(BUILD)/shot.sna $(BUILD)/shot.sym $(SHOTDIR)/$(SHOT_NAME).png
	@echo "wrote $(SHOTDIR)/$(SHOT_NAME).png"

fontshot:
	$(MAKE) shot SHOT_DEFS=-DFONTTEST SHOT_AT=done SHOT_NAME=font

askshot:
	$(MAKE) shot SHOT_AT=askshown SHOT_NAME=monitor-ask

walk:
	$(MAKE) shot SHOT_DEFS="-DAUTOWALK=$(WALK) -DSTARTLIGHT=7" SHOT_AT=walkdone SHOT_NAME=walk
	$(PYTHON) tools/timing.py $(BUILD)/shot.sna $(BUILD)/shot.sym

mazecheck: $(DISK)
	$(PYTHON) tools/mazecheck.py $(SEEDS)

# Regenerate src/icons.asm and src/monsters.asm from the reference's shapes (needs gjs; the result is
# kept in src/ so a normal build doesn't need gjs)
shapes: | $(BUILD)
	gjs -m tools/refshapes.js ICON > $(BUILD)/icons.json
	$(PYTHON) tools/mkicons.py $(BUILD)/icons.json $(SRC)/icons.asm
	gjs -m tools/refshapes.js SHAPE > $(BUILD)/shapes.json
	$(PYTHON) tools/mkicons.py $(BUILD)/shapes.json $(SRC)/monsters.asm --monsters
	$(PYTHON) tools/mkfx.py $(BUILD)/icons.json $(SRC)/fxpics.asm $(SRC)/fxid.inc

keys: | $(BUILD)
	printf '        fcc     "%s"\n' "$(KEYS)" > $(BUILD)/autokeys.inc
	$(MAKE) shot SHOT_DEFS="-DAUTOKEYS $(SHOT_DEFS)" SHOT_AT=walkdone SHOT_NAME=keys

tunes: | $(BUILD)
	@mkdir -p $(SHOTDIR)
	$(PYTHON) tools/mktunes.py $(BUILD)/tunes.asm --wav $(SHOTDIR)

sfx: | $(BUILD)
	@mkdir -p $(SHOTDIR)
	$(PYTHON) tools/mksfx.py $(BUILD) --wav $(SHOTDIR)

# Check the tune player's samples are evenly spaced: play tune TUNE (1 lose, 2 win) in XRoar with a
# trace and time every pass of its loop (tools/tunetime.py). Run it after changing src/tune.asm.
TUNE ?= 2
tunetime: $(SOURCES) $(DISK) | $(BUILD)
	$(ASM) -D AUTOMON=82 -D TUNETEST=$(TUNE) --symbol-dump=$(BUILD)/tt.sym -o $(BUILD)/tt.raw $(SRC)/main.asm
	$(call variant,tt)
	@addr=$$(awk '$$1=="smp" {sub(/\$$/,"",$$3); print $$3}' $(BUILD)/tt.sym); \
	timeout 300 $(XROAR) $(VFLAGS) -load-fd0 $(BUILD)/tt.dsk -run $(BUILD)/tt.bin \
	    -trap pc=0x$$addr -trap-range 1 -trap-trace-n 300000 -trace-timing -timeout 100 \
	    > $(BUILD)/trace.txt 2>&1 || true
	$(PYTHON) tools/tunetime.py $(BUILD)/trace.txt $(BUILD)/tt.sym

# Profile one frame: build with SHOT_DEFS, trace the PROF_N'th render with XRoar (big temporary file),
# then add up the cycles per routine. e.g. make profile SHOT_DEFS="-DAUTOWALK=80 -DSTARTLIGHT=7 -DSEEDVAL=0" PROF_N=26
PROF_N ?= 2
profile: $(SOURCES) $(DISK) | $(BUILD)
	$(ASM) -D TESTCMDS $(SHOT_DEFS) -D AUTOMON=82 --symbol-dump=$(BUILD)/prof.sym -o $(BUILD)/prof.raw $(SRC)/main.asm
	$(call variant,prof)
	@addr=$$(awk '$$1=="render" {sub(/\$$/,"",$$3); print $$3}' $(BUILD)/prof.sym); \
	timeout 300 $(XROAR) $(VFLAGS) -load-fd0 $(BUILD)/prof.dsk -run $(BUILD)/prof.bin \
	    -trap pc=0x$$addr -trap-range $(PROF_N) -trap-trace-n 2000000 -trace-timing -timeout 100 \
	    > $(BUILD)/trace.txt 2>&1 || true
	$(PYTHON) tools/profile.py $(BUILD)/trace.txt $(BUILD)/prof.sym
	rm -f $(BUILD)/trace.txt

clean:
	rm -rf $(BUILD) dist

.PHONY: all run run-cmp shot fontshot askshot walk mazecheck keys shapes tunes sfx tunetime profile clean
