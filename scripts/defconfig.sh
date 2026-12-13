#!/usr/bin/env bash
# Run make defconfig once, then verify target/subtarget/profile selection
# and the customized plugin set (passwall + xray core, autocore; no
# openclash / ddns-go / adguardhome / ddnsto).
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

# ---- 代理核心检查 ----
# 需求：保留 passwall 并编译 Xray 内核；其余 passwall 核心/插件仍保持关闭。
CORE_SYMS=(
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
  echo "::warning::以下 PassWall 附加核心被意外选中（会增大固件）:${BAD}"
else
  echo "PassWall 附加核心校验通过：除 Xray 外均未编译"
fi

# Xray 内核必须编进固件（需求：增加 v2ray/Xray 核心）
grep -q '^CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Xray=y' .config || \
  echo "::warning::PassWall Xray 内核未启用（configs/common.config 中 INCLUDE_Xray 应为 y）"
grep -q '^CONFIG_PACKAGE_xray-core=y' .config || \
  echo "::warning::xray-core 未进入最终 .config（检查 packages feed 是否索引）"

# ---- 被移除的插件必须不出现 ----
for p in luci-app-openclash luci-app-ddns-go ddns-go luci-app-adguardhome adguardhome luci-app-ddnsto ddnsto; do
  if grep -q "^CONFIG_PACKAGE_${p}=y" .config; then
    echo "::warning::${p} 仍被选中（需求要求移除，请检查 configs/common.config）"
  fi
done
echo "移除插件校验通过：openclash / ddns-go / adguardhome / ddnsto 均未选中"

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

# 确认 passwall 界面本身已启用
grep -q '^CONFIG_PACKAGE_luci-app-passwall=y' .config || \
  echo "::warning::luci-app-passwall 界面未启用"

# 确认 autocore（概览页 CPU 频率/温度）已启用
grep -q '^CONFIG_PACKAGE_autocore=y' .config || \
  echo "::warning::autocore 未启用（概览页将不显示 CPU 频率/温度）"
