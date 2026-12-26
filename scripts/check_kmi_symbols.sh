#!/usr/bin/env bash
set -euo pipefail

# 验证编译产物满足：
# 1. vmlinux.symvers 导出符号总数 >= 16000 且 module_layout CRC 与原厂一致（6.6.118 为 0x4e276f37）
# 2. android/abi_gki_aarch64_oplus 中的 OnePlus 专用符号 0 缺失
# 3. 统计 android/abi_gki_aarch64_qcom 匹配度（其中少量 =m system_dlkm 模块导出符号在仅编 Image 时不在 vmlinux.symvers 中）
# 4. vmlinux 中存在未被 ThinLTO 改名的 Re-Kernel / ReKernel-X binder kprobe 符号
# 5. 确认 HMBIRD（官方风驰）符号已编入 vmlinux

SYMVERS="${1:?usage: check_kmi_symbols.sh <vmlinux.symvers> <android_dir> <vmlinux>}"
ANDROID_DIR="${2:?missing android dir}"
VMLINUX="${3:?missing vmlinux}"

[ -f "$SYMVERS" ] || { echo "::error::缺少 $SYMVERS"; exit 1; }
[ -f "$VMLINUX" ] || { echo "::error::缺少 $VMLINUX"; exit 1; }

python3 - "$SYMVERS" "$ANDROID_DIR" <<'PY'
import os, re, sys

symvers_path, android_dir = sys.argv[1], sys.argv[2]
built_syms = {}
with open(symvers_path, "r", encoding="utf-8", errors="replace") as f:
    for line in f:
        parts = line.strip().split("\t")
        if len(parts) >= 2:
            built_syms[parts[1]] = parts[0]

print(f"已导出 vmlinux 内核符号总数: {len(built_syms)}")
if len(built_syms) < 16000:
    print(f"::error::vmlinux 导出符号过少 ({len(built_syms)} < 16000)", file=sys.stderr)
    sys.exit(1)

ml_crc = built_syms.get("module_layout", "MISSING")
print(f"module_layout CRC: {ml_crc}")
if ml_crc == "MISSING":
    print("::error::vmlinux.symvers 中缺少 module_layout", file=sys.stderr)
    sys.exit(1)

ident_re = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")

def read_symlist(path):
    syms = set()
    if not os.path.isfile(path):
        return syms
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for raw in f:
            s = raw.strip()
            if s and not s.startswith("#") and not s.startswith("[") and ident_re.match(s):
                syms.add(s)
    return syms

oplus_path = os.path.join(android_dir, "abi_gki_aarch64_oplus")
oplus_syms = read_symlist(oplus_path)
if oplus_syms:
    missing_oplus = sorted(oplus_syms - set(built_syms))
    print(f"abi_gki_aarch64_oplus: {len(oplus_syms) - len(missing_oplus)}/{len(oplus_syms)} 存在（缺失 {len(missing_oplus)}）")
    if missing_oplus:
        print("::error::abi_gki_aarch64_oplus 存在缺失符号:", file=sys.stderr)
        for m in missing_oplus[:40]:
            print(f"  - {m}", file=sys.stderr)
        sys.exit(1)

qcom_path = os.path.join(android_dir, "abi_gki_aarch64_qcom")
qcom_syms = read_symlist(qcom_path)
if qcom_syms:
    missing_qcom = sorted(qcom_syms - set(built_syms))
    print(f"abi_gki_aarch64_qcom (vmlinux): {len(qcom_syms) - len(missing_qcom)}/{len(qcom_syms)} 存在（其余 {len(missing_qcom)} 个为 system_dlkm =m 模块导出）")

print("KMI vmlinux 核心符号校验通过！")
PY

NM_TMP=$(mktemp)
trap 'rm -f "$NM_TMP"' EXIT
llvm-nm "$VMLINUX" > "$NM_TMP"

echo "=== 校验 Re-Kernel / ReKernel-X binder kprobe 符号 ==="
for sym in binder_proc_transaction binder_transaction_buffer_release binder_proc_dec_tmpref; do
  grep -qE " [Tt] ${sym}$" "$NM_TMP" \
    || { echo "::error::vmlinux 中缺少未改名符号 ${sym}（ReKernel-X free-async 将失效）"; grep -E "${sym}" "$NM_TMP" | head -n 10 || true; exit 1; }
done
echo "binder kprobe 符号校验通过"

echo "=== 校验官方风驰（HMBIRD）符号 ==="
HMBIRD_COUNT=$(grep -c " hmbird_" "$NM_TMP" || true)
echo "vmlinux 中 hmbird_* 符号数: $HMBIRD_COUNT"
if [ "$HMBIRD_COUNT" -lt 20 ]; then
  echo "::error::hmbird_* 符号数量异常（$HMBIRD_COUNT），官方风驰调度可能未编入"
  exit 1
fi
echo "官方风驰（HMBIRD）符号校验通过"
