### AnyKernel3 Ramdisk Mod Script
## OnePlus SM8750 (OnePlus 13 / PJZ110) · BakaSU + SUSFS + NoMount + DroidSpaces + Official Fengchi (HMBIRD)
## 严格启用机型白名单防呆，禁止跨品牌/跨平台刷入

properties() { '
kernel.string=OnePlus 13 SM8750 (BakaSU + DroidSpaces + Fengchi)
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=OP5D0DL1
device.name2=OP5D55L1
device.name3=dodge
device.name4=PJZ110
device.name5=CPH2649
device.name6=CPH2653
device.name7=CPH2655
device.name8=OP60F5L1
device.name9=OP612BL1
device.name10=pagani
device.name11=PKX110
device.name12=CPH2723
device.name13=OP6113L1
device.name14=ktm
device.name15=PLQ110
device.name16=OP60EBL1
device.name17=hummer
device.name18=PKR110
device.name19=OP615EL1
device.name20=OP6190L1
device.name21=erhai
device.name22=OPD2413
device.name23=OPD2415
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

# GKI 2.0：内核位于 boot 分区，ramdisk 位于 init_boot，仅替换 boot 内核
BLOCK=boot;
IS_SLOT_DEVICE=auto;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

. tools/ak3-core.sh;

case "$(uname -r)" in
  6.6.*) ;;
  *) abort "Unsupported kernel version: $(uname -r) (requires 6.6.x GKI). Aborting..." ;;
esac

upgrade_installed_rekernel() {
  local adb_dir="/data/adb"
  local extras_dir="${home:-$PWD}/extras"
  local rk_zip="$extras_dir/rekernel.zip"
  local rkx_zip="$extras_dir/rekernel_x.zip"
  local tool="" mode="" rk_inst=0 rkx_inst=0 d=""

  [ -d "$extras_dir" ] || return 0
  [ -d "$adb_dir" ] && [ -w "$adb_dir" ] || return 0

  if [ -x "$adb_dir/ksud" ]; then
    tool="$adb_dir/ksud"; mode="module"
  elif [ -x "$adb_dir/ksu/bin/ksud" ]; then
    tool="$adb_dir/ksu/bin/ksud"; mode="module"
  elif [ -x "$adb_dir/apd" ]; then
    tool="$adb_dir/apd"; mode="module"
  elif [ -x "$adb_dir/magisk/magisk" ]; then
    tool="$adb_dir/magisk/magisk"; mode="magisk"
  elif command -v magisk >/dev/null 2>&1; then
    tool="$(command -v magisk)"; mode="magisk"
  else
    return 0
  fi

  for d in "$adb_dir/modules/rekernel" "$adb_dir/modules_update/rekernel"; do
    [ -d "$d" ] && [ ! -f "$d/remove" ] && rk_inst=1
  done
  for d in "$adb_dir/modules/rekernel_x" "$adb_dir/modules_update/rekernel_x"; do
    [ -d "$d" ] && [ ! -f "$d/remove" ] && rkx_inst=1
  done

  if [ "$rk_inst" = 1 ] && [ "$rkx_inst" = 1 ]; then
    ui_print "! Both rekernel and rekernel_x detected; skipping auto-upgrade"
    return 0
  fi

  if [ "$rk_inst" = 1 ] && [ -f "$rk_zip" ]; then
    if [ "$mode" = "module" ]; then
      "$tool" module install "$rk_zip" >/dev/null 2>&1 && ui_print "- Upgraded companion module: rekernel"
    else
      "$tool" --install-module "$rk_zip" >/dev/null 2>&1 && ui_print "- Upgraded companion module: rekernel"
    fi
  elif [ "$rkx_inst" = 1 ] && [ -f "$rkx_zip" ]; then
    if [ "$mode" = "module" ]; then
      "$tool" module install "$rkx_zip" >/dev/null 2>&1 && ui_print "- Upgraded companion module: rekernel_x"
    else
      "$tool" --install-module "$rkx_zip" >/dev/null 2>&1 && ui_print "- Upgraded companion module: rekernel_x"
    fi
  fi
}

split_boot;
flash_boot;
upgrade_installed_rekernel || true;
## end install
