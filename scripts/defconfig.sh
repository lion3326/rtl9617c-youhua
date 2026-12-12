#!/usr/bin/env bash
# Run make defconfig once, then verify target/subtarget/profile selection
# and that proxy plugin cores are NOT selected (user downloads them himself).
set -euo pipefail

SRC="${1:-$(pwd)}"
cd "$SRC"

make defconfig

grep -q '^CONFIG_TARGET_rtl9617c=y' .config || {
  echo "::error::目标平台未选中 CONFIG_TARGET_rtl9617c"; exit 1; }
grep -q '^CONFIG_TARGET_rtl9617c_generic=y' .config || {
  echo "::error::Subtarget 未选中 CONFIG_TARGET_rtl9617c_generic"; exit 1; }

N=$(grep -c '^CONFIG_TARGET_rtl9617c_generic_DEVICE_.*=y' .config || true)
if [ "$N" -ne 1 ]; then
  echo "::error::应只选中 1 个机型，实际 $N 个"
  grep '^CONFIG_TARGET_rtl9617c_generic_DEVICE_' .config || true
  exit 1
fi

echo "配置校验通过: $(grep '^CONFIG_TARGET_rtl9617c_generic_DEVICE_.*=y' .config)"

# ---- 确认 Xray 核心已内置（用户要求：刷机即用，无需自行下载）----
grep -q '^CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Xray=y' .config || \
  echo "::warning::Xray 核心未启用（INCLUDE_Xray 应为 y），固件将不含 xray-core"
grep -q '^CONFIG_PACKAGE_xray-core=y' .config || \
  echo "::warning::xray-core 未被选中，检查 packages feed 与 golang/host 依赖"

# ---- 代理核心检查：除 Xray 外，这些核心不该被编进固件（体积大头）----
# Xray 是本次唯一要内置的核心；其余 sing-box / shadowsocks-rust 等仍关闭
CORE_SYMS=(
  "PACKAGE_luci-app-passwall_INCLUDE_Xray_Plugin"
  "PACKAGE_luci-app-passwall_INCLUDE_SingBox"
  "PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Rust_Client"
  "PACKAGE_luci-app-passwall_INCLUDE_ShadowsocksR_Libev_Client"
  "PACKAGE_luci-app-passwall_INCLUDE_V2ray_Plugin"
  "PACKAGE_luci-app-passwall_INCLUDE_Simple_Obfs"
  "PACKAGE_luci-app-passwall_INCLUDE_Geoview"
  "PACKAGE_luci-app-passwall_INCLUDE_SmartDNS"
  "PACKAGE_luci-app-passwall_INCLUDE_Haproxy"
)
BAD=""
for s in "${CORE_SYMS[@]}"; do
  if grep -q "^CONFIG_${s}=y" .config; then
    BAD="${BAD} ${s}"
  fi
done
if [ -n "$BAD" ]; then
  echo "::warning::以下 PassWall 核心被意外选中（会增大固件）:${BAD}"
  echo "::warning::如需精简，请确认 configs/common.config 中对应 INCLUDE_*=n"
else
  echo "代理核心校验通过：仅内置 Xray，其余核心未编译"
fi

# 确认 RTL9617C 专用界面插件 + FXS 底层依赖已在 defconfig 展开后的 .config 中
# 注意：这里检查的是 make defconfig 之后真实生效的 .config，不是我们写入的那几行，
# 因此任何因依赖不满足被 defconfig 踢掉的包都会在这里暴露。
for p in luci-app-rtl9617c-pe luci-app-rtl9617c-pon luci-app-rtl9617c-fxs \
         kmod-rtl9617c-fxs rtl9617c-fxs-tools kmod-sound-core; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || \
    echo "::warning::${p} 未在最终 .config 中启用（依赖不满足或 feed 未索引）"
done

# 简体中文：luci i18n 包是 HIDDEN，必须靠 LUCI_LANG_zh_Hans 拉入
grep -q "^CONFIG_LUCI_LANG_zh_Hans=y" .config || \
  echo "::warning::简体中文语言未启用（缺少 CONFIG_LUCI_LANG_zh_Hans=y）"
grep -q 'luci-i18n-base-zh-cn' .config && \
  echo "简体中文语言包校验通过：base-zh-cn 已在 .config" || \
  echo "::warning::luci-i18n-base-zh-cn 未进入 .config"

# 确认 QoS v2 面板与 DPI 引擎已启用
for p in luci-app-rtl9617c-qos-v2; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || \
    echo "::warning::${p} 未启用（检查 rtl9617c feed 是否索引）"
done
grep -q "^CONFIG_PACKAGE_luci-app-rtl9617c-qos-v2_WITH_DPI=y" .config || \
  echo "::warning::QoS DPI 引擎未启用"

# 确认已移除的插件确实没有被编进固件
for p in luci-app-openclash luci-app-ddns-go ddns-go luci-app-adguardhome adguardhome \
         luci-app-ddnsto ddnsto \
         luci-app-qmodem-next qmodem luci-app-qmodem; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config && \
    echo "::warning::${p} 不应被启用（该构建已移除此插件）"
done

# 确认 PassWall 界面已启用
grep -q '^CONFIG_PACKAGE_luci-app-passwall=y' .config || \
  echo "::warning::luci-app-passwall 界面未启用"
# 确认 PassWall 是最新版（diy-part1.sh 应已覆盖 feed 里的 26.11.23 旧版）
PW_VER=$(grep -m1 '^PKG_VERSION:=' feeds/luci/applications/luci-app-passwall/Makefile 2>/dev/null \
  | sed 's/.*:=[[:space:]]*//')
echo "PassWall 版本（feed 源码）: ${PW_VER:-未知}"
[ "$PW_VER" = "26.12.1" ] || \
  echo "::warning::PassWall 版本不是预期的 26.12.1（实际 ${PW_VER:-未知}），feed 覆盖可能未生效"

# ---- honk（Rust/eBPF 透明代理，与 PassWall 并存）----
grep -q '^CONFIG_PACKAGE_honk=y' .config || \
  echo "::warning::honk 核心未启用（CONFIG_PACKAGE_honk）"
grep -q '^CONFIG_PACKAGE_luci-app-honk=y' .config || \
  echo "::warning::luci-app-honk 界面未启用（CONFIG_PACKAGE_luci-app-honk）"
# BTF 是 honk CO-RE eBPF 的硬依赖：内核配置层与最终 .config 两层都检查
grep -q '^CONFIG_DEBUG_INFO_BTF=y' target/linux/generic/config-6.18 2>/dev/null || \
  echo "::warning::内核 config-6.18 未开启 DEBUG_INFO_BTF，honk 运行时将无法读取 BTF"
grep -q '^CONFIG_DEBUG_INFO_BTF=y' .config 2>/dev/null || \
  echo "::warning::最终 .config 未包含 DEBUG_INFO_BTF，honk 核心可能无法启动"
echo "honk 校验完成（内核 BTF + 包选中）"
# 确认 autocore（概览页 CPU 架构/频率 + getCPUInfo/getTempInfo ubus 权限）已启用
grep -q '^CONFIG_PACKAGE_autocore=y' .config || \
  echo "::warning::autocore 未启用（概览页将不显示 CPU 架构/频率，且温度 ACL 可能缺失）"

# 确认 LuCI 概述页温度显示所依赖的 ubus 权限已就位
grep -q 'luci-mod-status-rtl9617c-temp' files/usr/share/rpcd/acl.d/luci-mod-status-rtl9617c-temp.json 2>/dev/null || \
  echo "::warning::温度显示 ACL 文件缺失"
[ -x files/sbin/tempinfo ] || \
  echo "::warning::/sbin/tempinfo 脚本缺失或不可执行，概述页将不显示处理器温度"
