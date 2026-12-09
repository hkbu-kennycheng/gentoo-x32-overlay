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

		# Allow AWS_LC_SYS_NO_ASM=1 in release builds on x32 (LP64 x86_64 asm is incompatible with ILP32)
		local awslc
		for awslc in "${ECARGO_VENDOR}"/aws-lc-sys "${ECARGO_VENDOR}"/aws-lc-sys-*; do
			[[ -d ${awslc}/builder ]] || continue
			python3 - "${awslc}" <<-'EOF' || die
			import hashlib, json, pathlib, re, sys
			p = pathlib.Path(sys.argv[1])
			cs = p / ".cargo-checksum.json"
			d = json.loads(cs.read_text())
			cmake_rs = p / "builder/cmake_builder.rs"
			if cmake_rs.is_file():
			    s = cmake_rs.read_text()
			    s2 = s.replace('panic!("AWS_LC_SYS_NO_ASM only allowed for debug builds!")', 'cmake_cfg.define("OPENSSL_NO_ASM", "1");')
			    if s2 != s:
			        cmake_rs.write_text(s2)
			        d["files"]["builder/cmake_builder.rs"] = hashlib.sha256(cmake_rs.read_bytes()).hexdigest()
			cc_rs = p / "builder/cc_builder.rs"
			if cc_rs.is_file():
			    s = cc_rs.read_text()
			    s2 = re.sub(
			        r'assert!\(\s*!is_no_asm\(\),\s*"AWS_LC_SYS_NO_ASM only allowed for debug builds!"\s*\);',
			        'if is_no_asm() { build_options.push(BuildOption::define("OPENSSL_NO_ASM", "1")); }',
			        s,
			    )
			    if s2 != s:
			        cc_rs.write_text(s2)
			        d["files"]["builder/cc_builder.rs"] = hashlib.sha256(cc_rs.read_bytes()).hexdigest()
			gr_h = p / "aws-lc/crypto/rand_extra/getrandom_fillin.h"
			if gr_h.is_file():
			    s = gr_h.read_text()
			    s2 = s.replace(
			        '#if defined(OPENSSL_X86_64)\n#define EXPECTED_NR_getrandom 318',
			        '#if defined(OPENSSL_X86_64)\n#if defined(__ILP32__)\n#define EXPECTED_NR_getrandom (0x40000000 + 318)\n#else\n#define EXPECTED_NR_getrandom 318\n#endif',
			    )
			    if s2 != s:
			        gr_h.write_text(s2)
			        d["files"]["aws-lc/crypto/rand_extra/getrandom_fillin.h"] = hashlib.sha256(gr_h.read_bytes()).hexdigest()
			cs.write_text(json.dumps(d, separators=(",", ":")))
			EOF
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
		export CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNUX32_RUSTFLAGS="-C link-arg=-fuse-ld=bfd"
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
