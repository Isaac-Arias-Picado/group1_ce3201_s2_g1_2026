## 2. Banco de Registros Discreto de 16 bits

### Diagrama de Bloques

```mermaid
graph TB
    subgraph "Entradas de Control"
        WR_EN[write_enable]
        RD[rd 2-bits]
        RS1[rs1 2-bits]
        RS2[rs2 2-bits]
        WD[write_data 16-bits]
        CLK[clk]
        RST[rst_n]
    end

    subgraph "Decodificador de Escritura"
        DEC[Decodificador]
        DEC --> |rd == 01| EN1[write_en_x1]
        DEC --> |rd == 10| EN2[write_en_x2]
        DEC --> |rd == 11| EN3[write_en_x3]
        DEC --> |rd == 00| EN0[write_en_x0 = 0]
    end

    subgraph "Banco de Registros (Instanciación Explícita)"
        direction LR
        REG_X0[Registro x0<br/>cableado a 0]
        REG_X1[Registro x1<br/>16 bits]
        REG_X2[Registro x2<br/>16 bits]
        REG_X3[Registro x3<br/>16 bits]
        
        EN0 -.->|ignorado| REG_X0
        EN1 -->|write_en| REG_X1
        EN2 -->|write_en| REG_X2
        EN3 -->|write_en| REG_X3
        
        WD --> REG_X1
        WD --> REG_X2
        WD --> REG_X3
    end

    subgraph "Multiplexores de Lectura"
        MUX1[MUX rs1]
        MUX2[MUX rs2]
        
        REG_X0 -->|x0_out| MUX1
        REG_X1 -->|x1_out| MUX1
        REG_X2 -->|x2_out| MUX1
        REG_X3 -->|x3_out| MUX1
        
        REG_X0 -->|x0_out| MUX2
        REG_X1 -->|x1_out| MUX2
        REG_X2 -->|x2_out| MUX2
        REG_X3 -->|x3_out| MUX2
        
        RS1 -->|selección| MUX1
        RS2 -->|selección| MUX2
    end

    subgraph "Salidas"
        RD1[read_data1 16-bits]
        RD2[read_data2 16-bits]
    end

    MUX1 --> RD1
    MUX2 --> RD2
    
    CLK --> REG_X1
    CLK --> REG_X2
    CLK --> REG_X3
    RST --> REG_X1
    RST --> REG_X2
    RST --> REG_X3