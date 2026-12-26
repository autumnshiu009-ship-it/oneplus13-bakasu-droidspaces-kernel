# OnePlus 13 (SM8750 / PJZ110) 自定义 GKI 6.6 内核云编译仓库

面向 **一加 13（PJZ110 / CPH2649 / CPH2653 / CPH2655，SM8750）** 的独立 GitHub Actions 内核构建仓库，基于官方 `OnePlusOSS` 6.6.118 内核源码，无私有仓库依赖，开箱即用。

## 集成特性一览

- **官方风驰内核还原（HMBIRD 调度框架）**：
  - 集成 `patches/fengchi_oneplus_13_b.patch`（还原一加官方开源中删减的 `kernel/sched/hmbird/` 完整风驰调度栈，`CONFIG_HMBIRD_SCHED=y`）
  - 集成 `patches/04-fengchi-sm8750-cores.patch`（适配骁龙 8 至尊版 6+2 CPU 拓扑）
  - 保留原厂 `6.6.118-android15-8-o-4k` KMI 与加固基线（`CFI_CLANG`、`SHADOW_CALL_STACK`、`DYNAMIC_SCS`、`KASAN_HW_TAGS`），确保原厂 `vendor_dlkm` / `system_dlkm` 模块完整加载
- **Root 与隐蔽**：
  - **BakaSU**（`Baka-SU/BakaSU`，支持多管理器）
  - **SUSFS v2.4.0**（`simonpunk/susfs4ksu`，含编译期静默日志修复）
  - **Baseband-Guard**（防砖分区保护 LSM，不拦截正常刷写 boot/recovery）
  - **Unicode 不可见字符绕过修复** + `/proc/config.gz` 脱敏（过滤 `KSU` / `SUSFS` / `BBG` / `NOMOUNT` 配置行）
- **NoMount 内核支持**：
  - 内置 **NoMount v2.4.0**（`maxsteeel/nomount`，`CONFIG_NOMOUNT=y`），可直接搭配 `spk-eq-v4.1.zip` 等 NoMount 模块使用
- **DroidSpaces 完整支持（GKI 6.6 0-KMI 方案）**：
  - `patches/01-droidspaces-sysvipc-kabi.patch`：将 `sysvsem` / `sysvshm` 迁入 `task_struct` 未使用的 `ANDROID_KABI_RESERVE(6,7,8)` 槽位（避开一加已占用的 1/2/3 槽位），确保 `CONFIG_SYSVIPC=y` 不破坏 GKI kABI
  - `patches/ghost-task-for-midas.patch`：修复开启 `CONFIG_PID_NS=y` 后，一加闭源 `oplus_bsp_midas.ko` 调用 `find_task_by_vpid()` 返回空指针引发内核崩溃的问题
  - `patches/ntsync_base.patch` + `patches/ntsync_compat_android15-6.6.patch`：内置 `/dev/ntsync`（供容器内 Wine / Winlator 使用）
  - 开启官方 GKI 安全容器配置（`SYSVIPC`、`POSIX_MQUEUE`、`PID_NS`、`IPC_NS`、`USER_NS`、`DEVTMPFS`、`OVERLAY_FS`、`TMPFS_XATTR`、`TMPFS_POSIX_ACL`、IPv4/IPv6 NAT、`MACVLAN`、`IP_SET`），同时显式关闭会破坏 GKI ABI 的 `CFS_BANDWIDTH` / `CGROUP_PIDS`
- **OPAirDrop & 墓碑模块兼容**：
  - 默认版本串钉死为 `6.6.118-android15-8-o-4k`，完美匹配原厂模块与 `OPAirDrop-1.0.8-sm8750.apk` 内置的 `qca_cld3_peach_v2.ko` 等模块 KMI
  - `patches/02-binder-rekernel-symbols.patch` 保护 ThinLTO 下的 3 个 binder kprobe 符号，每次构建同步编译并打包匹配当前内核的 **Re-Kernel v11.7**（Freezeit 用）与 **ReKernel-X v1.6**（NoActive 用）独立模块包

## 使用方法（GitHub Actions 云编译）

1. 在 GitHub 上新建一个仓库（公开或私有均可），将本目录推送上去：
   ```bash
   cd oneplus13-bakasu-droidspaces-kernel
   git init -b main
   git add .
   git commit -m "init: OnePlus 13 BakaSU + DroidSpaces + Official Fengchi kernel builder"
   git remote add origin https://github.com/<你的用户名>/<你的仓库名>.git
   git push -u origin main
   ```
2. 打开仓库的 **Actions** → 选择 **「编译 OnePlus 13 内核 (BakaSU + DroidSpaces + 风驰)」** → 点击 **Run workflow**。
   - 默认参数即为：`oneplus/sm8750_b_16.0.0_oneplus_13` + `6.6.118-android15-8-o-4k` + BakaSU + SUSFS + NoMount + DroidSpaces + 官方风驰 + Re-Kernel / ReKernel-X。
   - 如需直接发布到 Releases，填写 `RELEASE_TAG`（例如 `v1.0.0`），并确保仓库 Settings → Actions → General → Workflow permissions 已开启 **Read and write permissions**。
3. 编译完成后（首次约 20–35 分钟，命中 ccache/ThinLTO 缓存后大幅提速），在 Run 页面底部的 **Artifacts** 下载：
   - `OP13-BakaSU-DroidSpaces-Fengchi-*.zip`：AnyKernel3 内核刷机包（**仅通过 Recovery / Kernel Flasher / HorizonKernelFlasher 刷入，切勿在 KSU 模块页刷入**）
   - `rekernel-modules`：内含 `ReKernel-*.zip` 与 `ReKernelX-*.zip`（二选一在 BakaSU 管理器「模块」页刷入，**切勿同时启用**）

## 刷机前必读安全提示

> [!CAUTION]
> **ColorOS 17 官方 `abl` 已禁用 Fastboot。** 刷入前请务必先备份原厂 `boot.img`，并确认设备具备可用的第三方 Recovery 或救砖方案。

## 刷入后验证清单

- **BakaSU + SUSFS + NoMount**：打开 BakaSU 管理器确认 Root 正常；刷入 NoMount 元模块后即可安装 `spk-eq-v4.1.zip`。
- **官方风驰（HMBIRD）**：执行 `su -c "ls /proc/hmbird_sched /proc/sys/oplus_sched_ext 2>/dev/null; dmesg | grep -i hmbird | head"` 确认风驰调度节点已就绪。
- **DroidSpaces**：打开 DroidSpaces App → **Settings → Requirements → Check Requirements**，确认所有 `[MUST HAVE]` 与 GKI `[RECOMMENDED]` 均通过（`--cpus` 与 `--pids-limit` 因 GKI ABI 限制默认置灰属正常现象）。
- **Re-Kernel / ReKernel-X**：二选一安装对应模块并重启后，`su -c "lsmod | grep rekernel"` 应看到已加载。
