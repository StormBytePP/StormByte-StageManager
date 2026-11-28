#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="${root}/StormByte-StageManager"
tmp="$(mktemp -d)"
trap 'rm -rf -- "${tmp}"' EXIT
mkdir -p "${tmp}/tree/etc" "${tmp}/stages"
printf 'stage contents\n' > "${tmp}/tree/etc/example"
chmod 640 "${tmp}/tree/etc/example"
ln -s example "${tmp}/tree/etc/link"
if command -v setfattr >/dev/null 2>&1 && command -v getfattr >/dev/null 2>&1; then
	setfattr -n user.stagemanager-test -v preserved "${tmp}/tree/etc/example"
fi
if command -v setfacl >/dev/null 2>&1 && command -v getfacl >/dev/null 2>&1; then
	setfacl -m u:12345:r-- "${tmp}/tree/etc/example"
fi
tar -cpf "${tmp}/stage.tar" -C "${tmp}/tree" .
gzip -c "${tmp}/stage.tar" > "${tmp}/stages/converted.tar.gz"

assert_magic() {
	local magic
	magic="$(od -An -tx1 -N4 "$1" | tr -d ' \n')"
	[[ "${magic}" == 28b52ffd ]] || { echo "Unexpected zstd magic: ${magic}" >&2; exit 1; }
}

TARBALL_FOLDER="${tmp}/stages" "${script}" convert converted.tar.gz zstd
assert_magic "${tmp}/stages/converted.tzd"
zstd -dc "${tmp}/stages/converted.tzd" | cmp - "${tmp}/stage.tar"
TARBALL_FOLDER="${tmp}/stages" "${script}" verify converted.tzd

# Exercise the same save function used by use and rebase without mounting or chrooting.
sed '$d' "${script}" > "${tmp}/source"
if [[ -f "${root}/functions.sh" ]]; then
	ln -s "${root}/functions.sh" "${tmp}/functions.sh"
fi
TARBALL_FOLDER="${tmp}/stages" bash -c '
	source "$1"
	tmp_folder="$2/tree"
	output_folder="$2/stages"
	tarball_filename_fullpath="$2/stages/converted.tar.gz"
	tarball_output="saved.tar.zst"
	set_compression_from_name "${tarball_output}"
	compress_archive
' "${script}" "${tmp}/source" "${tmp}"
assert_magic "${tmp}/stages/saved.tar.zst"
mkdir "${tmp}/extracted"
zstd -dc "${tmp}/stages/saved.tar.zst" | tar -xpf - --numeric-owner --acls --xattrs -C "${tmp}/extracted"
cmp "${tmp}/tree/etc/example" "${tmp}/extracted/etc/example"
[[ "$(stat -c %a "${tmp}/extracted/etc/example")" == 640 ]]
[[ "$(readlink "${tmp}/extracted/etc/link")" == example ]]
if command -v setfattr >/dev/null 2>&1 && command -v getfattr >/dev/null 2>&1; then
	[[ "$(getfattr --only-values -n user.stagemanager-test "${tmp}/extracted/etc/example")" == preserved ]]
fi
if command -v setfacl >/dev/null 2>&1 && command -v getfacl >/dev/null 2>&1; then
	getfacl -cnp "${tmp}/extracted/etc/example" | grep -Fx 'user:12345:r--'
fi
TARBALL_FOLDER="${tmp}/stages" "${script}" verify saved.tar.zst

if command -v pzstd >/dev/null 2>&1; then
	pzstd -q -c "${tmp}/stage.tar" > "${tmp}/stages/legacy.tar.zst"
	TARBALL_FOLDER="${tmp}/stages" "${script}" verify legacy.tar.zst
	TARBALL_FOLDER="${tmp}/stages" "${script}" convert legacy.tar.zst zstd
	cmp "${tmp}/stages/legacy.tar.zst" "${tmp}/stages/legacy.tzd"
	TARBALL_FOLDER="${tmp}/stages" "${script}" convert legacy.tar.zst gzip
	gzip -dc "${tmp}/stages/legacy.tgzip" | cmp - "${tmp}/stage.tar"
	cp "${tmp}/stages/legacy.tgzip" "${tmp}/stages/rewritten.tgzip"
	TARBALL_FOLDER="${tmp}/stages" "${script}" convert rewritten.tgzip zstd
	assert_magic "${tmp}/stages/rewritten.tzd"
	zstd -dc "${tmp}/stages/rewritten.tzd" | cmp - "${tmp}/stage.tar"
fi

echo "zstd archive tests passed"
