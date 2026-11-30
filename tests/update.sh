#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "${1:-}" != "--isolated" ]]; then
	(
		source "${root}/StormByte-StageManager.bash-completion"
		_init_completion() { cur="upd"; cword=1; words=(StormByte-StageManager upd); }
		_StormByte_StageManager
		[[ "${COMPREPLY[*]}" == update ]]
		_init_completion() { cur=""; cword=3; words=(StormByte-StageManager update 0 ""); }
		_StormByte_StageManager
		[[ "${COMPREPLY[*]}" == "portage apt" ]]
	)
	command -v podman >/dev/null || { echo "podman is required for the isolated chroot test" >&2; exit 1; }
	exec podman unshare bash "$0" --isolated
fi

tmp="$(mktemp -d)"
cleanup() {
	local status=$?
	if (( status != 0 )) && [[ -f "${tmp}/output" ]]; then
		cat "${tmp}/output" >&2
	fi
	if findmnt -rn -o TARGET | grep -F -- "${tmp}/" >/dev/null; then
		echo "Temporary tree still has mounts; retained at ${tmp}" >&2
	else
		rm -rf -- "${tmp}"
	fi
}
trap cleanup EXIT
tree="${tmp}/tree"
stages="${tmp}/stages"
mkdir -p "${tree}"/{bin,usr/bin,usr/sbin,etc,root,tmp,var/tmp,var/log,dev,proc,sys,run} "${stages}"

copy_binary() {
	local binary="$1" library
	cp -L --parents "${binary}" "${tree}"
	while IFS= read -r library; do
		cp -L --parents "${library}" "${tree}"
	done < <(ldd "${binary}" | awk '/=> \// {print $3} /^[[:space:]]*\// {print $1}')
}
copy_binary /bin/bash
copy_binary /usr/bin/env
copy_binary /usr/bin/id

cat > "${tree}/etc/profile" <<'EOF'
export STAGE_PROFILE_ACTIVE=loaded
if [[ -f /fail-profile ]]; then return 1; fi
EOF
printf 'ID=gentoo\n' > "${tree}/etc/os-release"
cat > "${tree}/usr/sbin/env-update" <<'EOF'
#!/bin/bash
echo "INIT:env-update"
[[ ! -f /fail-init ]]
EOF
cat > "${tree}/usr/bin/emerge" <<'EOF'
#!/bin/bash
echo "PORTAGE:$*:profile=${STAGE_PROFILE_ACTIVE:-missing}"
echo "CACHE_ENV:${CC:-unset}:${CXX:-unset}:${CMAKE_C_COMPILER_LAUNCHER:-unset}:${CMAKE_CXX_COMPILER_LAUNCHER:-unset}:${RUSTC_WRAPPER:-unset}:${FEATURES:-unset}:${HOST_ONLY:-unset}"
echo "CACHE_DIRS:${CCACHE_DIR:-unset}:${CCACHE_MAXSIZE:-unset}:${SCCACHE_DIR:-unset}:${SCCACHE_CACHE_SIZE:-unset}"
printf '%s\n' "$*" >> /updated
if [[ -f /fail-step ]]; then
	IFS= read -r fail < /fail-step
	[[ "$*" != *"${fail}"* ]] || exit 42
fi
EOF
cat > "${tree}/usr/bin/apt-get" <<'EOF'
#!/bin/bash
echo "APT:$*:frontend=${DEBIAN_FRONTEND:-missing}:profile=${STAGE_PROFILE_ACTIVE:-missing}"
echo "APT_CACHE:${CCACHE_DIR:-unset}:${SCCACHE_DIR:-unset}:${RUSTC_WRAPPER:-unset}:${FEATURES:-unset}"
printf '%s\n' "$*" >> /updated
if [[ -f /fail-step ]]; then
	IFS= read -r fail < /fail-step
	[[ "$*" != *"${fail}"* ]] || exit 42
fi
EOF
chmod +x "${tree}/usr/sbin/env-update" "${tree}/usr/bin/emerge" "${tree}/usr/bin/apt-get"
sed '$d' "${root}/StormByte-StageManager" > "${tmp}/source"
if [[ -f "${root}/functions.sh" ]]; then
	ln -s "${root}/functions.sh" "${tmp}/functions.sh"
fi

make_stage() {
	tar -C "${tree}" -czf "${stages}/stage.tar.gz" .
}
run_manager() {
	TARBALL_FOLDER="${stages}" STORAGE_SYSTEM=folder SKIP_CACHE="${TEST_SKIP_CACHE:-1}" \
		bash -c '
			source "$1"
			shift
			USE_CCACHE=NO USE_SCCACHE=NO
			if [[ "${TEST_NON_GENTOO:-0}" == 1 ]]; then
				USE_CCACHE=YES USE_CCACHE_FILE=YES USE_CCACHE_BIND=NO CCACHE_DIR=""
				USE_SCCACHE=YES USE_SCCACHE_FILE=YES USE_SCCACHE_BIND=NO SCCACHE_DIR=""
				USE_PKG_BIND=YES USE_DISTFILES_BIND=YES USE_REPOS_BIND=YES USE_GENTOO_PATCHES_BIND=YES
				PKG_DIR=/nonexistent-gentoo-pkg DISTFILES_DIR=/nonexistent-gentoo-distfiles REPOS_DIR=/nonexistent-gentoo-repos
			fi
			if [[ "${TEST_GENTOO_CACHE:-0}" == 1 ]]; then
				USE_CCACHE=YES USE_CCACHE_FILE=YES USE_CCACHE_BIND=NO CCACHE_DIR=/cache/ccache
				USE_SCCACHE=NO
			fi
			if [[ "${TEST_INTERACTIVE:-0}" == 1 ]]; then
				do_chroot() {
					echo "CHROOT_FLAGS:${USE_CCACHE}:${USE_SCCACHE}:${USE_PKG_BIND}:${USE_REPOS_BIND}"
				}
			fi
			# Package-manager commands run in a real chroot; system mounts are not needed by the fixtures.
			mount_system() { :; }
			unmount_system() { :; }
			main "$@"
		' "${root}/StormByte-StageManager" "${tmp}/source" "$@"
}
assert_output() {
	grep -Fq -- "$1" "${tmp}/output" || { cat "${tmp}/output" >&2; exit 1; }
}

make_stage
CC=/usr/lib/ccache/bin/clang-22 CXX=/usr/lib/ccache/bin/clang++-22 \
	CMAKE_C_COMPILER_LAUNCHER=ccache CMAKE_CXX_COMPILER_LAUNCHER=ccache \
	RUSTC_WRAPPER=/usr/bin/sccache FEATURES=ccache HOST_ONLY=host \
	run_manager update stage.tar.gz portage > "${tmp}/output" 2>&1
assert_output 'PORTAGE:--sync --ask=n:profile=loaded'
assert_output 'PORTAGE:--update --deep --newuse --ask=n world:profile=loaded'
assert_output 'PORTAGE:--depclean --ask=n:profile=loaded'
assert_output 'CACHE_ENV:unset:unset:unset:unset:unset:unset:unset'
assert_output 'CACHE_DIRS:unset:unset:unset:unset'
[[ "$(tar -xOzf "${stages}/stage.tar.gz" ./updated | wc -l)" -eq 3 ]]
if grep -Fq 'Save changes?' "${tmp}/output"; then
	echo "Update unexpectedly prompted for confirmation" >&2
	exit 1
fi

TARBALL_FOLDER="${stages}" CC=/host/clang HOST_ONLY=host \
	bash -c '
		source "$1"
		tmp_folder="$2"
		tarball=stage.tar.gz
		USE_CCACHE=YES CCACHE_DIR=/cache/ccache CCACHE_CACHE_SIZE=2G
		USE_SCCACHE=YES SCCACHE_DIR=/cache/sccache SCCACHE_CACHE_SIZE=3G
		do_chroot portage
	' "${root}/StormByte-StageManager" "${tmp}/source" "${tree}" > "${tmp}/output" 2>&1
assert_output 'CACHE_ENV:unset:unset:unset:unset:/usr/bin/sccache:ccache:unset'
assert_output 'CACHE_DIRS:/cache/ccache:2G:/cache/sccache:3G'
rm "${tree}/updated"

make_stage
run_manager update stage.tar.gz apt > "${tmp}/output" 2>&1
assert_output 'APT:update:frontend=noninteractive:profile=loaded'
assert_output 'Dpkg::Options::=--force-confold upgrade:frontend=noninteractive:profile=loaded'
assert_output 'Dpkg::Options::=--force-confold autoremove:frontend=noninteractive:profile=loaded'
[[ "$(tar -xOzf "${stages}/stage.tar.gz" ./updated | wc -l)" -eq 3 ]]

printf 'ID=debian\n' > "${tree}/etc/os-release"
printf 'preserve tmp\n' > "${tree}/tmp/keep"
printf 'preserve var tmp\n' > "${tree}/var/tmp/keep"
printf 'preserve log\n' > "${tree}/var/log/keep"
make_stage
TEST_SKIP_CACHE=0 TEST_NON_GENTOO=1 run_manager update stage.tar.gz apt > "${tmp}/output" 2>&1
assert_output 'debian (non-Gentoo)'
assert_output 'APT_CACHE:unset:unset:unset:unset'
assert_output 'Warning: /etc/resolv.conf is missing or empty'
if grep -Eq 'INIT:env-update|Mounting (PKG|distfiles|repos|patches)|ccache|sccache' "${tmp}/output"; then
	echo "Debian unexpectedly used Gentoo integration" >&2
	exit 1
fi
[[ "$(tar -xOzf "${stages}/stage.tar.gz" ./tmp/keep)" == 'preserve tmp' ]]
[[ "$(tar -xOzf "${stages}/stage.tar.gz" ./var/tmp/keep)" == 'preserve var tmp' ]]
[[ "$(tar -xOzf "${stages}/stage.tar.gz" ./var/log/keep)" == 'preserve log' ]]
if tar -tzf "${stages}/stage.tar.gz" | grep -Eq 'nonexistent-gentoo|etc/sandbox.d'; then
	echo "Debian stage contains Gentoo integration paths" >&2
	exit 1
fi
printf 'update\n' > "${tree}/fail-step"
make_stage
before="$(sha256sum "${stages}/stage.tar.gz")"
if TEST_SKIP_CACHE=0 TEST_NON_GENTOO=1 run_manager update stage.tar.gz apt > "${tmp}/output" 2>&1; then
	echo "Failed Debian update was accepted" >&2
	exit 1
fi
[[ "${before}" == "$(sha256sum "${stages}/stage.tar.gz")" ]]
assert_output 'stage changes will not be saved'
rm "${tree}/fail-step"
for operation in use rebase; do
	make_stage
	if [[ "${operation}" == use ]]; then
		CONFIRM=1 TEST_INTERACTIVE=1 TEST_SKIP_CACHE=0 TEST_NON_GENTOO=1 run_manager use stage.tar.gz > "${tmp}/output" 2>&1
		result="${stages}/stage.tar.gz"
	else
		CONFIRM=1 TEST_INTERACTIVE=1 TEST_SKIP_CACHE=0 TEST_NON_GENTOO=1 run_manager rebase stage.tar.gz rebased.tar.gz > "${tmp}/output" 2>&1
		result="${stages}/rebased.tar.gz"
	fi
	assert_output 'CHROOT_FLAGS:NO:NO:NO:NO'
	[[ "$(tar -xOzf "${result}" ./tmp/keep)" == 'preserve tmp' ]]
	[[ "$(tar -xOzf "${result}" ./var/log/keep)" == 'preserve log' ]]
done

mkdir -p "${tree}/usr/lib"
printf 'ID=debian\n' > "${tree}/usr/lib/os-release"
rm "${tree}/etc/os-release"
ln -s /usr/lib/os-release "${tree}/etc/os-release"
make_stage
TEST_SKIP_CACHE=0 TEST_NON_GENTOO=1 run_manager update stage.tar.gz apt > "${tmp}/output" 2>&1
assert_output 'debian (non-Gentoo)'
rm "${tree}/etc/os-release" "${tree}/usr/lib/os-release"

make_stage
TEST_SKIP_CACHE=0 TEST_NON_GENTOO=1 run_manager update stage.tar.gz apt > "${tmp}/output" 2>&1
assert_output 'unknown (non-Gentoo)'

printf 'ID=derivative\nID_LIKE="other gentoo"\n' > "${tree}/etc/os-release"
make_stage
if TEST_NON_GENTOO=1 run_manager update stage.tar.gz apt > "${tmp}/output" 2>&1; then
	echo "Gentoo derivative bypassed Gentoo configuration validation" >&2
	exit 1
fi
assert_output 'Stage type       Gentoo'
assert_output 'Configuration validation failed'

rm "${tree}/etc/os-release"
printf 'Gentoo Linux\n' > "${tree}/etc/gentoo-release"
make_stage
if TEST_NON_GENTOO=1 run_manager update stage.tar.gz apt > "${tmp}/output" 2>&1; then
	echo "Gentoo release marker bypassed Gentoo configuration validation" >&2
	exit 1
fi
assert_output 'Stage type       Gentoo'
assert_output 'Configuration validation failed'
rm "${tree}/etc/gentoo-release"

printf 'ID=gentoo\n' > "${tree}/etc/os-release"
make_stage
if TEST_SKIP_CACHE=0 TEST_GENTOO_CACHE=1 run_manager update stage.tar.gz portage > "${tmp}/output" 2>&1; then
	echo "Gentoo stage without portage was accepted with a shared cache" >&2
	exit 1
fi
assert_output 'Could not determine stage portage UID'

printf 'ID=debian' > "${tree}/etc/os-release"
mv "${tree}/bin/bash" "${tree}/bin/bash.disabled"
make_stage
if run_manager update stage.tar.gz apt > "${tmp}/output" 2>&1; then
	echo "Stage without Bash was accepted" >&2
	exit 1
fi
assert_output 'debian (non-Gentoo)'
assert_output 'Stage requires executable /bin/bash'
mv "${tree}/bin/bash.disabled" "${tree}/bin/bash"
printf 'ID=gentoo\n' > "${tree}/etc/os-release"

mkdir "${tmp}/missing-mounts"
TARBALL_FOLDER="${stages}" bash -c '
	source "$1"
	tmp_folder="$2"
	run_step() { shift; if [[ "$1" == mkdir ]]; then "$@"; fi; }
	mount_system
	for path in proc dev sys run; do [[ -d "${tmp_folder}/${path}" ]] || exit 1; done
' "${root}/StormByte-StageManager" "${tmp}/source" "${tmp}/missing-mounts"

for system in portage apt; do
	if [[ "${system}" == portage ]]; then
		steps=(--sync --update --depclean)
	else
		steps=(update upgrade autoremove)
	fi
	for index in 0 1 2; do
		printf '%s\n' "${steps[index]}" > "${tree}/fail-step"
		make_stage
		before="$(sha256sum "${stages}/stage.tar.gz")"
		if run_manager update stage.tar.gz "${system}" > "${tmp}/output" 2>&1; then
			echo "Expected ${system} ${steps[index]} to fail" >&2
			exit 1
		else
			[[ "$?" -eq 2 ]] || { echo "Unexpected update exit status" >&2; exit 1; }
		fi
		[[ "${before}" == "$(sha256sum "${stages}/stage.tar.gz")" ]]
		assert_output "stage changes will not be saved"
		assert_output "failed (status 42)"
		if (( index < 2 )) && grep -Fq -- "${steps[index+1]}" "${tmp}/output"; then
			echo "Update continued after ${steps[index]} failed" >&2
			exit 1
		fi
	done
done
rm "${tree}/fail-step"

make_stage
before="$(sha256sum "${stages}/stage.tar.gz")"
if run_manager update stage.tar.gz unsupported > "${tmp}/output" 2>&1; then
	echo "Unsupported update system was accepted" >&2
	exit 1
fi
assert_output 'Unsupported update system'
[[ "${before}" == "$(sha256sum "${stages}/stage.tar.gz")" ]]
DRY_RUN=1 run_manager update stage.tar.gz portage > "${tmp}/output" 2>&1
assert_output '[dry-run] would update with portage'
[[ "${before}" == "$(sha256sum "${stages}/stage.tar.gz")" ]]

printf 'exit 0\n' > "${tree}/etc/profile"
make_stage
before="$(sha256sum "${stages}/stage.tar.gz")"
if run_manager update stage.tar.gz portage > "${tmp}/output" 2>&1; then
	echo "A premature profile exit was treated as a successful update" >&2
	exit 1
fi
[[ "${before}" == "$(sha256sum "${stages}/stage.tar.gz")" ]]
assert_output "stage changes will not be saved"
printf 'export STAGE_PROFILE_ACTIVE=loaded\nif [[ -f /fail-profile ]]; then return 1; fi\n' > "${tree}/etc/profile"

touch "${tree}/fail-init" "${tree}/fail-profile"
make_stage
run_manager update stage.tar.gz portage > "${tmp}/output" 2>&1
assert_output 'Warning: env-update failed; continuing'
assert_output 'Warning: could not load /etc/profile; continuing'
assert_output 'PORTAGE:--depclean --ask=n:profile=loaded'

mv "${tree}/usr/sbin/env-update" "${tree}/usr/sbin/env-update.disabled"
make_stage
run_manager update stage.tar.gz apt > "${tmp}/output" 2>&1
assert_output 'Warning: env-update failed; continuing'
assert_output 'Dpkg::Options::=--force-confold autoremove:frontend=noninteractive:profile=loaded'

make_stage
mkdir "${tmp}/hostbin" "${tmp}/home"
printf '#!/bin/bash\nexit 1\n' > "${tmp}/hostbin/env-update"
chmod +x "${tmp}/hostbin/env-update"
printf 'export STAGE_PROFILE_ACTIVE=loaded\nreturn 1\n' > "${tmp}/profile"
printf 'export STAGE_BASHRC_ACTIVE=loaded\n' > "${tmp}/home/.bashrc"
printf 'printf "SHELL:%%s:%%s:%%s:%%s:%%s:%%s\\n" "$STAGE_PROFILE_ACTIVE" "$STAGE_BASHRC_ACTIVE" "$HOME" "$TERM" "${CC:-unset}" "${HOST_ONLY:-unset}"\nexit\n' | \
	TARBALL_FOLDER="${stages}" PATH="${tmp}/hostbin:${PATH}" HOME="${tmp}/home" TEST_PROFILE="${tmp}/profile" \
	TEST_BASHRC="${tmp}/home/.bashrc" TEST_ENV_UPDATE="${tmp}/hostbin/env-update" \
	TERM=stage-test CC=/usr/lib/ccache/bin/clang-22 HOST_ONLY=host \
	bash -c '
		source "$1"
		USE_CCACHE=NO USE_SCCACHE=NO
		chroot() {
			local init
			init="$(cat <&3)"
			init="${init/if ! . \/etc\/profile; then/if ! . \"${TEST_PROFILE}\"; then}"
			init="${init/if ! env-update; then/if ! \"${TEST_ENV_UPDATE}\"; then}"
			init="${init//\~\/.bashrc/\"${TEST_BASHRC}\"}"
			shift
			"$@" 3<<< "${init}"
		}
		tmp_folder="$2"
		tarball=stage.tar.gz
		do_chroot
	' "${root}/StormByte-StageManager" "${tmp}/source" "${tree}" > "${tmp}/output" 2>&1
assert_output 'Warning: env-update failed; continuing'
assert_output 'Warning: could not load /etc/profile; continuing'
assert_output 'SHELL:loaded:loaded:/root:stage-test:unset:unset'
if grep -Fq Reminder "${tmp}/output"; then
	echo "Unexpected chroot reminder" >&2
	exit 1
fi

echo "chroot update tests passed"
