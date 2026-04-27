FROM ubuntu:14.04

ENV DEBIAN_FRONTEND=noninteractive

# Install dependencies for ISE 14.7
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libncurses5 \
    libstdc++5 \
    libmotif-dev \
    libxft2 \
    libxext6 \
    libxrender1 \
    libxtst6 \
    xfonts-75dpi \
    xfonts-100dpi \
    libxmu6 \
    libc6-dev \
    gcc-multilib \
    g++-multilib \
    libglib2.0-0 \
    libxi6 \
    libsm6 \
    libice6 \
    libxt6 \
    libxrandr2 \
    fxload \
    libusb-dev \
    libusb-0.1-4 \
    usbutils \
    && rm -rf /var/lib/apt/lists/*

# COPY ./installer /installer
# WORKDIR /installer
# RUN tar -xvf Xilinx_ISE_DS_Lin_14.7_1015_1.tar

# Set working directory
WORKDIR /root