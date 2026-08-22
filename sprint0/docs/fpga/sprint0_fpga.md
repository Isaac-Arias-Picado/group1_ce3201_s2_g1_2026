# Prototipado en FPGA — Validación Física
**Fecha:** 21 de agosto de 2026  

**Equipo:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez - 2025078641 

**Referencia:** Sprint 0 - Epic 3 - User Stories 3.1 3.2

---

## 1. Contexto y Hardware

La síntesis y validación se realizó sobre una tarjeta **Terasic DE10-Standard**, no una DE1-SoC como se asumía inicialmente. Esta corrección se verificó físicamente inspeccionando el chip principal en la placa.

- **Device correcto:** `5CSXFC6D6F31C6N` (Cyclone V SE)
- **Device incorrecto heredado del template:** `5CSEMA5F31C6` (corresponde a DE1-SoC)

Se corrigió la configuración del dispositivo en Quartus (`Assignments > Device`) antes de continuar con la asignación de pines.

---

### Voltaje de I/O (JP3)

Se inspeccionó físicamente el jumper **JP3**, que define el voltaje de los switches de usuario (SW0-SW9). Se confirmó que está posicionado en **3.3V** (que corresponde a los pines 7-8), no en el valor default de fábrica (2.5V, que corresponde a los pines 5-6). Por lo tanto, todos los switches se configuraron con I/O Standard `3.3-V LVTTL`, igual que los LEDs.

> **Fotografia 1:** Valor del voltaje de I/O
>
>![JP3 en 3.3V](./img/JP3_3.3V.jpg)
>
> *Figura 1: Estado del jumper JP3*

---

## 2. Asignación de Pines

El módulo `parity_checker_top` (que instancia `parity_checker_structural` o `parity_checker_behavioral` según la macro de compilación `STRUCTURAL`) fue mapeado a los siguientes pines físicos:

| Puerto del módulo | Señal física | Pin FPGA | I/O Standard |
|---|---|---|---|
| `data[0]` | SW0 | PIN_AB30 | 3.3-V LVTTL |
| `data[1]` | SW1 | PIN_Y27 | 3.3-V LVTTL |
| `data[2]` | SW2 | PIN_AB28 | 3.3-V LVTTL |
| `data[3]` | SW3 | PIN_AC30 | 3.3-V LVTTL |
| `p_even` | SW8 | PIN_AC29 | 3.3-V LVTTL |
| `p_odd` | SW9 | PIN_AA30 | 3.3-V LVTTL |
| `error_even` | LEDR0 | PIN_AA24 | 3.3-V LVTTL |
| `error_odd` | LEDR1 | PIN_AB23 | 3.3-V LVTTL |
| `valid` | LEDR2 | PIN_AC23 | 3.3-V LVTTL |

La asignación completa queda en [`quartus/parity_checker_top.qsf`](../../quartus/parity_checker_top.qsf).

Se detectó y corrigió una asignación redundante de I/O Standard aplicada al bus `data` completo (sin índice), que entraba en conflicto con las asignaciones individuales por bit y era descartada silenciosamente por el Fitter (`Warning 171167`). Se eliminó del `.qsf` para dejar la configuración limpia.

---

## 3. Síntesis

Se sintetizaron ambas implementaciones del módulo (alternando la macro `STRUCTURAL` en `Assignments > Settings > Compiler Settings > Verilog HDL Input > Verilog Macros`), ambas con resultado `Flow Status: Successful` y 0 errores.

---

### Uso de recursos lógicos (Fitter Resource Usage Summary)

| Recurso | Structural | Behavioral |
|---|---|---|
| Logic utilization (ALMs) | 3 / 41,910 (<1%) | 3 / 41,910 (<1%) |
| Combinational ALUTs | 4 | 4 |
| Dedicated logic registers | 0 | 0 |
| I/O pins | 9 / 499 (2%) | 9 / 499 (2%) |
| Difficulty packing design | Low | Low |

Ambas implementaciones son lógicamente equivalentes y el sintetizador las mapea a la misma cantidad de recursos físicos, siendo el resultado esperable debido a que ambas describen la misma función booleana, solo que con distinto nivel de abstracción en el código fuente.

> **Fotografia 2:** Uso de recursos en la implementación estructural
>
>![Uso de recursos en el caso estructural](./img/resource_usage_structural.png)
> *Figura 2: Tabla de uso de recursos al compilar la implementación estructural*
>

> **Fotografia 3:** Uso de recursos en la implementación de comportamiento
>
>![Uso de recursos en el caso de comportamiento](./img/resource_usage_behavioural.png)
>
> *Figura 3: Tabla de uso de recursos al compilar la implementación de comportamiento*

---

## 4. Timing

El módulo `parity_checker` es puramente combinacional (sin flip-flops, sin dominio de reloj), por lo que Quartus reporta por defecto `No clocks defined in design` y no genera restricciones de timing automáticas.

Para poder cuantificar el delay de propagación real del circuito, se creó un archivo de restricciones [`quartus/parity_checker_top.sdc`](../../quartus/parity_checker_top.sdc) definiendo un **reloj virtual de referencia** (100MHz / 10ns), utilizado únicamente como base de medición para el análisis estático de timing (STA), sin corresponder a ninguna señal física real del diseño:

```tcl
create_clock -name virtual_clk -period 10
set_input_delay 0 -clock virtual_clk [all_inputs]
set_output_delay 0 -clock virtual_clk [all_outputs]
```

### Resultado del análisis

```
Report Timing: Found 10 setup paths (0 violated). Worst case slack is 0.333
```

**Timing closure:** confirmado con **0 violaciones** en los 10 caminos combinacionales analizados, tanto para la implementación Structural como Behavioral.

| Camino (peor caso) | Data Delay |
|---|---|
| `p_even` → `valid` | 9.667 ns |

Este es el camino más profundo del diseño porque `valid` depende de la resolución previa de ambos grupos de paridad (`error_even` y `error_odd`), mientras que caminos más directos (por ejemplo `data[2]` → `error_even`) presentan delays menores (7.698 ns).

>**Fotografia 4:** Tiempos en el caso estructural
>
>![Tiempos en el caso estructural](./img/time_statistics_structural.png)
>
>*Figura 4: Reporte de tiempos al compilar la implementación estructural*

>**Fotografia 5:** Tiempos en el caso de comportamiento
>
>![Tiempos en el caso de comportamiento](./img/time_statistics_behavioural.png)
>
>*Figura 5: Reporte de tiempos al compilar la implementación de comportamiento* 

Reportes completos disponibles en `output_files/structural_sta.rpt` y `output_files/behavioral_sta.rpt`.

---

## 5. Validación Física

Se programó la placa DE10-Standard con el archivo `.sof` generado para cada implementación, y se verificó el comportamiento manipulando físicamente los switches SW0-SW3 (`data`), SW8 (`p_even`) y SW9 (`p_odd`), observando la respuesta de LEDR0 (`error_even`), LEDR1 (`error_odd`) y LEDR2 (`valid`).

### Caso 1 — Error de paridad impar

`data = 0000`, `p_even = 0`, `p_odd = 0`

- Grupo par (`data[2]`, `data[0]`, `p_even`): 0 unos → paridad par  → `error_even = 0`
- Grupo impar (`data[3]`, `data[1]`, `p_odd`): 0 unos → **no cumple paridad impar** → `error_odd = 1`

**Resultado:** LEDR1 encendido, LEDR0 y LEDR2 apagados.  Coincide en ambas implementaciones.

> **Fotografia 6:** Caso erróneo en implementación estructural
>
>![Prueba del script estructural con un caso erróneo](./img/structural_test_error_case.jpg)
>
> *Figura 6: Prueba de la FPGA utilizando un caso erróneo en la implementación estructural*

> **Fotografia 7:** Caso erróneo en implementación de comportamiento
>
>![Prueba del script de comportamiento con un caso erróneo](./img/behavioural_test_error_case.jpg)
>
> *Figura 7: Prueba de la FPGA utilizando un caso erróneo en la implementación de comportamiento*

### Caso 2 — Bus válido

`data = 0011`, `p_even = 1`, `p_odd = 0`

- Grupo par (`data[2]=0`, `data[0]=1`, `p_even=1`): 2 unos → paridad par  → `error_even = 0`
- Grupo impar (`data[3]=0`, `data[1]=1`, `p_odd=0`): 1 uno → paridad impar  → `error_odd = 0`

**Resultado:** LEDR2 (`valid`) encendido, LEDR0 y LEDR1 apagados.  Coincide en ambas implementaciones.

> **Fotografia 8:** Caso válido en implementación estructural
>
>![Prueba del script estructural con un caso válido](./img/structural_test_valid_case.jpg)
>
> *Figura 8: Prueba de la FPGA utilizando un caso válido en la implementación estructural*

> **Fotografia 9:** Caso válido en implementación de comportamiento
>
>![Prueba del script de comportamiento con un caso válido](./img/bahevioural_test_valid_case.jpg)
>
> *Figura 9: Prueba de la FPGA utilizando un caso válido en la implementación de comportamiento*

---

## 6. Archivos del Proyecto

- `quartus/parity_checker_top.qpf` — proyecto Quartus
- `quartus/parity_checker_top.qsf` — asignación de pines y configuración de dispositivo
- `quartus/parity_checker_top.sdc` — restricciones de timing (reloj virtual)
- `quartus/post_flow.tcl` — script post-compilación
- `output_files/*_flow.rpt`, `*_map.rpt`, `*_sta.rpt` — reportes de síntesis y timing

---

**Elaborado por:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez - 2025078641  
**Fecha de entrega:** 21 de agosto de 2026  
**Versión:** 1.0
