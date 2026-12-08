# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.80.0"
RUST_MULTILIB=1

inherit cargo toolchain-funcs x32-rust

DESCRIPTION="Two-tier WebAssembly 3.0 + SIMD JIT engine optimized for Linux x32 ABI"
HOMEPAGE="https://github.com/hkbu-kennycheng/wasm-x32"
SRC_URI="https://github.com/hkbu-kennycheng/${PN}/archive/refs/tags/v${PV}.tar.gz -> ${P}.gh.tar.gz"

LICENSE="|| ( Apache-2.0 MIT )"
SLOT="0"
KEYWORDS="~amd64"
IUSE="abi_x86_x32 +sightglass"

QA_FLAGS_IGNORED="
	usr/bin/wasm-x32-cli
	usr/lib.*/libwasm_x32_sightglass.so
"

src_prepare() {
	default

	# Exclude wasm-x32-spec from workspace members so offline builds do not
	# require external crates.io dependencies (wast, wasmparser). The core
	# runtime, CLI, and Sightglass engine have zero external crate deps.
	sed -i '/"crates\/wasm-x32-spec",/d' Cargo.toml || die
}

src_configure() {
	x32_rust_export_env

	export CXX="$(tc-getCXX)"
	export AR="$(tc-getAR)"

	cargo_src_configure
}

src_compile() {
	local myargs=( -p wasm-x32-cli )
	use sightglass && myargs+=( -p wasm-x32-sightglass )

	cargo_src_compile "${myargs[@]}"
}

src_test() {
	cargo_src_test --workspace
}

src_install() {
	local target_dir="${CARGO_TARGET_DIR:-target}/${CARGO_BUILD_TARGET:+${CARGO_BUILD_TARGET}/}$(usex debug debug release)"
	dobin "${target_dir}/wasm-x32-cli"
	use sightglass && dolib.so "${target_dir}/libwasm_x32_sightglass.so"

	dodoc README.md docs/architecture.md docs/benchmarks.md docs/spec-conformance.md
}
