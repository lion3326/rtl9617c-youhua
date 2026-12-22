#!/usr/bin/env bash
# Run make defconfig once, then verify target/subtarget/profile selection
# and check that optional packages selected in configs/common.config survived.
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

# 确认 ddns-go 已启用（ddnsto 已移除）
for p in luci-app-ddns-go; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || \
    echo "::warning::${p} 未启用（检查源码源/包名是否正确）"
done

# 确认 OpenClash 界面已启用（PassWall 已移除）
grep -q '^CONFIG_PACKAGE_luci-app-openclash=y' .config || \
  echo "::warning::luci-app-openclash 界面未启用"

# 确认 PassWall 及其核心确实没有编入固件
if grep -qE '^(CONFIG_PACKAGE_luci-app-passwall(_INCLUDE_[A-Za-z0-9_]+)?)=y' .config; then
  echo "::warning::检测到 PassWall 相关包仍被启用："
  grep -E '^(CONFIG_PACKAGE_luci-app-passwall(_INCLUDE_[A-Za-z0-9_]+)?)=y' .config
else
  echo "✅ PassWall 及其核心未编入固件"
fi

# 确认 autocore（概览页 CPU 频率/温度）已启用
grep -q '^CONFIG_PACKAGE_autocore=y' .config || \
  echo "::warning::autocore 未启用（概览页将不显示 CPU 频率/温度）"
