#!/usr/bin/env bash
set -euo pipefail

# 验证编译产物满足：
# 1. 所有 android/abi_gki_aarch64* 清单中的导出符号均存在于 out/vmlinux.symvers
# 2. vmlinux 中存在未被 ThinLTO 改名的 Re-Kernel / ReKernel-X binder kprobe 符号
# 3. 确认 HMBIRD（风驰）初始化符号已编入 vmlinux

SYMVERS="${1:?usage: check_kmi_symbols.sh <vmlinux.symvers> <android_dir> <vmlinux>}"
ANDROID_DIR="${2:?missing android dir}"
VMLINUX="${3:?missing vmlinux}"

[ -f "$SYMVERS" ] || { echo "::error::缺少 $SYMVERS"; exit 1; }
[ -f "$VMLINUX" ] || { echo "::error::缺少 $VMLINUX"; exit 1; }

python3 - "$SYMVERS" "$ANDROID_DIR" <<'PY'
import glob, os, sys

symvers_path, android_dir = sys.argv[1], sys.argv[2]
built_syms = {}
with open(symvers_path, "r", encoding="utf-8", errors="replace") as f:
    for line in f:
        parts = line.strip().split("\t")
        if len(parts) >= 2:
            built_syms[parts[1]] = parts[0]

print(f"已导出内核符号总数: {len(built_syms)}")
print(f"module_layout CRC: {built_syms.get('module_layout', 'MISSING')}")
if "module_layout" not in built_syms:
    print("::error::vmlinux.symvers 中缺少 module_layout", file=sys.stderr)
    sys.exit(1)

required = set()
symbol_lists = sorted(glob.glob(os.path.join(android_dir, "abi_gki_aarch64*")))
for path in symbol_lists:
    if path.endswith(".xml") or path.endswith(".stg") or not os.path.isfile(path):
        continue
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for raw in f:
            s = raw.strip()
            if not s or s.startswith("#") or s.startswith("["):
                continue
            required.add(s)

if not required:
    print("::warning::未找到 android/abi_gki_aarch64* 符号清单，跳过清单比对")
else:
    missing = sorted(required - set(built_syms))
    print(f"GKI/厂商符号清单总数: {len(required)}，缺失: {len(missing)}")
    if missing:
        print("::error::以下受保护 GKI/厂商符号缺失（最多显示前 40 个）:", file=sys.stderr)
        for m in missing[:40]:
            print(f"  - {m}", file=sys.stderr)
        sys.exit(1)
    print("KMI 符号清单校验通过（0 缺失）")
PY

echo "=== 校验 Re-Kernel / ReKernel-X binder kprobe 符号 ==="
for sym in binder_proc_transaction binder_transaction_buffer_release binder_proc_dec_tmpref; do
  llvm-nm "$VMLINUX" | grep -qE " [Tt] ${sym}$" \
    || { echo "::error::vmlinux 中缺少未改名符号 ${sym}（ReKernel-X free-async 将失效）"; exit 1; }
done
echo "binder kprobe 符号校验通过"

echo "=== 校验官方风驰（HMBIRD）符号 ==="
HMBIRD_COUNT=$(llvm-nm "$VMLINUX" | grep -c " hmbird_" || true)
echo "vmlinux 中 hmbird_* 符号数: $HMBIRD_COUNT"
if [ "$HMBIRD_COUNT" -lt 20 ]; then
  echo "::error::hmbird_* 符号数量异常（$HMBIRD_COUNT），官方风驰调度可能未编入"
  exit 1
fi
echo "官方风驰（HMBIRD）符号校验通过"
