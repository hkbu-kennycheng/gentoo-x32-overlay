# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.85.0"
RUST_MULTILIB=1

inherit cargo git-r3 x32-rust

DESCRIPTION="Kubernetes reimplemented in Rust"
HOMEPAGE="https://github.com/calfonso/rusternetes"
EGIT_REPO_URI="https://github.com/calfonso/rusternetes.git"

LICENSE="Apache-2.0"
SLOT="0"
IUSE="abi_x86_x32 components redb redis +sqlite"

RDEPEND="
	dev-libs/openssl:=
	sqlite? ( dev-db/sqlite:3= )
"
DEPEND="${RDEPEND}"
BDEPEND="
	dev-build/cmake
	dev-libs/protobuf
	virtual/pkgconfig
"

QA_FLAGS_IGNORED="
	usr/bin/rusternetes
	usr/libexec/rusternetes/.*
"

src_unpack() {
	git-r3_src_unpack
	pushd "${S}" >/dev/null || die
	cargo_live_src_unpack
	popd >/dev/null || die
}

src_prepare() {
	default

	if x32_rust_is_x32; then
		# x32_rust_patch_ring_vendor expects vendored crates under ${S}/vendor
		local crate_dir=""
		for crate_dir in "${ECARGO_VENDOR}" "${ECARGO_HOME}"/registry/src/*; do
			[[ -d ${crate_dir} ]] || continue
			ln -sfn "${crate_dir}" "${S}/vendor" || die
			local X32_RING_CRATE=""
			[[ -d ${S}/vendor/ring ]] && X32_RING_CRATE="ring"
			x32_rust_patch_ring_vendor
			rm -f "${S}/vendor" || die
		done
	fi
}

src_configure() {
	x32_rust_export_env

	export OPENSSL_NO_VENDOR=1
	use sqlite && export LIBSQLITE3_SYS_USE_PKG_CONFIG=1

	if x32_rust_is_x32; then
		# aws-lc-sys x86_64 assembly assumes LP64 pointers; use portable C on x32
		export AWS_LC_SYS_NO_ASM=1
		export AWS_LC_SYS_CMAKE_BUILDER=1
	fi

	cargo_src_configure
}

src_compile() {
	local features=()
	use sqlite && features+=( sqlite )
	use redis && features+=( redis )
	use redb && features+=( redb )

	local myargs=( -p rusternetes --no-default-features )
	if [[ ${#features[@]} -gt 0 ]]; then
		myargs+=( --features "$(IFS=,; echo "${features[*]}")" )
	fi

	cargo_src_compile "${myargs[@]}"

	if use components; then
		cargo_src_compile \
			-p rusternetes-api-server \
			-p rusternetes-scheduler \
			-p rusternetes-controller-manager \
			-p rusternetes-kubelet \
			-p rusternetes-kube-proxy \
			-p rusternetes-kubectl
	fi
}

src_install() {
	local target_dir="${CARGO_TARGET_DIR:-target}/${CARGO_BUILD_TARGET:+${CARGO_BUILD_TARGET}/}$(usex debug debug release)"

	dobin "${target_dir}/rusternetes"

	if use components; then
		exeinto /usr/libexec/rusternetes
		doexe \
			"${target_dir}/api-server" \
			"${target_dir}/scheduler" \
			"${target_dir}/controller-manager" \
			"${target_dir}/kubelet" \
			"${target_dir}/kube-proxy" \
			"${target_dir}/kubectl"
	fi

	dodoc README.md
}
