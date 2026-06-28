FROM rust:1-bookworm AS stellar-contract-builder

WORKDIR /src

RUN rustup target add wasm32v1-none

COPY Cargo.toml Cargo.lock ./
COPY contracts/stellar-bridge/Cargo.toml contracts/stellar-bridge/Cargo.toml
COPY contracts/stellar-bridge/src contracts/stellar-bridge/src
RUN cargo build --release --target wasm32v1-none -p stellar-bridge

FROM stellar/quickstart:testing

ARG TARGETARCH

RUN apt-get update \
    && apt-get install -y curl ca-certificates git tini python3-pip \
    && rm -rf /var/lib/apt/lists/* \
    && (id ctf >/dev/null 2>&1 || useradd -m ctf)

COPY instancer/requirements.txt /tmp/requirements.txt
RUN python3 -m pip install --break-system-packages --no-cache-dir -r /tmp/requirements.txt

RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) stellar_arch="x86_64-unknown-linux-gnu" ;; \
      arm64) stellar_arch="aarch64-unknown-linux-gnu" ;; \
      *) echo "unsupported TARGETARCH=${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    curl -L "https://github.com/stellar/stellar-cli/releases/download/v26.0.0/stellar-cli-26.0.0-${stellar_arch}.tar.gz" \
    | tar -xz -C /usr/local/bin stellar

RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) sui_arch="x86_64" ;; \
      arm64) sui_arch="aarch64" ;; \
      *) echo "unsupported TARGETARCH=${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    curl -L "https://github.com/MystenLabs/sui/releases/download/mainnet-v1.72.2/sui-mainnet-v1.72.2-ubuntu-${sui_arch}.tgz" \
    | tar -xz -C /usr/local/bin --strip-components=1 ./sui

COPY instancer/outerstellar_sandbox /usr/lib/python/outerstellar_sandbox
COPY instancer/entrypoint.sh /entrypoint.sh
COPY move/sui_bridge /home/ctf/sui_bridge
COPY --from=stellar-contract-builder /src/target/wasm32v1-none/release/stellar_bridge.wasm /home/ctf/stellar_bridge.wasm
RUN set -eux; \
    rm -rf /home/ctf/sui_bridge/build \
        /home/ctf/sui_bridge/Move.lock \
        /home/ctf/sui_bridge/Published.toml \
        /home/ctf/sui_bridge/Pub.*.toml; \
    mkdir -p /tmp/sui-build-home; \
    HOME=/tmp/sui-build-home sui move build --path /home/ctf/sui_bridge --default-move-flavor sui; \
    rm -rf /tmp/sui-build-home; \
    rm -rf /home/ctf/sui_bridge/build \
        /home/ctf/sui_bridge/Move.lock \
        /home/ctf/sui_bridge/Published.toml \
        /home/ctf/sui_bridge/Pub.*.toml; \
    chmod +x /entrypoint.sh; \
    chmod 0755 /home/ctf; \
    chmod -R a+rX /home/ctf/sui_bridge /home/ctf/stellar_bridge.wasm

ENV PYTHONPATH=/usr/lib/python
ENV HTTP_PORT=8545
ENV OUTERSTELLAR_INTERNAL_HTTP_PORT=18545
ENV TIMEOUT=0
ENV STELLAR_BRIDGE_WASM=/home/ctf/stellar_bridge.wasm
ENV SUI_BRIDGE_PACKAGE=/home/ctf/sui_bridge

ENTRYPOINT ["tini", "-g", "--"]
CMD ["/entrypoint.sh"]
