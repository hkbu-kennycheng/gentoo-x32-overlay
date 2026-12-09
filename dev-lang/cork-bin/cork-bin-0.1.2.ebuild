# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Lightweight Node.js-compatible JavaScript runtime (JSCOnly + libuv) for Linux x32 and x86_64"
HOMEPAGE="https://github.com/hkbu-kennycheng/cork"
SRC_URI="
	abi_x86_x32? (
		!static? ( https://github.com/hkbu-kennycheng/cork/releases/download/v${PV}/cork-linux-x32.tar.gz -> ${P}-linux-x32.tar.gz )
		static? ( https://github.com/hkbu-kennycheng/cork/releases/download/v${PV}/cork-linux-x32-static.tar.gz -> ${P}-linux-x32-static.tar.gz )
	)
	!abi_x86_x32? (
		!static? ( https://github.com/hkbu-kennycheng/cork/releases/download/v${PV}/cork-linux-x86_64.tar.gz -> ${P}-linux-x86_64.tar.gz )
		static? ( https://github.com/hkbu-kennycheng/cork/releases/download/v${PV}/cork-linux-x86_64-static.tar.gz -> ${P}-linux-x86_64-static.tar.gz )
	)
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"
IUSE="abi_x86_x32 +npm static"
RESTRICT="strip"

RDEPEND="
	abi_x86_x32? (
		!static? (
			app-arch/brotli:0/1
			app-arch/zstd:0/1
			dev-libs/icu:0/78
			dev-libs/openssl:0/3
			virtual/zlib:0/1
		)
	)
"

QA_PREBUILT="opt/${PN}/bin/cork"

src_unpack() {
	default

	local variant
	if use abi_x86_x32; then
		variant="cork-linux-x32$(usex static -static '')"
	else
		variant="cork-linux-x86_64$(usex static -static '')"
	fi
	mv "${WORKDIR}/${variant}" "${S}" || die
}

src_install() {
	local dest="/opt/${PN}"

	exeinto "${dest}/bin"
	doexe bin/cork

	if [[ -d include ]]; then
		insinto "${dest}"
		doins -r include
	fi

	if use npm; then
		exeinto "${dest}/bin"
		doexe bin/npm bin/npx
		insinto "${dest}/lib"
		doins -r lib/node_modules
	fi

	dosym -r "/opt/${PN}/bin/cork" /usr/bin/cork
	dodoc README.md
}
