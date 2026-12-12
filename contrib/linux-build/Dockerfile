# Build environment: native arm64 Ubuntu on Apple Silicon, cross-compiling to x86_64 Linux.
FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential crossbuild-essential-amd64 autoconf automake libtool \
      pkg-config m4 perl xz-utils bzip2 file ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /work
