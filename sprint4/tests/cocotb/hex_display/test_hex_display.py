import cocotb
from cocotb.triggers import Timer

DIGITOS = 6
ANCHO_SEG = 7
BITS_INDICE = 18
DESPLAZAMIENTO_PALABRA = 2
INDICE_MAXIMO_IMAGEN = 128 * 128 - 1
SEG_APAGADO = 0b1111111

# Segmentos activo bajo, orden {g, f, e, d, c, b, a}
PATRON_DIGITO = {
    0: 0b1000000,
    1: 0b1111001,
    2: 0b0100100,
    3: 0b0110000,
    4: 0b0011001,
    5: 0b0010010,
    6: 0b0000010,
    7: 0b1111000,
    8: 0b0000000,
    9: 0b0010000,
}
DIGITO_DE_PATRON = {patron: digito for digito, patron in PATRON_DIGITO.items()}


async def mostrar(dut, valor):
    dut.value.value = valor
    await Timer(1, unit="ns")
    return int(dut.segments.value)


def digitos_mostrados(segmentos):
    """Devuelve la cadena que muestran los displays, HEX5 a la izquierda."""
    texto = ""
    for posicion in reversed(range(DIGITOS)):
        patron = (segmentos >> (posicion * ANCHO_SEG)) & ((1 << ANCHO_SEG) - 1)
        assert patron in DIGITO_DE_PATRON, f"patron 0b{patron:07b} no es un digito en HEX{posicion}"
        texto += str(DIGITO_DE_PATRON[patron])
    return texto


def desplazamiento_bytes(indice):
    return indice << DESPLAZAMIENTO_PALABRA


@cocotb.test()
async def test_cero_muestra_ceros(dut):
    """Con el registro en reset (0) los seis displays muestran 0."""
    segmentos = await mostrar(dut, 0)
    assert digitos_mostrados(segmentos) == "0" * DIGITOS


@cocotb.test()
async def test_patrones_de_los_diez_digitos(dut):
    """Cada digito 0-9 tiene el patron esperado y los diez son distintos."""
    for digito, esperado in PATRON_DIGITO.items():
        segmentos = await mostrar(dut, desplazamiento_bytes(digito))
        obtenido = segmentos & ((1 << ANCHO_SEG) - 1)
        assert obtenido == esperado, f"digito {digito}: 0b{obtenido:07b} en lugar de 0b{esperado:07b}"
    assert len(set(PATRON_DIGITO.values())) == len(PATRON_DIGITO)
    assert SEG_APAGADO not in PATRON_DIGITO.values()


@cocotb.test()
async def test_todos_los_indices_de_la_imagen(dut):
    """El desplazamiento en bytes de cada pixel se muestra como su indice en decimal."""
    for indice in range(INDICE_MAXIMO_IMAGEN + 1):
        segmentos = await mostrar(dut, desplazamiento_bytes(indice))
        esperado = str(indice).zfill(DIGITOS)
        assert digitos_mostrados(segmentos) == esperado, f"indice {indice}"


@cocotb.test()
async def test_bits_bajos_del_desplazamiento_se_ignoran(dut):
    """Los dos bits bajos del desplazamiento no cambian el indice mostrado."""
    for indice in (0, 1, 9, 10, 99, 1234, INDICE_MAXIMO_IMAGEN):
        base = desplazamiento_bytes(indice)
        for bajos in range(1 << DESPLAZAMIENTO_PALABRA):
            segmentos = await mostrar(dut, base | bajos)
            assert digitos_mostrados(segmentos) == str(indice).zfill(DIGITOS)


@cocotb.test()
async def test_maximo_del_registro_y_bits_altos_ignorados(dut):
    """El mayor indice que cabe en 18 bits se muestra completo y los bits superiores se ignoran."""
    maximo = (1 << BITS_INDICE) - 1
    segmentos = await mostrar(dut, desplazamiento_bytes(maximo))
    assert digitos_mostrados(segmentos) == str(maximo).zfill(DIGITOS)

    bit_alto = 1 << (DESPLAZAMIENTO_PALABRA + BITS_INDICE)
    segmentos = await mostrar(dut, bit_alto | desplazamiento_bytes(maximo))
    assert digitos_mostrados(segmentos) == str(maximo).zfill(DIGITOS)
