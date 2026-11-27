# Makefile — Firmware RV32I (CE-3201, Avance 2)
# Uso:
#   make           → compila firmware y firmware_sin_hist (.hex y _pure.hex)
#   make pure      → solo los _pure.hex (formato $readmemh)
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

# firmware: programa completo. firmware_sin_hist: solo binarizacion (paso a paso)
NAMES   := firmware firmware_sin_hist
LDS     := firmware.ld
HEX     := $(NAMES:%=%.hex)
PURE    := $(NAMES:%=%_pure.hex)
DUMP    := $(NAMES:%=%.dump)
ELF     := $(NAMES:%=%.elf)

CFLAGS  := -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles \
           -ffreestanding -fno-builtin -O2 -Wall
LDFLAGS := -T $(LDS)

.PHONY: all clean dump pure
.SECONDARY: $(ELF)

all: $(HEX) $(PURE)

%.elf: %.s $(LDS)
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $<

%.hex: %.elf
	$(OBJCOPY) -O verilog --verilog-data-width=4 $< $@
	@echo "$@ generado ($$(wc -l < $@) líneas)"

%_pure.hex: %.hex convert_hex.py
	python3 convert_hex.py $< $@
	@echo "$@ generado ($$(wc -l < $@) palabras)"

pure: $(PURE)

%.dump: %.elf
	$(OBJDUMP) -d $< > $@
	@echo "Desensamblado en $@"

dump: $(DUMP)
	@cat $(DUMP)

clean:
	rm -f $(ELF) $(HEX) $(PURE) $(DUMP)
