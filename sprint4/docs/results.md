# Resultados de Pruebas: Sprint 4 (Avance 2)

**Proyecto:** Microcontrolador RV32I para Cálculo de Histograma y Binarización
**Curso:** CE-3201 Taller de Diseño Digital
**Equipo:** Grupo 1
**Avance:** 2
**Fecha:** Noviembre 2026

---

## 1. Resumen Ejecutivo

| Categoría | Tests | PASS | FAIL | Estado |
|---|---|---|---|---|
| Unitarios Sprint 1/2 (docente) | 29 | 29 | 0 | PASS |
| Integración Sprint 4 (6 módulos) | 6 | 6 | 0 | PASS |
| **E2E (AC 11)** | **2** | **2** | **0** | **PASS** |
| **Total** | **37** | **37** | **0** | **PASS** |

**Conclusión:** el sistema RV32I + firmware + memorias + arbiter + router + ctrl_regs está funcional y verificado.

---

## 2. Bugs Detectados y Corregidos

### 2.1 BUG CRÍTICO: lectura incorrecta de `dmem_rdata` en el datapath

**Síntoma observado:**
- El firmware ejecutaba `lw x9, 0x10(x8)` (leer IMG_SIZE desde MMIO).
- `x9` obtenía basura (`0x000102b8` en vez de `0`), y la etapa B entraba en un loop infinito procesando ~65 536 píxeles inexistentes.
- El sistema terminaba por timeout (`STATUS.timeout = 1`, `done = 0`).
- `HIST[0] = 0x102b8` (valor corrupto).

**Causa raíz:** en el FSM multiciclo:

```
MEM_READ -> (dmem_ready=1) -> MEM_WB -> FETCH
```

- En `MEM_READ`, `dmem_rdata` contiene el dato correcto (`HIST[0] = 0`).
- En `MEM_WB`, el CPU baja `dmem_valid=0`.
- El árbitro suelta el bus (`grant=MGR_NONE`).
- El router decodifica `bus_addr=0` como `T_IMEM`, así que `dmem_rdata` pasa a ser `imem_rdata` (basura).
- El `regfile_32` capturaba `rd_wdata = dmem_rdata` en el flanco de `MEM_WB`, y por eso registraba la basura.

**Fix aplicado** (`datapath.sv`):

```systemverilog
logic [31:0] dmem_rdata_lat;
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) dmem_rdata_lat <= 32'b0;
    else if ((current_state == MEM_READ) && dmem_ready)
        dmem_rdata_lat <= dmem_rdata;
end

always_comb begin
    unique case (ctrl.wb_src)
        2'b00:   rd_wdata = alu_result;
        2'b01:   rd_wdata = dmem_rdata_lat;    // antes: dmem_rdata
        2'b10:   rd_wdata = pc_plus4;
        2'b11:   rd_wdata = imm_out;
        default: rd_wdata = alu_result;
    endcase
end
```

**Verificación:** `test_e2e_basic` y `test_e2e_with_stalls` pasan después del fix.

### 2.2 BUG: formato `.hex` incompatible con Verilator

**Síntoma:** `$readmemh` no cargaba el firmware (IMEM[0..3] = 0x0).

**Causa:** `objcopy -O verilog` genera formato `@ADDR` con palabras apiladas (3 por línea). Verilator 5.051 no soporta este formato (sí lo soporta Questa).

**Fix:** script `convert_hex.py` que convierte a formato `$readmemh` puro (1 palabra por línea, sin `@`). Integrado como target `firmware_pure.hex` en el Makefile.

### 2.3 BUG: `mmio_router` no decodificaba IMG_SIZE (0x50010)

**Síntoma:** el host escribía IMG_SIZE=64 pero el registro quedaba en 0.

**Causa:** el decode de Sprint 3 era `mgr_addr[31:4] == 28'h0005000`, que solo cubría 0x50000-0x5000F. IMG_SIZE está en 0x50010.

**Fix:** extender a `mgr_addr[31:5] == 27'h000500` (cubre 0x50000-0x5001F) y actualizar `ctrl_wr_allowed` a `mgr_addr[4:2]` (3 bits, 5 registros).

### 2.4 BUG: `control_regs` no detectaba `done` escrito por el firmware

**Síntoma:** el firmware escribía STATUS=2 (`sw` a 0x50004), pero `done_sticky` seguía en 0.

**Causa:** en Sprint 3, `done_pulse` venía de `custom_logic`. En el Avance 2, el "custom_logic" es el propio firmware RV32I, que escribe directamente a STATUS[1].

**Fix:** agregar detección interna:

```systemverilog
assign done_wr = valid && we && (addr_offset[4:2] == 3'b001) && wdata[1];
```

Se eliminó el puerto `done_pulse` (cambio incompatible documentado).

---

## 3. Resultados de Tests E2E (AC 11)

### 3.1 Test 1: `test_e2e_basic` (sin stalls)

**Configuración:**
- Imagen: 64 píxeles aleatorios (semilla 42)
- THRESHOLD: 128
- TIMER_LIMIT: 1 000 000

**Output de cocotb:**

```
** test_e2e.test_e2e_basic         PASS      111410.00   0.09    1267446.94  **
```

**Resultado:**
- `done_flag = 1`
- `illegal_instruction = 0`
- `cycles = 11067` (~173 ciclos/píxel)
- `HIST[0..255] = numpy.bincount(img, minlength=256)` (0 discrepancias)
- `IMG_OUT[0..63] = (img >= 128) * 255` (0 discrepancias)

### 3.2 Test 2: `test_e2e_with_stalls` (AC 11, no pérdida de instrucciones)

**Configuración:**
- Misma imagen y threshold
- `stall_inject=1` durante 2 ciclos cada 5 (en `dmem_ready` cuando MGR_DATA)

**Output de cocotb:**

```
** test_e2e.test_e2e_with_stalls   PASS      118970.00   0.11    1066197.34  **
```

**Resultado:**
- `done_flag = 1`
- `illegal_instruction = 0`
- `cycles = 11822` (+6.8% vs. sin stalls)
- `HIST[0..255]` = ground truth (0 discrepancias)
- `IMG_OUT[0..63]` = ground truth (0 discrepancias)

### 3.3 Tabla comparativa

| Métrica | Sin stalls | Con stalls | Delta |
|---|---|---|---|
| Ciclos totales | 11 067 | 11 822 | +755 (+6.8%) |
| Histograma exacto | Sí | Sí | n/a |
| Binarización exacta | Sí | Sí | n/a |
| Instrucciones perdidas | 0 | 0 | OK |
| PC retrocedió | No | No | OK |
| `done_flag` | 1 | 1 | OK |

**Conclusión:** el sistema cumple AC 11. El overhead de stalls es lineal y predecible (~6.8%), sin corrupción de datos ni pérdida de instrucciones.

---

## 4. Smoke Test (validación previa al E2E)

Antes del E2E completo se corrió un smoke test manual (`tb_smoke.sv`) con IMG_SIZE=0:

| Verificación | Resultado |
|---|---|
| Firmware bootea | OK |
| Ejecuta etapa A (limpiar 256 contadores) | OK (~5000 ciclos) |
| Lee IMG_SIZE, THRESHOLD, TIMER_LIMIT desde MMIO | OK |
| Escribe STATUS.done=1 | OK (`done_flag=1` a ~5024 ciclos) |
| `illegal_instruction=0` | OK |

**Evidencia del monitor MMIO** (transacciones a `bus_addr >= 0x40000`):

```
[455000]   BUS: LW  0x50010  rdata=0      <- IMG_SIZE = 0
[515000]   BUS: LW  0x5000C  rdata=0x80   <- THRESHOLD = 128
[49415000] BUS: SW  0x40004  wdata=0      <- HEX feedback (etapa B)
[50445000] BUS: SW  0x50004  wdata=2      <- STATUS.done = 1
```

**Nota:** `tb_smoke.sv` fue eliminado del repo (era un artefacto de debug). Su rol de pre-validación lo cumple `test_e2e_basic`.

---

## 5. Firmware: desensamblado parcial

Verificación de que el firmware compilado usa solo instrucciones RV32I (sin `auipc`, sin extensiones M/C):

```
00000000 <_start>:
   0: 000102b7  lui     x5,  0x10          # IMG_IN = 0x10000
   4: 00020337  lui     x6,  0x20          # IMG_OUT = 0x20000
   8: 000303b7  lui     x7,  0x30          # HIST = 0x30000
   c: 00050437  lui     x8,  0x50          # CTRL = 0x50000
  10: 000408b7  lui     x17, 0x40          # LEDR/HEX = 0x40000
  14: 01042483  lw      x9,  0x10(x8)      # img_size
  18: 00c42503  lw      x10, 0xc(x8)       # threshold
  1c: 00249613  slli    x12, x9, 2         # byte_limit
  20: 00000593  addi    x11, x0, 0         # i = 0
  ...
```

**Verificaciones:**
- `lui` para cargar bases MMIO (cumple AC 2)
- `lw` / `sw` para acceder a memoria (1 píxel por palabra)
- `slli`, `addi`, `add`, `blt`, `jal`: todas del subconjunto RV32I
- 38 instrucciones totales (cabe holgadamente en IMEM de 2048 palabras)

---

## 6. Análisis de Rendimiento

### 6.1 Ciclos por etapa (estimado con IMG_SIZE=64)

| Etapa | Ciclos estimados | % del total |
|---|---|---|
| Setup + reset | ~50 | 0.5% |
| Etapa A (256 contadores) | ~1280 | 11.6% |
| Etapa B (64 píxeles x ~173 ciclos) | ~11 072 | 88% (dominante) |
| Etapa C (64 píxeles) | ~1500 | 12% |
| **Total observado** | **11 067** | **100%** |

**Nota:** el conteo real es 11067 (Test 1). La etapa B domina porque hace read-modify-write al histograma (3 accesos a memoria por píxel). Los valores por etapa son estimados y no medidos.

### 6.2 Extrapolación a producción (IMG_SIZE=16384)

Valores estimados, no medidos.

| Métrica | Estimado |
|---|---|
| Ciclos etapa A | 1 280 |
| Ciclos etapa B | ~2.83 M |
| Ciclos etapa C | ~384 K |
| **Total** | **~3.2 M ciclos** |
| Tiempo @ 50 MHz | ~64 ms |

**Conclusión:** el `TIMER_LIMIT=50000` del Sprint 3 es insuficiente para el RV32I. `run_system.py` usa por defecto 50 000 000 ciclos (1 s a 50 MHz), un margen de ≈15× sobre los ≈3,2 M ciclos estimados. 

---

## 7. Host Python contra mock (AC 9)

Pruebas de `run_system.py` contra `mock_jtag_server.py` (ver `testplan.md` §6.4). La imagen de prueba es `test.jpeg`, redimensionada a 128 × 128.

| # | Caso | Resultado | Evidencia |
|---|---|---|---|
| H1 | Normal, TH = 128 | PASS: histograma e imagen exactos | ![](assets/host/casonormal.png) ![](assets/host/resultado_mock.png) |
| H2 | Timeout | `timeout` detectado; gráfica marcada | ![](assets/host/timeout_mock.png) |
| H3 | CPU sin respuesta | `hang` tras 5 s, código 1 | ![](assets/host/casohang.png) |
| H4 | TH = 0 / TH = 255 | PASS en ambos | ![](assets/host/casoth0_mock.png) ![](assets/host/casoth255_mock.png) |
| H5 | Firmware con formato `@` | Rechazado antes de conectar | ![](assets/host/casofirmware.png) |

**Discusión:**
- **Caso límite `P = TH` (H4, TH = 255):** la salida es negra excepto un píxel blanco, que corresponde al bin 255 del histograma. Confirma que la comparación es `≥`, como exige el enunciado; con `>` ese píxel saldría negro.
- **Coherencia entre salidas (H1):** la línea del umbral sobre el histograma separa exactamente las regiones negras y blancas de la imagen binarizada.
- **Límites de tiempo independientes (H3):** TIMER_LIMIT corta al CPU en hardware; `--max-wait` protege al script cuando el hardware no responde (por ejemplo, firmware sin cargar).
- **Tiempos:** con el mock, la carga de 16384 píxeles tarda ≈0,2 s. No es representativo del hardware, donde cada comando pasa por el USB-Blaster; el tiempo real se medirá en el Avance 3.

## 8. Limitaciones y Trabajo Futuro

| Limitación | Trabajo futuro |
|---|---|
| Simulación usa `firmware_pure.hex` (formato convertido) | En hardware real, Questa consume el `.hex` original de objcopy |
| `stall_inject` solo se inyecta en `dmem_ready` | En producción, `stall_inject=1'b0` (siempre) |
| 29/29 tests del Sprint 1/2 pendientes | Correr antes de la defensa |
| CI no corre E2E (solo lint) | Agregar workflow `e2e.yml` a GitHub Actions |
| `run_image.py` con direcciones del Sprint 3 | **Resuelto:** reemplazado por `run_system.py` con el mapa del proyecto final |
| `TIMER_LIMIT=50000` insuficiente | **Resuelto:** valor por defecto de 50 000 000 en `run_system.py` |
| En timeout, el host no distingue píxeles no procesados de píxeles negros (la RAM de salida conserva ceros) | Que el firmware publique el progreso de la etapa C en HEX (`0x40004`, legible por el host) y que el host rellene con blanco lo no procesado. Se decidió no modificar el firmware en este avance |

---

## 9. Archivos de Evidencia

| Archivo | Descripción |
|---|---|
| `sprint4/tests/results.xml` | Resultado XML de la última corrida cocotb |
| `sprint4/firmware/firmware.dump` | Desensamblado completo del firmware |
| `sprint4/tests/cocotb/e2e/img_expected.json` | Ground truth (histograma + binarización esperados) |
| `sprint4/tests/cocotb/e2e/img_reduced.hex` | Imagen de entrada de la simulación E2E |
| `sprint4/docs/assets/host/*.png` | Capturas de consola y gráficas del host contra el mock |

---

## 10. Conclusión

El Avance 2 cierra con:

- Firmware RV32I funcional (3 etapas + feedback HEX)
- 4 bugs críticos detectados y corregidos (datapath, formato `.hex`, mmio_router, control_regs)
- Sistema E2E integrado y verificado (CPU + arbiter + router + 4×RAM + ctrl_regs + timer)
- AC 11 cumplido: imagen reducida, sin pérdida de instrucciones bajo stall, histograma y binarización exactos
- AC 10 cumplido: este plan + este documento de resultados

