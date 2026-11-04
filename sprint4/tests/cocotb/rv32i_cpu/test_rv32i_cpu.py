import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge, Timer

CLK_PERIOD_NS = 10
BUS_LATENCY = 2 # Simulamos que la memoria tarda 2 ciclos en responder

# Programa de prueba:
# 1. addi x1, x0, 5  -> x1 = 5 (0x00500093)
# 2. sw   x1, 0(x0)  -> Mem[0] = 5 (0x00102023)
# 3. jal  x0, 0      -> Loop infinito (0x0000006F)
PROGRAM = {
    0x00: 0x00500093,
    0x04: 0x00102023,
    0x08: 0x0000006F
}

class BusResponder:
    def __init__(self, dut, program):
        self.dut = dut
        self.program = program
        self.dmem_writes = [] # Aquí guardamos las escrituras para verificar
        self.imem_pending = None
        self.dmem_pending = None

    async def run_imem(self):
        while True:
            await FallingEdge(self.dut.clk)
            self.dut.imem_ready.value = 0
            
            if int(self.dut.imem_valid.value) == 1 and self.imem_pending is None:
                self.imem_pending = int(self.dut.imem_addr.value)
                await Timer(BUS_LATENCY * CLK_PERIOD_NS, unit="ns")
                if self.imem_pending is not None:
                    self.dut.imem_rdata.value = self.program.get(self.imem_pending, 0)
                    self.dut.imem_ready.value = 1
                    await RisingEdge(self.dut.clk)
                    self.imem_pending = None

    async def run_dmem(self):
        while True:
            await FallingEdge(self.dut.clk)
            self.dut.dmem_ready.value = 0
            
            if int(self.dut.dmem_valid.value) == 1 and self.dmem_pending is None:
                addr = int(self.dut.dmem_addr.value)
                we   = int(self.dut.dmem_we.value)
                wdata = int(self.dut.dmem_wdata.value)
                self.dmem_pending = (addr, we, wdata)
                await Timer(BUS_LATENCY * CLK_PERIOD_NS, unit="ns")
                if self.dmem_pending is not None:
                    if we == 1:
                        self.dmem_writes.append((addr, wdata))
                    self.dut.dmem_rdata.value = 0 # No probamos lw en este smoke test
                    self.dut.dmem_ready.value = 1
                    await RisingEdge(self.dut.clk)
                    self.dmem_pending = None

    def start(self):
        cocotb.start_soon(self.run_imem())
        cocotb.start_soon(self.run_dmem())

@cocotb.test()
async def test_smoke_addi_sw(dut):
    """Prueba integración: addi + sw con latencia de bus."""
    # 1. Iniciar reloj
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())

    # 2. Inicializar señales
    dut.reset.value = 1
    dut.imem_ready.value = 0
    dut.imem_rdata.value = 0
    dut.dmem_ready.value = 0
    dut.dmem_rdata.value = 0

    # 3. Crear el modelo de memoria
    model = BusResponder(dut, PROGRAM)

    # 4. Mantener reset por 3 ciclos
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.reset.value = 0
    await RisingEdge(dut.clk)

    # 5. Arrancar el modelo de memoria
    model.start()

    # 6. Esperar hasta que se complete la instrucción 'sw'
    timeout_cycles = 100
    for _ in range(timeout_cycles):
        await RisingEdge(dut.clk)
        if len(model.dmem_writes) > 0:
            break

    # 7. Verificar resultados
    assert len(model.dmem_writes) > 0, "El CPU no realizó ninguna escritura a memoria (timeout)"
    
    addr, data = model.dmem_writes[0]
    assert addr == 0x00, f"Dirección de escritura incorrecta: 0x{addr:08x}"
    assert data == 5,    f"Dato de escritura incorrecto: {data}"

@cocotb.test()
async def test_stall_instruction_bus(dut):
    """Verifica que el CPU no avance si imem_ready=0 (Stall de Instrucciones)."""
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())

    dut.reset.value = 1
    dut.imem_ready.value = 0
    dut.imem_rdata.value = 0x00500093
    dut.dmem_ready.value = 0

    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.reset.value = 0
    await RisingEdge(dut.clk)

    # 1) Durante stall: PC no avanza, valid se mantiene alto
    for _ in range(5):
        await RisingEdge(dut.clk)
        assert int(dut.imem_addr.value) == 0, "PC avanzó a pesar del stall"
        assert int(dut.imem_valid.value) == 1, "valid debe mantenerse en 1"

    # 2) Liberar bus y esperar hasta que PC avance (con timeout)
    dut.imem_ready.value = 1
    for _ in range(20):
        await RisingEdge(dut.clk)
        if int(dut.imem_addr.value) != 0:
            break
        # imem_ready solo se necesita 1 ciclo para que el fetch termine
        dut.imem_ready.value = 0

    assert int(dut.imem_addr.value) != 0, "PC no avanzó tras completar el fetch y la instrucción"