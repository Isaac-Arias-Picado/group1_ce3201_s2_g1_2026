FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    git \
    make \
    python3 \
    python3-dev \
    python3-pip \
    g++ \
    flex \
    bison \
    ccache \
    libfl2 \
    libfl-dev \
    zlib1g \
    zlib1g-dev \
    autoconf \
    build-essential \
    ca-certificates \
    curl \
    help2man \
    iverilog \
    && rm -rf /var/lib/apt/lists/*

# Versión de Verilator fija: la misma revisión con la que se verificó el proyecto (5.051 devel, 2026-08-10)
ARG VERILATOR_REV=490bd3896275705304a5da9e9a42e58b3036b3a2

RUN git clone https://github.com/verilator/verilator.git /tmp/verilator \
    && cd /tmp/verilator \
    && git checkout ${VERILATOR_REV} \
    && autoconf \
    && ./configure --prefix=/usr/local \
    && make -j"$(nproc)" \
    && make install \
    && rm -rf /tmp/verilator

RUN python3 -m pip install --break-system-packages --no-cache-dir \
    cocotb==2.0.1 \
    pytest==9.1.1 \
    pytest-html==4.2.0 \
    edalize==0.6.8 \
    numpy==2.5.4
