#!/bin/sh

main() {
    set -e
    workdir="$(mktemp -d)"
    root="$PWD"
    trap cleanup EXIT
    export PATH="$PWD:$PATH"
    python3 --version
    spawn_local_registry
    test_normal_package
    test_bad_crate_hash
    test_yanked_crate
}

spawn_local_registry() {
    mkdir -p "$workdir"/http/registry
    mkdir -p "$workdir"/http/crates
    mkdir -p "$workdir"/cargo-home
    port=25593
    python3 -m http.server --directory "$workdir"/http --bind 127.0.0.1 "$port" >/dev/null 2>&1 &
    registry_pid=$!
    registry_url=http://127.0.0.1:"$port"/registry
    download_url=http://127.0.0.1:"$port"/crates
    cat >"$workdir"/http/registry/config.json <<EOF
{"dl":"$download_url"}
EOF
    touch "$workdir"/http/registry/health
    until curl -fs "$registry_url"/health >/dev/null 2>&1; do
        sleep 1
    done
    export YARD_CARGO_REGISTRY="$registry_url"
    export CARGO_HOME="$workdir"/cargo-home
}

test_normal_package() {
    rm -rf "$workdir"/mycrate
    mkdir "$workdir"/mycrate
    cd "$workdir"/mycrate
    cargo init --bin
    cargo build --release
    cargo package --allow-dirty
    cksum="$(sha256sum target/package/mycrate-0.1.0.crate | awk '{ print $1 }')"
    mkdir -p "$workdir"/http/crates/mycrate/0.1.0
    cp target/package/mycrate-0.1.0.crate "$workdir"/http/crates/mycrate/0.1.0/download
    mkdir -p "$workdir"/http/registry/my/cr
    cat >"$workdir"/http/registry/my/cr/mycrate <<EOF
{"name":"mycrate","vers":"0.1.0","deps":[],"cksum":"$cksum","features":{},"yanked":false,"pubtime":"2026-09-17T21:00:56Z"}
EOF
    yard build --cache-rustup mycrate
}

test_bad_crate_hash() {
    rm -rf "$workdir"/mycrate
    mkdir "$workdir"/mycrate
    cd "$workdir"/mycrate
    cargo init --bin
    cargo build --release
    cargo package --allow-dirty
    cksum="$(sha256sum target/package/mycrate-0.1.0.crate | awk '{ print $1 }')"
    # Damage the crate.
    printf "x" >>target/package/mycrate-0.1.0.crate
    mkdir -p "$workdir"/http/crates/mycrate/0.1.0
    cp target/package/mycrate-0.1.0.crate "$workdir"/http/crates/mycrate/0.1.0/download
    mkdir -p "$workdir"/http/registry/my/cr
    cat >"$workdir"/http/registry/my/cr/mycrate <<EOF
{"name":"mycrate","vers":"0.1.0","deps":[],"cksum":"$cksum","features":{},"yanked":false,"pubtime":"2026-09-17T21:00:56Z"}
EOF
    ! yard build --cache-rustup mycrate
}

test_yanked_crate() {
    rm -rf "$workdir"/mycrate
    mkdir "$workdir"/mycrate
    cd "$workdir"/mycrate
    cargo init --bin
    cargo build --release
    cargo package --allow-dirty
    cksum="$(sha256sum target/package/mycrate-0.1.0.crate | awk '{ print $1 }')"
    mkdir -p "$workdir"/http/crates/mycrate/0.1.0
    cp target/package/mycrate-0.1.0.crate "$workdir"/http/crates/mycrate/0.1.0/download
    mkdir -p "$workdir"/http/registry/my/cr
    cat >"$workdir"/http/registry/my/cr/mycrate <<EOF
{"name":"mycrate","vers":"0.1.0","deps":[],"cksum":"$cksum","features":{},"yanked":true,"pubtime":"2026-09-17T21:00:56Z"}
EOF
    ! yard build --cache-rustup mycrate
}

cleanup() {
    kill "$registry_pid" 2>/dev/null || true
    rm -rf "$workdir"
}

main
