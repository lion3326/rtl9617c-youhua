#!/bin/bash
# ================================================
# diy-part1.sh —— 拉取/更新 LuCI 插件并覆盖 feed 中的旧版本
# 运行目录：上游源码根目录；时机：feeds install 之后、加载 .config 之前
#
# 本仓库插件：
#   luci-app-passwall —— 更新到最新 release（26.12.1-1 / PKG_VERSION 26.12.1）
#                        并内置 Xray 核心（INCLUDE_Xray=y）
# 已移除：openclash、ddnsto（ddns.to）、QModem
#
# ⚠ 关键：ImmortalWrt 锁定的 luci feed 自带旧版 luci-app-passwall（26.11.23）。
#   若只把新版放进 package/custom，make defconfig 会优先用 feed 里的同名包，
#   固件实际编译的仍是旧版。因此这里在拉到新版后**直接覆盖 feed 源码目录**。
# ================================================

set -u

PKG_DIR="package/custom"
mkdir -p "$PKG_DIR"

# name|repo|ref|subdir(可空)
# ref 锁定为最新稳定 release tag，保证可复现；升级时改这里即可
PLUGINS="
luci-app-passwall|https://github.com/Openwrt-Passwall/openwrt-passwall|26.12.1-1|luci-app-passwall
"

clone() {
  local url="$1" dir="$2" ref="$3"
  # -b 同时接受 branch 和 tag；--depth 1 只取该 ref 的快照
  git clone --depth 1 -b "$ref" "$url" "$dir" >/dev/null 2>&1
}

add_plugin() {
  local name="$1" url="$2" ref="$3" sub="$4"

  local tmp src=""
  tmp="$(mktemp -d)/src"
  if ! clone "$url" "$tmp" "$ref"; then
    echo "::error::$name 拉取失败（ref=$ref）"
    return 1
  fi

  if [ -n "$sub" ] && [ -f "$tmp/$sub/Makefile" ]; then
    src="$tmp/$sub"
  elif [ -f "$tmp/$name/Makefile" ]; then
    src="$tmp/$name"
  elif [ -f "$tmp/Makefile" ]; then
    src="$tmp"
  fi

  if [ -z "$src" ]; then
    echo "::error::$name 未找到 Makefile"
    return 1
  fi

  rm -rf "$PKG_DIR/$name"
  cp -r "$src" "$PKG_DIR/$name"
  echo "✅ $name -> $PKG_DIR/$name"

  # 覆盖 feeds/luci 里的同名旧版，确保 make defconfig 用的是新版本
  local feed_dir="feeds/luci/applications/$name"
  if [ -d "$feed_dir" ]; then
    rm -rf "$feed_dir"
    cp -r "$src" "$feed_dir"
    echo "✅ 已覆盖 feed 旧版: $feed_dir"
  else
    echo "::warning::未找到 feed 目录 $feed_dir，仅 package/custom 中有 $name"
  fi

  local ver
  ver=$(grep -m1 '^PKG_VERSION:=' "$PKG_DIR/$name/Makefile" 2>/dev/null | sed 's/.*:=[[:space:]]*//')
  echo "✅ $name 版本: ${ver:-未知}（ref=$ref）"
}

FAILED=0
while IFS='|' read -r name url ref sub; do
  [ -z "$name" ] && continue
  add_plugin "$name" "$url" "$ref" "$sub" || FAILED=1
done <<EOF
$PLUGINS
EOF

# ============================================================
# honk（Rust/eBPF 透明代理）—— 与 PassWall 并存
#   1) chen6969/openwrt-honk：把 honk 与 luci-app-honk 放进 package/custom
#   2) honk 的 Makefile include feeds/packages/lang/rust/rust-package.mk，
#      故用 honk 官方 CI 同款、固定 commit 的 sbwml/packages_lang_rust
#      覆盖 feeds/packages/lang/rust（保证 rust/host 与工具变量可用）
# ============================================================
HONK_FEED_REPO="https://github.com/chen6969/openwrt-honk.git"
RUST_FEED_REPO="https://github.com/sbwml/packages_lang_rust.git"
RUST_FEED_COMMIT="2006dff59caa09bc3bc22ffdc84df2aa1c8d0c8a"

honk_tmp="$(mktemp -d)/honk"
if ! clone "$HONK_FEED_REPO" "$honk_tmp" "main"; then
  echo "::error::honk feed 拉取失败"
  FAILED=1
else
  for hp in honk luci-app-honk; do
    if [ -f "$honk_tmp/$hp/Makefile" ]; then
      rm -rf "$PKG_DIR/$hp"
      cp -r "$honk_tmp/$hp" "$PKG_DIR/$hp"
      echo "✅ $hp -> $PKG_DIR/$hp"
    else
      echo "::error::honk feed 缺少 $hp/Makefile"
      FAILED=1
    fi
  done
fi

RUST_FEED_DIR="feeds/packages/lang/rust"
rm -rf "$RUST_FEED_DIR"
if ! git clone --quiet "$RUST_FEED_REPO" "$RUST_FEED_DIR" 2>/dev/null; then
  echo "::error::Rust feed 拉取失败（honk 编译依赖）"
  FAILED=1
else
  git -C "$RUST_FEED_DIR" checkout --quiet --detach "$RUST_FEED_COMMIT" || {
    echo "::error::Rust feed 切换固定 commit 失败"
    FAILED=1
  }
  echo "✅ Rust feed -> $RUST_FEED_DIR @ ${RUST_FEED_COMMIT}"
fi

if [ "$FAILED" -ne 0 ]; then
  echo "::error::插件拉取失败，终止编译以免产出缺少 PassWall/honk 的固件"
  exit 1
fi

echo "diy-part1.sh 完成（PassWall 最新版 + honk；已移除 openclash/ddnsto/QModem）"
