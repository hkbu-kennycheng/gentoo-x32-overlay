# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.85.0"
RUST_MULTILIB=1

inherit cargo desktop git-r3 systemd x32-rust xdg

DESCRIPTION="Tiny, fast Docker-compatible container runtime written in Rust"
HOMEPAGE="https://runkiri.com https://github.com/libracoder/kiri"
EGIT_REPO_URI="https://github.com/libracoder/kiri.git"

LICENSE="Apache-2.0"
SLOT="0"
IUSE="abi_x86_x32 gui"

RDEPEND="
	gui? (
		net-libs/webkit-gtk:4.1
		x11-libs/gtk+:3
	)
"
DEPEND="${RDEPEND}"
BDEPEND="gui? ( virtual/pkgconfig )"

QA_FLAGS_IGNORED="
	usr/bin/kiri
	usr/bin/kiri-docker-socket
	usr/lib/kiri/kiri-window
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
	cargo_src_configure
}

src_compile() {
	cargo_src_compile -p kiri --bin kiri --bin kiri-docker-socket

	if use gui; then
		local target_dir="${CARGO_TARGET_DIR:-target}/${CARGO_BUILD_TARGET:+${CARGO_BUILD_TARGET}/}$(usex debug debug release)"
		cp "${target_dir}/kiri" "${T}/kiri" || die
		cp "${target_dir}/kiri-docker-socket" "${T}/kiri-docker-socket" || die

		cargo_src_compile -p kiri --bin kiri --features window
		cp "${target_dir}/kiri" "${T}/kiri-window" || die
	fi
}

src_install() {
	if use gui; then
		dobin "${T}/kiri" "${T}/kiri-docker-socket"

		exeinto /usr/lib/kiri
		doexe "${T}/kiri-window"

		[[ -f contrib/linux/kiri.desktop ]] && domenu contrib/linux/kiri.desktop
		[[ -f brand/icon/kiri-app-icon.svg ]] && newicon -s scalable brand/icon/kiri-app-icon.svg kiri.svg

		local size
		for size in 16 32 64 128 256 512; do
			[[ -f "brand/icon/png/kiri-app-icon-${size}.png" ]] && \
				newicon -s "${size}" "brand/icon/png/kiri-app-icon-${size}.png" kiri.png
		done
	else
		local target_dir="${CARGO_TARGET_DIR:-target}/${CARGO_BUILD_TARGET:+${CARGO_BUILD_TARGET}/}$(usex debug debug release)"
		dobin "${target_dir}/kiri" "${target_dir}/kiri-docker-socket"
	fi

	[[ -f packaging/linux/kiri.service ]] && systemd_dounit packaging/linux/kiri.service
	dodoc README.md NOTICE
}
