# Interfaz CMOS a TTL - Caracterización y Mitigación

**Fecha:** 21 de agosto de 2026  
**Equipo:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez - [Carnet]  
**Referencia:** Sprint 0 - Epic 1 - User Story 1.1

---

## 1. Objetivo

Construir y medir con osciloscopio la conexión directa entre una salida CMOS (74HC00) y una entrada TTL (74LS00), caracterizando los parámetros eléctricos de la interfaz y verificando la compatibilidad entre ambas familias lógicas.

---

## 2. Setup Experimental

### 2.1 Componentes utilizados

| Componente | Descripción | Referencia |
|------------|-------------|------------|
| Salida CMOS | Compuerta NAND de 2 entradas | 74HC00 |
| Entrada TTL | Compuerta NAND de 2 entradas | 74LS00 |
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

### 3.1 Interfaz Directa CMOS → TTL (Sin Buffer)

**Condición:** Salida del 74HC00 conectada directamente a la entrada del 74LS00.

> **Figura 2:** Forma de onda de la interfaz CMOS → TTL
> 
> ![Captura osciloscopio](images/osciloscopio_sin_buffer.jpeg)
> 
> *Figura 2: Captura del osciloscopio mostrando la señal en el nodo de interfaz CMOS→TTL. Se observa la forma de onda con sus parámetros característicos.*

### 3.2 Parámetros medidos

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

## 4. Análisis de la Interfaz

### 4.1 Niveles de voltaje

| Parámetro | Valor Medido | Especificación TTL (74LS00) | Cumple |
|-----------|--------------|----------------------------|--------|
| VOH (nivel alto) | 6.213 V | ≥ 2.0 V | si |
| VOL (nivel bajo) | 158.7 mV | ≤ 0.8 V | si |
| VIH mínimo | — | 2.0 V | — |
| VIL máximo | — | 0.8 V | — |

### 4.2 Verificación de compatibilidad

La interfaz directa CMOS → TTL es **compatible en niveles de voltaje**:

- **VOH** del CMOS (6.213V) > **VIH** del TTL (2.0V) → Nivel alto reconocido correctamente
- **VOL** del CMOS (158.7mV) < **VIL** del TTL (0.8V) → Nivel bajo reconocido correctamente

### 4.3 Parámetros temporales

| Parámetro | Valor | Unidad |
|-----------|-------|--------|
| Rise Time | <200.0 | ns |
| Fall Time | <100.0 | ns |
| Frecuencia máxima operativa | 80.00 | kHz |

---

## 5. Conclusiones

1. La interfaz directa entre la salida CMOS (74HC00) y la entrada TTL (74LS00) es **eléctricamente compatible**.
2. Los niveles de voltaje cumplen con las especificaciones TTL:
   - VOH > 2.0V
   - VOL < 0.8V
3. Los tiempos de subida y bajada son adecuados para la frecuencia de operación.
4. No se observan violaciones de integridad de señal en la conexión directa sin carga adicional.

---

## 6. Referencias

[1] Texas Instruments. *SN74HC00 Datasheet*. SCLS181G, 2016.
[2] Texas Instruments. *SN74LS00 Datasheet*. SCLS118C, 1982.
[3] Harris, S. y Harris, D. *Digital Design and Computer Architecture: ARM Edition*. Morgan Kaufmann, 2015.

---

**Elaborado por:** Isaac Arias Picado - 2025083674, Josue Adrian Perez Perez- [Carnet]  
**Fecha de entrega:** 21 de agosto de 2026  
**Versión:** 1.0
