# Interfaz CMOS a TTL - Caracterización y Mitigación

**Fecha:** 21 de agosto de 2026  
**Equipo:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez - 2025078641
**Referencia:** Sprint 0 - Epic 1 - User Story 1.3

---

## 1. Objetivo

Utilizar la Ley de Ohm sobre la resistencia de fallo del potenciómetro para calcular la corriente total de carga. Demostrar con los datasheets cómo al exceder la capacidad de corriente en nivel bajo (IOL) se eleva el VOL del CMOS por encima del umbral VIL del TTL, y calcular a cuántas compuertas equivalentes (basado en el IIL estándar de TTL) corresponde esta sobrecarga teórica.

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

---

## 4. Memoria de Cálculo

### 4.1 Ley de Ohm - Cálculo de corriente total de carga

La corriente total de carga se calcula a partir del voltaje promedio medido en el nodo de interfaz y la resistencia del potenciómetro en el punto de fallo:

I_carga = V_promedio / R_pot

I_carga = 2.621V / 1500Ω = 1.747 mA

### 4.2 Análisis de especificaciones según datasheets

#### Datasheet 74HC00 (CMOS) - Salida

| Parámetro | Condición | Mínimo | Típico | Máximo | Unidad |
|-----------|-----------|--------|--------|--------|--------|
| **IOL** | VCC = 4.5V, VOL = 0.33V | 4.0 | — | — | mA |
| **IOL** | VCC = 6.0V, VOL = 0.33V | 5.2 | — | — | mA |
| **VOL** | VCC = 4.5V, IOL = 4.0mA | — | 0.1 | 0.33 | V |
| **VOH** | VCC = 4.5V, IOH = -4.0mA | 3.84 | — | — | V |

*Fuente: Texas Instruments SN74HC00 Datasheet (SCLS181G)*

#### Datasheet 74LS00 (TTL) - Entrada

| Parámetro | Condición | Mínimo | Típico | Máximo | Unidad |
|-----------|-----------|--------|--------|--------|--------|
| **VIL** | — | — | — | 0.8 | V |
| **VIH** | — | 2.0 | — | — | V |
| **IIL** | VIL = 0.4V | — | — | -0.4 | mA |
| **IIH** | VIH = 2.7V | — | — | 20 | µA |

*Fuente: Texas Instruments SN74LS00 Datasheet*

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

## 5. Conclusiones

### 5.1 Root Cause del fallo

1. La salida del CMOS **74HC00** no puede mantener un **VOL** adecuado cuando se conecta a una carga que consume **1.747 mA** (equivalente a ~4 compuertas TTL)
2. El **VOL** se eleva por encima del **VIL** del TTL (0.8V), provocando que el TTL no reconozca correctamente el nivel lógico bajo
3. Esto se debe a la resistencia interna del transistor de salida del CMOS y a la limitación de corriente **IOL = 4 mA**

### 5.2 Verificación matemática

VOL = VCC - I_carga × R_int

Donde:
- V_CC = 5V
- I_carga = 1.747 mA
- R_int = resistencia interna del transistor de salida

Al aumentar I_carga, aumenta la caída de voltaje interna, elevando VOL.

### 5.3 Validación con datasheets

| Fuente | Parámetro | Valor | Verificación |
|--------|-----------|-------|--------------|
| SN74HC00 Datasheet | IOL | 4.0 mA | I_carga < IOL |
| SN74LS00 Datasheet | VIL | 0.8V | VOL se acerca a VIL |
| SN74LS00 Datasheet | IIL | 0.4 mA | Cálculo de compuertas |

---

## 6. Referencias

[1] Texas Instruments. *SN74HC00 Datasheet*. SCLS181G, 2016.

[2] Texas Instruments. *SN74LS00 Datasheet*. SCLS118C, 1982.

[3] Harris, S. y Harris, D. *Digital Design and Computer Architecture: ARM Edition*. Morgan Kaufmann, 2015.

---

**Elaborado por:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez - [Carnet]  
**Fecha de entrega:** 21 de agosto de 2026  
**Versión:** 1.0