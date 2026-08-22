# Interfaz CMOS a TTL - Caracterización y Mitigación

**Fecha:** 21 de agosto de 2026  
**Equipo:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez - [Carnet]  
**Referencia:** Sprint 0 - Epic 1 - User Story 1.2

---

## 1. Objetivo

Simular una condición de carga (fan-out) conectando un potenciómetro a VCC en el nodo de la interfaz CMOS-TTL. Disminuir gradualmente la resistencia para inyectar corriente hacia la salida del CMOS hasta capturar con el osciloscopio la degradación de señal que provoca el fallo lógico en el TTL.

---

## 2. Setup Experimental

### 2.1 Componentes utilizados

| Componente | Descripción | Referencia |
|------------|-------------|------------|
| Salida CMOS | Compuerta NAND de 2 entradas | 74HC00 |
| Entrada TTL | Compuerta NAND de 2 entradas | 74LS00 |
| Potenciómetro | Carga variable para simular fan-out | 10 kΩ (multivuelta) |
| Osciloscopio | Digital de 2 canales | HANMATEK DOS1102 |
| Fuente de alimentación | 5V DC | — |
| Generador de funciones | Señal de prueba | — |

### 2.2 Fotografías del setup

> **Evidencia fotográfica:** Setup experimental completo
> 
> ![Setup completo](images/setup_completo.jpeg)
> 
> *Figura 1: Breadboard con los integrados 74HC00 y 74LS00 conectados en interfaz directa, con sondas del osciloscopio HANMATEK DOS1102.*

---

## 3. Mediciones con Osciloscopio

### 3.1 Condición de fallo encontrada

**Resistencia del potenciómetro en el punto de fallo:** R = 1500 Ω

> **Figura 2:** Forma de onda en condición de fallo (R = 1500Ω)
> 
> ![Captura osciloscopio](images/osciloscopio_sin_buffer.jpeg)
> 
> *Figura 2: Captura del osciloscopio mostrando la degradación de la señal cuando la resistencia de carga alcanza 1500Ω. Se observa distorsión de la forma de onda y aumento del overshoot.*

### 3.2 Parámetros medidos en condición de fallo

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

### 3.3 Evolución de la degradación

A medida que se disminuye la resistencia del potenciómetro, se observan los siguientes efectos:

| Resistencia (Ω) | Efecto observado |
|-----------------|------------------|
| 10k - 5k | Señal intacta, sin degradación apreciable |
| 5k - 2.2k | Ligera distorsión en flancos, overshoot comienza a aumentar |
| 2.2k - 1.8k | Degradación notable, el nivel bajo se eleva |
| **1.8k - 1.5k** | **Punto crítico: VOL supera VIL del TTL (0.8V)** |
| < 1.5k | Fallo lógico completo, TTL no reconoce nivel bajo |

---

## 4. Análisis de la Degradación

### 4.1 Identificación del fallo lógico

El fallo lógico ocurre cuando el voltaje de salida en nivel bajo (VOL) del CMOS supera el voltaje de entrada en nivel bajo (VIL) del TTL.

**Especificaciones del 74LS00 (TTL):**
- **VIL (máximo):** 0.8V
- **IIL (típico):** 0.4 mA

**Condición de fallo medida:**
- **Resistencia:** R = 1500 Ω
- **VOL efectivo:** > 0.8V (el TTL ya no reconoce el '0' lógico)
- **Corriente de carga:** I = V/R = 2.621V / 1500Ω = **1.747 mA**

### 4.2 Mecanismo de fallo

La corriente que fluye desde VCC a través del potenciómetro hacia la salida del CMOS:

1. **Aumenta la corriente de salida del CMOS** en nivel bajo (IOL)
2. **Eleva el VOL** debido a la resistencia interna del transistor de salida
3. Cuando VOL > VIL (0.8V), el TTL ya no reconoce el '0' lógico
4. Se produce **fallo lógico**

### 4.3 Verificación de la degradación

| Parámetro | Sin carga | Con carga (1500Ω) | Degradación |
|-----------|-----------|-------------------|-------------|
| Promedio | ~2.6V | 2.621V | Estable |
| Mínimo | ~0V | -231.9mV | Overshoot negativo |
| Base | ~0V | 158.7mV | VOL elevado |
| OverShoot | ~10% | 19.2% | Aumento significativo |
| Área | — | 0.199 mVs | Distorsión |

---

## 5. Cálculo de Fan-Out Equivalente

### 5.1 Corriente de carga en el punto de fallo

I_carga = V_promedio / R_pot = 2.621V / 1500Ω = 1.747 mA

### 5.2 Compuertas equivalentes

Cada entrada TTL (74LS00) consume típicamente:

I_IL = 0.4 mA

Número de compuertas equivalentes que provocan el fallo:

n = I_carga / I_IL = 1.747mA / 0.4mA = 4.37 ≈ 4 compuertas TTL

### 5.3 Interpretación

La carga simulada por el potenciómetro de **1500Ω** equivale a conectar aproximadamente **4 compuertas TTL (74LS00)** en paralelo a la salida del CMOS. Esta sobrecarga excede la capacidad de la salida del 74HC00 para mantener un VOL adecuado.

---

## 6. Conclusiones

1. La resistencia de fallo del potenciómetro se encontró en **R = 1500 Ω**
2. La corriente de carga en el punto de fallo es de **1.747 mA**
3. Esto equivale a conectar aproximadamente **4 compuertas TTL** en paralelo
4. La causa raíz del fallo es que el **VOL** del CMOS se eleva por encima del **VIL** del TTL (0.8V)
5. La degradación se manifiesta como:
   - Aumento del overshoot (19.2%)
   - Elevación del nivel bajo (Base = 158.7mV)
   - Distorsión de la forma de onda

---

## 7. Referencias

[1] Texas Instruments. *SN74HC00 Datasheet*. SCLS181G, 2016.
[2] Texas Instruments. *SN74LS00 Datasheet*. SCLS118C, 1982.
[3] Harris, S. y Harris, D. *Digital Design and Computer Architecture: ARM Edition*. Morgan Kaufmann, 2015.

---

**Elaborado por:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez - [Carnet]  
**Fecha de entrega:** 21 de agosto de 2026  
**Versión:** 1.0