#!/usr/bin/env bash
#
# Fail the build if any ELF file in the target cannot be loaded by a
# Sun-3 kernel. See board/sun/sun3/readme.txt.
#
# On the Sun-3 the kernel sits at 0x0E000000, so TASK_SIZE is
# 0x0E000000 and no PT_LOAD segment of a fixed-address (ET_EXEC)
# executable may reach it. The pages are 8 KiB, so every PT_LOAD
# must also have p_vaddr and p_offset congruent modulo 8 KiB.
#
# Usable by hand as well: post-build.sh <target-dir>

set -e

TARGET="${1:-${TARGET_DIR}}"
TASK_SIZE=$((0x0E000000))
PAGE_SIZE=8192

if [ -z "${TARGET}" ] || [ ! -d "${TARGET}" ]; then
	echo "usage: $0 <target-dir>" >&2
	exit 1
fi

n_pie=0
n_lib=0
n_exec=0
n_bad=0
max_exec=0
max_dyn=0

while IFS= read -r -d '' f; do
	# Only ELF files; skip symlinks and everything else cheaply.
	[ "$(head -c 4 "${f}" | od -An -tx1 | tr -d ' \n')" = "7f454c46" ] || continue

	hdr=$(LC_ALL=C readelf -hldW "${f}" 2>/dev/null) || continue
	type=$(printf '%s\n' "${hdr}" | sed -n 's/^ *Type: *\([A-Z]*\).*/\1/p')
	case "${type}" in
	EXEC)	n_exec=$((n_exec + 1)) ;;
	DYN)
		# DF_1_PIE tells a PIE from a shared library; an INTERP
		# header does not (libc.so.6 has one).
		if printf '%s\n' "${hdr}" | grep -q 'FLAGS_1.*Flags:.* PIE'; then
			n_pie=$((n_pie + 1))
		else
			n_lib=$((n_lib + 1))
		fi
		;;
	*)	continue ;;
	esac

	rel=${f#"${TARGET}"}
	while read -r _ off vaddr _ _ memsz rest; do
		align=${rest##* }
		end=$((vaddr + memsz))
		if [ "${type}" = EXEC ]; then
			[ "${end}" -gt "${max_exec}" ] && max_exec=${end}
			if [ "${end}" -gt "${TASK_SIZE}" ]; then
				printf 'ERROR: %s: ET_EXEC PT_LOAD at 0x%08x-0x%08x, above TASK_SIZE 0x%08x\n' \
					"${rel}" "${vaddr}" "${end}" "${TASK_SIZE}" >&2
				n_bad=$((n_bad + 1))
			fi
		else
			[ "${end}" -gt "${max_dyn}" ] && max_dyn=${end}
		fi
		if [ $(((vaddr - off) % PAGE_SIZE)) -ne 0 ] || [ $((align)) -lt "${PAGE_SIZE}" ]; then
			printf 'ERROR: %s: PT_LOAD at 0x%08x (offset %#x, align %#x) is not mappable with %d byte pages\n' \
				"${rel}" "${vaddr}" "${off}" "$((align))" "${PAGE_SIZE}" >&2
			n_bad=$((n_bad + 1))
		fi
	done < <(printf '%s\n' "${hdr}" | awk '$1 == "LOAD"')
done < <(find "${TARGET}" -type f -print0)

printf 'sun3 ELF check: %d PIE executables, %d ET_EXEC executables, %d shared objects\n' \
	"${n_pie}" "${n_exec}" "${n_lib}"
printf 'sun3 ELF check: ET_EXEC segments end at most at 0x%08x, ET_DYN extent at most 0x%08x (TASK_SIZE 0x%08x)\n' \
	"${max_exec}" "${max_dyn}" "${TASK_SIZE}"

if [ "${n_bad}" -ne 0 ]; then
	echo "sun3 ELF check: ${n_bad} segment(s) cannot be loaded on a Sun-3" >&2
	exit 1
fi
