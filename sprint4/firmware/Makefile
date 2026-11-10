# Makefile — Firmware RV32I (CE-3201, Avance 2)
# Uso:
#   make           → compila firmware.hex + firmware_pure.hex
#   make pure      → solo firmware_pure.hex (formato $readmemh)
#   make dump      → muestra el desensamblado (verificación)
#   make clean
#
# Requiere:
#   riscv64-unknown-elf-gcc  (o riscv32-unknown-elf-gcc)
#   python3  (para convert_hex.py)

CROSS   ?= riscv64-unknown-elf
CC      := $(CROSS)-gcc
OBJCOPY := $(CROSS)-objcopy
OBJDUMP := $(CROSS)-objdump

SRC     := firmware.s
LDS     := firmware.ld
ELF     := firmware.elf
HEX     := firmware.hex
PURE    := firmware_pure.hex
DUMP    := firmware.dump

CFLAGS  := -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles \
           -ffreestanding -fno-builtin -O2 -Wall
LDFLAGS := -T $(LDS)

.PHONY: all clean dump pure

all: $(HEX) $(PURE)

$(ELF): $(SRC) $(LDS)
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $(SRC)

$(HEX): $(ELF)
	$(OBJCOPY) -O verilog --verilog-data-width=4 $< $@
	@echo "✓ $(HEX) generado ($(shell wc -l < $(HEX)) líneas)"

$(PURE): $(HEX) convert_hex.py
	python3 convert_hex.py $(HEX) $(PURE)
	@echo "✓ $(PURE) generado ($(shell wc -l < $(PURE)) palabras)"

pure: $(PURE)

$(DUMP): $(ELF)
	$(OBJDUMP) -d $< > $@
	@echo "✓ Desensamblado en $(DUMP)"

dump: $(DUMP)
	@cat $(DUMP)

clean:
	rm -f $(ELF) $(HEX) $(PURE) $(DUMP)