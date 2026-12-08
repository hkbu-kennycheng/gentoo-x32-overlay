# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.85.0"
RUST_MULTILIB=1

inherit cargo git-r3 toolchain-funcs x32-rust

DESCRIPTION="OCI container runtime written in Rust"
HOMEPAGE="https://youki-dev.github.io/youki/ https://github.com/youki-dev/youki"
EGIT_REPO_URI="https://github.com/youki-dev/youki.git"
EGIT_SUBMODULES=()

LICENSE="Apache-2.0"
SLOT="0"
IUSE="abi_x86_x32 +cgroupsv2-devices +seccomp +systemd +v1 +v2"
REQUIRED_USE="systemd? ( v2 cgroupsv2-devices )"

RDEPEND="
	cgroupsv2-devices? (
		sys-libs/zlib:=
		virtual/libelf:=
	)
	seccomp? ( sys-libs/libseccomp:= )
	systemd? ( sys-apps/systemd )
"
DEPEND="${RDEPEND}"
BDEPEND="virtual/pkgconfig"

QA_FLAGS_IGNORED="usr/bin/youki"

src_unpack() {
	git-r3_src_unpack
	pushd "${S}" >/dev/null || die
	cargo_live_src_unpack
	popd >/dev/null || die
}

src_prepare() {
	default

	if x32_rust_is_x32; then
		# libbpf-sys bpf_prog_load takes size_t (u32 on ILP32 x32, u64 on LP64)
		sed -i 's/insns_cnt as u64,/insns_cnt as _,/' crates/libcgroups/src/v2/devices/bpf.rs || die
		# MsFlags::bits() is c_ulong (u32 on ILP32 x32) while mount_attr.propagation is u64
		sed -i 's/propagation: (\*flags & !MsFlags::MS_REC)\.bits(),/propagation: (*flags \& !MsFlags::MS_REC).bits() as u64,/' crates/libcontainer/src/rootfs/mount.rs || die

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

	export CC="$(tc-getCC)"
	export AR="$(tc-getAR)"
	if x32_rust_is_x32; then
		# rust-lld rejects GCC x32 TLSDESC relocations in libbpf-sys; use ld.bfd
		export CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNUX32_RUSTFLAGS="-C link-arg=-fuse-ld=bfd"
	fi

	cargo_src_configure
}

src_compile() {
	local features=()
	use v1 && features+=( v1 )
	use v2 && features+=( v2 )
	use systemd && features+=( systemd )
	use cgroupsv2-devices && features+=( cgroupsv2_devices )
	use seccomp && features+=( seccomp )

	local myargs=( -p youki --bin youki --no-default-features )
	if [[ ${#features[@]} -gt 0 ]]; then
		myargs+=( --features "$(IFS=,; echo "${features[*]}")" )
	fi

	cargo_src_compile "${myargs[@]}"
}

src_install() {
	local target_dir="${CARGO_TARGET_DIR:-target}/${CARGO_BUILD_TARGET:+${CARGO_BUILD_TARGET}/}$(usex debug debug release)"
	dobin "${target_dir}/youki"
	dodoc README.md
}
