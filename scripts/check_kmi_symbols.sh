#!/usr/bin/env bash
set -euo pipefail

# 验证编译产物满足：
# 1. 所有 android/abi_gki_aarch64* 纯符号清单中的导出符号均存在于 out/vmlinux.symvers
#    （排除 .stg / .stg.allowed_breaks / _type_visibility 等非导出符号文件）
# 2. module_layout 存在并打印其 CRC（OnePlus 13 6.6.118 原厂值为 0x4e276f37）
# 3. vmlinux 中存在未被 ThinLTO 改名的 Re-Kernel / ReKernel-X binder kprobe 符号
# 4. 确认 HMBIRD（风驰）符号已编入 vmlinux

SYMVERS="${1:?usage: check_kmi_symbols.sh <vmlinux.symvers> <android_dir> <vmlinux>}"
ANDROID_DIR="${2:?missing android dir}"
VMLINUX="${3:?missing vmlinux}"

[ -f "$SYMVERS" ] || { echo "::error::缺少 $SYMVERS"; exit 1; }
[ -f "$VMLINUX" ] || { echo "::error::缺少 $VMLINUX"; exit 1; }

python3 - "$SYMVERS" "$ANDROID_DIR" <<'PY'
import glob, os, re, sys

symvers_path, android_dir = sys.argv[1], sys.argv[2]
built_syms = {}
with open(symvers_path, "r", encoding="utf-8", errors="replace") as f:
    for line in f:
        parts = line.strip().split("\t")
        if len(parts) >= 2:
            built_syms[parts[1]] = parts[0]

print(f"已导出内核符号总数: {len(built_syms)}")
ml_crc = built_syms.get("module_layout", "MISSING")
print(f"module_layout CRC: {ml_crc}")
if ml_crc == "MISSING":
    print("::error::vmlinux.symvers 中缺少 module_layout", file=sys.stderr)
    sys.exit(1)

ident_re = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
required = set()
checked_files = []
for path in sorted(glob.glob(os.path.join(android_dir, "abi_gki_aarch64*"))):
    base = os.path.basename(path)
    if "." in base or base == "abi_gki_aarch64_type_visibility" or not os.path.isfile(path):
        continue
    checked_files.append(base)
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for raw in f:
            s = raw.strip()
            if not s or s.startswith("#") or s.startswith("["):
                continue
            if ident_re.match(s):
                required.add(s)

print(f"已核对符号清单文件 ({len(checked_files)} 个): {', '.join(checked_files[:8])}{' ...' if len(checked_files) > 8 else ''}")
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
