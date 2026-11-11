import argparse
import socketserver
import time

IMEM_BASE, IMEM_END       = 0x00000, 0x01FFC
IMG_IN_BASE, IMG_IN_END   = 0x10000, 0x1FFFC
IMG_OUT_BASE, IMG_OUT_END = 0x20000, 0x2FFFC
HIST_BASE, HIST_END       = 0x30000, 0x303FC
LEDR, HEX                 = 0x40000, 0x40004
CTRL, STATUS              = 0x50000, 0x50004
TIMER_LIMIT, THRESHOLD    = 0x50008, 0x5000C
IMG_SIZE                  = 0x50010
BRIDGE_STATUS             = 0xFFFFFFF0


def region(addr):
    """Misma función que el bloque de decodificación del router."""
    if IMEM_BASE <= addr <= IMEM_END:       return "imem"
    if IMG_IN_BASE <= addr <= IMG_IN_END:   return "img_in"
    if IMG_OUT_BASE <= addr <= IMG_OUT_END: return "img_out"
    if HIST_BASE <= addr <= HIST_END:       return "hist"
    if addr in (LEDR, HEX):                 return "ledhex"
    if addr in (CTRL, STATUS, TIMER_LIMIT, THRESHOLD, IMG_SIZE): return "ctrl"
    return None # no mapeada -> RAZ/WI

class MockFPGA:
    def __init__(self, run_time, force_timeout):
        self.mem = {}                 # dirección -> valor (lo no escrito vale 0)
        self.run_time = run_time      # segundos que tarda el firmware
        self.force_timeout = force_timeout
        self.busy = False
        self.done = False
        self.timeout = False
        self.finish_at = 0.0
        self.ignored = 0              # escrituras descartadas por permisos

    def _update(self):
        """Si el firmware ya terminó, publicar los resultados."""
        if self.busy and time.monotonic() >= self.finish_at:
            self._run_firmware()
            self.busy = False
    
    def write(self, addr, data):
        self._update()
        reg = region(addr)

        allowed = (
            (reg == "imem"   and not self.busy) or      # solo con el CPU inactivo
            reg == "img_in" or
            reg == "ledhex" or
            (reg == "ctrl" and addr != STATUS)          # STATUS es RO para el host
        )
        if not allowed:
            self.ignored += 1
            print(f"[mock] WI: escritura ignorada en 0x{addr:05X} (región={reg}, busy={self.busy})")
            return

        if addr == CTRL:
            self._ctrl(data)
            return                                      # CTRL no guarda valor: son pulsos
        self.mem[addr] = data

    def _ctrl(self, data):
        if data & 0x2:                                  # soft reset
            self.busy = self.done = self.timeout = False
            print("[mock] soft reset")
        elif data & 0x1:                                # START
            if not any(region(a) == "imem" for a in self.mem):
                print("[mock] AVISO: START sin firmware cargado; el CPU no va a terminar")
                self.busy = True
                self.finish_at = float("inf")           # igual que la FPGA: nunca llega done
                return
            self.busy = True
            self.done = self.timeout = False
            self.finish_at = time.monotonic() + self.run_time
            print(f"[mock] START: img_size={self.mem.get(IMG_SIZE, 0)}, "
                  f"threshold={self.mem.get(THRESHOLD, 0)}")

    def _run_firmware(self):
        size = self.mem.get(IMG_SIZE, 0)
        th = self.mem.get(THRESHOLD, 0)
        hist = [0] * 256

        # Con --timeout solo se binariza la mitad
        limit_c = size // 2 if self.force_timeout else size

        for i in range(size):
            p = self.mem.get(IMG_IN_BASE + 4 * i, 0) & 0xFF
            hist[p] += 1
            if i < limit_c:
                self.mem[IMG_OUT_BASE + 4 * i] = 255 if p >= th else 0

        for k in range(256):
            self.mem[HIST_BASE + 4 * k] = hist[k]

        if self.force_timeout:
            self.timeout = True
            print("[mock] TIMEOUT simulado")
        else:
            self.done = True
            print(f"[mock] done: {size} píxeles, suma del histograma = {sum(hist)}")


    def read(self, addr):
        self._update()
        if addr == BRIDGE_STATUS:
            return 0                                    # puente libre, sin overrun
        if addr == STATUS:
            return (int(self.timeout) << 2) | (int(self.done) << 1) | int(self.busy)
        if addr == CTRL:
            return 0
        if region(addr) is None:
            return 0                                    # RAZ
        return self.mem.get(addr, 0)

class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        print(f"[mock] cliente conectado: {self.client_address}")
        for raw in self.rfile:                          # una línea por comando
            parts = raw.decode().strip().split()
            if not parts:
                continue
            if parts[0] == "WRITE" and len(parts) == 3:
                self.server.fpga.write(int(parts[1], 2), int(parts[2], 2))
            elif parts[0] == "READ" and len(parts) == 2:
                value = self.server.fpga.read(int(parts[1], 2))
                self.wfile.write(f"{value:08X}\n".encode())
            else:
                print(f"[mock] comando desconocido: {parts}")
        print(f"[mock] cliente desconectado; escrituras ignoradas: {self.server.fpga.ignored}")


def main():
    parser = argparse.ArgumentParser(description="Mock del servidor TCL vJTAG")
    parser.add_argument("--port", type=int, default=2540)
    parser.add_argument("--run-time", type=float, default=0.5,
                        help="segundos que tarda el firmware en terminar")
    parser.add_argument("--timeout", action="store_true",
                        help="simular que salta el TIMER_LIMIT")
    args = parser.parse_args()

    socketserver.TCPServer.allow_reuse_address = True
    with socketserver.TCPServer(("localhost", args.port), Handler) as server:
        server.fpga = MockFPGA(args.run_time, args.timeout)
        print(f"[mock] escuchando en localhost:{args.port}")
        server.serve_forever()


if __name__ == "__main__":
    main()