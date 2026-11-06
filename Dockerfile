# ---------- Stage 1: build liboqs + Sentinel ----------
FROM debian:bookworm-slim AS build
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential cmake ninja-build pkg-config libssl-dev ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY . .

# Build liboqs fresh inside the image (only the two algorithms the project uses)
RUN cmake -S liboqs -B /tmp/oqs-build -GNinja \
      -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON \
      -DOQS_BUILD_ONLY_LIB=ON -DOQS_DIST_BUILD=ON \
      -DOQS_MINIMAL_BUILD="KEM_ml_kem_768;SIG_ml_dsa_65" \
      -DCMAKE_INSTALL_PREFIX=/usr/local \
 && cmake --build /tmp/oqs-build && cmake --install /tmp/oqs-build \
 && ldconfig

ENV PKG_CONFIG_PATH=/usr/local/lib/pkgconfig
RUN make clean && make bin/sentinel_server

# ---------- Stage 2: runtime ----------
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends libssl3 ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd -r -u 10001 -m sentinel
COPY --from=build /usr/local/lib/liboqs.so* /usr/local/lib/
RUN ldconfig
WORKDIR /app
COPY --from=build /src/bin/sentinel_server /app/bin/sentinel_server
COPY index.html /app/index.html
COPY config/network.conf /app/config/network.conf
RUN mkdir -p /app/sentinel-state && chown -R sentinel /app
USER sentinel

ENV SC_SENTINEL_BIND=0.0.0.0 \
    SC_SENTINEL_TRUST_TLS_PROXY=1 \
    PORT=8000
EXPOSE 8000
CMD ["sh","-c","exec /app/bin/sentinel_server --port ${PORT} --network config/network.conf --web-root /app --state-dir /app/sentinel-state"]
