# Reporte de Temporización - US 3.4

## Descripción
Documentación del análisis de tiempos estático (STA) para verificar que el diseño cumple con el límite de latencia máxima de propagación de 20 ns establecido en la US 3.4.

## Restricción Aplicada

| Parámetro | Valor |
|-----------|-------|
| Límite | 20 ns |
| Desde | SW[*], KEY0 |
| Hasta | HEX*, LEDR[*] |
| Tipo | set_max_delay (combinacional) |

### Comando SDC Utilizado
```tcl
set_max_delay -from [get_ports {SW[*] KEY0}] -to [get_ports {HEX* LEDR[*]}] 20.0
```

### Archivo de Restricciones
`timing_constraints.sdc`

## Verificación de la Restricción

### Report Exceptions Summary

![Report Exceptions Summary](images/timing_report.png)

| Campo | Valor |
|-------|-------|
| Status | Complete |
| Exception Command | set_max_delay |
| From | [get_ports(SW[*] KEY0)] |
| To | [get_ports(HEX* LEDR[*])] |
| Value | 20.000 ns |
| Setup Slack | 2.486 ns |

### Análisis

| Métrica | Cálculo | Resultado |
|---------|---------|-----------|
| Límite | 20.000 ns | Requerido por US 3.4 |
| Slack | 2.486 ns | Margen de tiempo |
| Retardo real | 20.000 - 2.486 = 17.514 ns | Camino más lento del diseño |

**Interpretación:**
- El camino más lento tarda 17.514 ns
- Es menor a 20 ns
- Slack positivo de 2.486 ns (margen de seguridad)

## Resultados del STA

### Resumen de Slack por Modelo

| Modelo | Temperatura | Slack | ¿Cumple? |
|--------|--------------|-------|----------|
| Slow 1100mV | 85°C | 2.270 ns | Sí |
| Slow 1100mV | 0°C | 2.681 ns | Sí |
| Fast 1100mV | 85°C | 9.265 ns | Sí |
| Fast 1100mV | 0°C | 9.969 ns | Sí |

### Análisis General
- Slack positivo en todos los modelos
- El peor caso es 2.270 ns de margen (Slow 1100mV, 85°C)
- El diseño cumple con el límite de 20 ns en todos los modelos
- El diseño está completamente restringido (Status: Complete)

## Recursos del Diseño

| Recurso | Cantidad |
|---------|----------|
| Pines de entrada | 11 |
| Pines de salida | 52 |
| Celdas lógicas | 140 |

## Conclusión
La US 3.4 está completada.

El diseño cumple con el límite de 20 ns de latencia máxima de propagación desde las entradas (SW, KEY0) hasta las salidas (HEX, LEDR), con un margen de seguridad de 2.486 ns en el peor caso.

## Archivos Relacionados

| Archivo | Descripción |
|---------|-------------|
| `timing_constraints.sdc` | Archivo de restricciones de temporización |
| `sprint1/docs/images/timing_report.png` | Captura del Report Exceptions Summary |