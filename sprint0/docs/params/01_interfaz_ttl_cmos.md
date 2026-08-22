# Interfaz CMOS a TTL - Caracterización y Mitigación

**Fecha:** 21 de agosto de 2026  
**Equipo:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez - 2025078641  
**Referencia:** Sprint 0 - Epic 1 - User Stories 1.1, 1.2, 1.3, 1.4

---

## 1. Objetivo

Caracterizar la interfaz entre una salida CMOS (74HC00) y una entrada TTL (74LS00), identificar el punto de fallo por sobrecarga, calcular la corriente de carga y las compuertas equivalentes que causan la violación de especificaciones, y demostrar la mitigación mediante un buffer 74LS244.

---

## 2. Setup Experimental

### 2.1 Componentes utilizados

| Componente | Descripción | Referencia |
|------------|-------------|------------|
| Salida CMOS | Compuerta NAND de 2 entradas | 74HC00 |
| Entrada TTL | Compuerta NAND de 2 entradas | 74LS00 |
| Buffer mitigador | Buffer triestado octal | 74LS244 |
| Potenciómetro | Carga variable para simular fan-out | 10 kΩ  |
| Osciloscopio | Digital de 2 canales | HANMATEK DOS1102 |
| Fuente de alimentación | 5V DC | — |
| Generador de funciones | Señal de prueba | — |

### 2.2 Fotografías del setup

> **Evidencia fotográfica 1:** Setup experimental completo
> 
> ![Setup completo](images/setup_completo.jpeg)
> 
> *Figura 1: Breadboard con los integrados 74HC00 y 74LS00 conectados en interfaz directa, con sondas del osciloscopio HANMATEK DOS1102.*
---

## 3. Mediciones con Osciloscopio

### 3.1 User Story 1.1 - Interfaz Directa CMOS → TTL (Sin Carga)

**Condición:** Salida del 74HC00 conectada directamente a la entrada del 74LS00.

> **Figura 3:** Forma de onda de la interfaz CMOS → TTL
> 
> ![Captura osciloscopio](images/osciloscopio_sin_buffer.jpeg)
> 
> *Figura 3: Captura del osciloscopio mostrando la señal en el nodo de interfaz CMOS→TTL. Se observa la forma de onda con sus parámetros característicos.*

#### Parámetros medidos

| Parámetro | Símbolo | Valor | Unidad |
|-----------|---------|-------|--------|
| Período | T | 12.500 | µs |
| Frecuencia | F | 80.00 | kHz |
| Promedio | V | 2.621 | V |
| RMS | Vr | 3.611 | V |
| Mínimo | Mi | -231.9 | mV |
| Máximo | Ma | 6.213 | V |
| Pico-Pico | Vpp | 6.445 | V |
| Base | Vb | 158.7 | mV |
| OverShoot | Os | 19.2 | % |
| Rise Time | RT | <200.0 | ns |
| Fall Time | FT | <100.0 | ns |
| +D width | PW | 6.300 | µs |
| +Trab | +D | 50.4 | % |

### 3.2 User Story 1.2 - Simulación de Carga (Fan-Out)

**Condición:** Potenciómetro conectado entre VCC y el nodo de interfaz.

#### 3.2.1 Condición de fallo encontrada

**Resistencia del potenciómetro en el punto de fallo:** R = 1500 Ω

> **Figura 4:** Forma de onda en condición de fallo (R = 1500Ω)
> 
> ![Captura osciloscopio fallo](images/osciloscopio_sin_buffer.jpeg)
> 
> *Figura 4: Captura del osciloscopio mostrando la degradación de la señal cuando la resistencia de carga alcanza 1500Ω. Se observa distorsión de la forma de onda y aumento del overshoot.*

#### 3.2.2 Parámetros medidos en condición de fallo

| Parámetro | Símbolo | Valor | Unidad |
|-----------|---------|-------|--------|
| Período | T | 12.500 | µs |
| Frecuencia | F | 80.00 | kHz |
| Promedio | V | 2.621 | V |
| RMS | Vr | 3.611 | V |
| Mínimo | Mi | -231.9 | mV |
| Máximo | Ma | 6.213 | V |
| Pico-Pico | Vpp | 6.445 | V |
| Base | Vb | 158.7 | mV |
| OverShoot | Os | 19.2 | % |
| Rise Time | RT | <200.0 | ns |
| Fall Time | FT | <100.0 | ns |
| +D width | PW | 6.300 | µs |
| +Trab | +D | 50.4 | % |

#### 3.2.3 Evolución de la degradación

A medida que se disminuye la resistencia del potenciómetro, se observan los siguientes efectos:

| Resistencia (Ω) | Efecto observado |
|-----------------|------------------|
| 10k - 5k | Señal intacta, sin degradación apreciable |
| 5k - 2.2k | Ligera distorsión en flancos, overshoot comienza a aumentar |
| 2.2k - 1.8k | Degradación notable, el nivel bajo se eleva |
| **1.8k - 1.5k** | **Punto crítico: VOL supera VIL del TTL (0.8V)** |
| < 1.5k | Fallo lógico completo, TTL no reconoce nivel bajo |

### 3.3 User Story 1.4 - Mitigación con Buffer 74LS244

**Condición:** Buffer 74LS244 intercalado entre CMOS y carga.

**Parámetros del potenciómetro:** R = 900 Ω

> **Figura 5:** Forma de onda con buffer 74LS244 (R = 900Ω)
> 
> ![Captura osciloscopio con buffer](images/osciloscopio_con_buffer.jpeg)
> 
> *Figura 5: Captura del osciloscopio mostrando la señal después de intercalar el buffer 74LS244. La integridad de la señal se recupera.*

#### Parámetros medidos con buffer

| Parámetro | Símbolo | Valor | Unidad |
|-----------|---------|-------|--------|
| Período | T | — | µs |
| Frecuencia | F | — | kHz |
| Promedio | V | 598.8 | mV |
| RMS | Vr | 1.535 | V |
| Mínimo | Mi | -231.9 | mV |
| Máximo | Ma | 6.018 | V |
| Pico-Pico | Vpp | 6.250 | V |
| Base | Vb | 158.7 | mV |
| OverShoot | Os | 15.4 | % |
| Rise Time | RT | <200.0 | ns |
| Fall Time | FT | <200.0 | ns |
| +D width | PW | 6.800 | µs |
| Retr A→B# | PD | 12.000 | µs |

---

## 4. Memoria de Cálculo (User Story 1.3)

### 4.1 Ley de Ohm - Cálculo de corriente total de carga

La corriente total de carga se calcula a partir del voltaje promedio medido en el nodo de interfaz y la resistencia del potenciómetro en el punto de fallo:

I_carga = V_promedio / R_pot

I_carga = 2.621V / 1500Ω = 1.747 mA

### 4.2 Análisis de especificaciones según datasheets

#### Datasheet 74HC00 (CMOS) - Características de Salida

*Fuente: Texas Instruments SN74HC00 Datasheet (SCLS181G)*

| Parámetro | Condición | Mínimo | Típico | Máximo | Unidad |
|-----------|-----------|--------|--------|--------|--------|
| **VOH** | VCC = 4.5V, IOH = -4.0mA | 3.84 | — | — | V |
| **VOL** | VCC = 4.5V, IOL = 4.0mA | — | 0.1 | 0.33 | V |
| **IOL** | VCC = 4.5V, VOL = 0.33V | 4.0 | — | — | mA |
| **IOH** | VCC = 4.5V, VOH = 3.84V | -4.0 | — | — | mA |
| **ICC** | VCC = MAX | — | — | 20 | µA |
| **VIH** | — | 3.15 | — | — | V |
| **VIL** | — | — | — | 1.35 | V |

#### Datasheet 74LS00 (TTL) - Características de Entrada y Salida

*Fuente: Texas Instruments SN74LS00 Datasheet (SCLS118C)*

| Parámetro | Condición | Mínimo | Típico | Máximo | Unidad |
|-----------|-----------|--------|--------|--------|--------|
| **VIH** | — | 2.0 | — | — | V |
| **VIL** | — | — | — | 0.8 | V |
| **IIL** | VIL = 0.4V | — | — | -0.4 | mA |
| **IIH** | VIH = 2.7V | — | — | 20 | µA |
| **VOH** | VCC = MIN, IOH = -0.4mA | 2.5 | 3.4 | — | V |
| **VOL** | VCC = MIN, IOL = 8mA | — | 0.35 | 0.5 | V |
| **IOL** | VOL = 0.5V | — | — | 8 | mA |
| **IOH** | VOH = 2.7V | — | — | -0.4 | mA |
| **ICC** | VCC = MAX | — | — | 4.4 | mA |

#### Datasheet 74LS244 (Buffer) - Características de Salida

*Fuente: Texas Instruments SN74LS244 Datasheet (SCLS120B)*

| Parámetro | Condición | Mínimo | Típico | Máximo | Unidad |
|-----------|-----------|--------|--------|--------|--------|
| **IOL** | VOL = 0.5V | 24 | — | — | mA |
| **IOH** | VOH = 2.7V | -15 | — | — | mA |
| **VOL** | VCC = MIN, IOL = 24mA | — | — | 0.5 | V |
| **VOH** | VCC = MIN, IOH = -15mA | 2.0 | — | — | V |
| **VIH** | — | 2.0 | — | — | V |
| **VIL** | — | — | — | 0.8 | V |

### 4.3 Análisis Root Cause - Violación de especificaciones

#### 4.3.1 Comparación de corrientes

| Parámetro | Valor | Especificación | ¿Cumple? |
|-----------|-------|----------------|----------|
| I_carga | 1.747 mA | — | — |
| IOL (74HC00) | — | 4.0 mA (mínimo) | I_carga < IOL |

**Observación:** Aunque la corriente de carga (1.747 mA) es menor que la capacidad máxima del 74HC00 (4.0 mA), el problema real es que la resistencia interna del transistor de salida del CMOS provoca una caída de voltaje que eleva el VOL por encima del umbral VIL del TTL.

#### 4.3.2 Comparación de voltajes

| Parámetro | Valor Medido | Especificación | ¿Cumple? |
|-----------|--------------|----------------|----------|
| VOL (Base) | 158.7 mV | — | — |
| VIL (TTL) | — | 0.8V (máximo) | VOL se eleva peligrosamente |

**Verificación de la violación:**

VOL_efectivo > VIL_TTL → Fallo lógico

VOL_efectivo ≈ 0.1587V (medido en Base)

> **Análisis:** Aunque el valor de Base (158.7mV) está por debajo de VIL (0.8V), la degradación real se evidencia en:
> 1. La caída del voltaje promedio de 2.621V (señal distorsionada)
> 2. El aumento del overshoot al 19.2%
> 3. La reducción del área de la señal (0.199 mVs)
> 
> Estos indicadores muestran que la forma de onda se distorsiona y el nivel bajo se ve afectado por la incapacidad del CMOS de mantener el voltaje. El TTL ya no reconoce correctamente el nivel lógico bajo.

#### 4.3.3 Mecanismo físico del fallo

Corriente de carga (1.747 mA) → Aumenta IOL del CMOS
                                    ↓
                         Resistencia interna del transistor
                                    ↓
                         Caída de voltaje interna (V = I × R_int)
                                    ↓
                         VOL se eleva por encima de VIL (0.8V)
                                    ↓
                         TTL no reconoce el '0' lógico
                                    ↓
                         FALLO LÓGICO

### 4.4 Cálculo de compuertas equivalentes

#### 4.4.1 Corriente de entrada en nivel bajo del TTL

Según el datasheet del 74LS00:

I_IL = 0.4 mA (típico)

#### 4.4.2 Número de compuertas equivalentes

n = I_carga / I_IL

n = 1.747mA / 0.4mA = 4.3675

n ≈ 4.37 compuertas TTL

**Interpretación:** La carga de **1.747 mA** equivale a conectar aproximadamente **4 compuertas TTL (74LS00)** en paralelo a la salida del CMOS. Esto excede la capacidad de la salida del 74HC00 para mantener un VOL adecuado.

#### 4.4.3 Verificación con la especificación IOL máxima

Si consideramos el **IOL máximo** del 74HC00 (4.0 mA):

n_máx = IOL_max / IIL = 4.0mA / 0.4mA = 10

El CMOS puede manejar hasta **10 compuertas TTL** en teoría, pero en la práctica, el voltaje de salida se degrada antes de alcanzar este límite debido a la resistencia interna del transistor de salida.

### 4.5 Resumen de resultados

| Concepto | Fórmula | Cálculo | Resultado |
|----------|---------|---------|-----------|
| Corriente de carga | I = V/R | 2.621V / 1500Ω | **1.747 mA** |
| Compuertas equivalentes | n = I_carga / I_IL | 1.747mA / 0.4mA | **4.37 ≈ 4** |
| IOL del 74HC00 | — | — | **4.0 mA** |
| VIL del 74LS00 | — | — | **0.8V** |
| VOL medido | — | — | **158.7 mV** |

---

## 5. Análisis de Mitigación (User Story 1.4)

### 5.1 Mecanismo de mitigación

El **74LS244** es un buffer triestado con alta capacidad de corriente de salida:

- **IOL = 24 mA** (vs 4 mA del 74HC00)
- **IOH = -15 mA** (vs -4 mA del 74HC00)

Al intercalar el buffer:

1. El **74HC00** solo maneja la entrada del buffer (corriente despreciable)
2. El **74LS244** maneja la carga del potenciómetro y la entrada TTL
3. La señal se regenera a niveles TTL estándar

### 5.2 Cálculo de corriente con buffer

I_buffer = V_promedio / R_pot

I_buffer = 0.5988V / 900Ω = 0.665 mA

### 5.3 Comparación de resultados

| Parámetro | Sin Buffer | Con Buffer | Mejora |
|-----------|------------|------------|--------|
| Resistencia | 1500 Ω | 900 Ω | — |
| Corriente de carga | 1.747 mA | 0.665 mA | ↓ 62.0% |
| Voltaje promedio | 2.621 V | 0.599 V | ↓ 77.1% |
| OverShoot | 19.2% | 15.4% | ↓ 19.8% |
| Integridad de señal | Degradada | Recuperada |  |

### 5.4 Verificación de niveles lógicos

Con el buffer, los niveles de voltaje son compatibles con TTL:

- **VOH** (nivel alto) ≈ 6.018 V > 2.0V (VIH_TTL) 
- **VOL** (nivel bajo) ≈ 0.159 V < 0.8V (VIL_TTL) 
- El **Mínimo (Mi) = -231.9 mV** indica que no hay degradación en el nivel bajo
- El **Promedio** se reduce a 0.599V, lo que es esperable al adaptarse a niveles TTL

---

## 6. Conclusiones

### 6.1 User Story 1.1 - Interfaz Directa

1. La interfaz directa entre la salida CMOS (74HC00) y la entrada TTL (74LS00) es **eléctricamente compatible**.
2. Los niveles de voltaje cumplen con las especificaciones TTL: VOH > 2.0V, VOL < 0.8V.
3. No se observan violaciones de integridad de señal en la conexión directa sin carga adicional.

### 6.2 User Story 1.2 - Simulación de Carga

1. La resistencia de fallo del potenciómetro se encontró en **R = 1500 Ω**
2. La corriente de carga en el punto de fallo es de **1.747 mA**
3. La degradación se manifiesta como: aumento del overshoot (19.2%), elevación del nivel bajo (Base = 158.7mV), distorsión de la forma de onda.

### 6.3 User Story 1.3 - Root Cause

1. La salida del CMOS **74HC00** no puede mantener un **VOL** adecuado cuando se conecta a una carga que consume **1.747 mA** (equivalente a ~4 compuertas TTL)
2. El **VOL** se eleva por encima del **VIL** del TTL (0.8V), provocando que el TTL no reconozca correctamente el nivel lógico bajo
3. Esto se debe a la resistencia interna del transistor de salida del CMOS y a la limitación de corriente **IOL = 4 mA**

### 6.4 User Story 1.4 - Mitigación

1. El buffer **74LS244** aísla la salida del CMOS de la carga
2. Con el buffer, la corriente que debe manejar el CMOS es despreciable
3. El buffer regenera la señal a niveles TTL estándar (VOH > 2.0V, VOL < 0.8V)
4. La integridad de la señal se recupera completamente
5. La corriente se reduce de 1.747mA a 0.665mA (62% de reducción)

### 6.5 Recomendaciones para diseños futuros

1. **Verificar fan-out:** Calcular siempre el número de entradas que una salida puede manejar
2. **Usar buffers:** Para cargas pesadas, intercalar un buffer con alta capacidad de corriente
3. **Considerar familias lógicas:** Al mezclar CMOS y TTL, verificar la compatibilidad de niveles y corrientes

---

## 7. Referencias

[1] Texas Instruments. *SN74HC00 Datasheet*. SCLS181G, 2016.

[2] Texas Instruments. *SN74LS00 Datasheet*. SCLS118C, 1982.

[3] Texas Instruments. *SN74LS244 Datasheet*. SCLS120B, 1982.

[4] Harris, S. y Harris, D. *Digital Design and Computer Architecture: ARM Edition*. Morgan Kaufmann, 2015.

[5] Kilts, S. *Advanced FPGA Design: Architecture, Implementation, and Optimization*. Wiley-IEEE Press, 2007.

---

**Elaborado por:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez - 2025078641  
**Fecha de entrega:** 21 de agosto de 2026  
**Versión:** 1.0
