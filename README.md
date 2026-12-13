# RTL9617C 友华 PT1500-H10 定制固件（Xray 版）

本目录是基于 `luxinxin0378-create/rtl9617c-youhua` 的提交
`71acdceb98b9c09153f245cf19334336388f7620` 生成的定制配置，目标分支建议名为
`pt1500-h10-xray`。上游源码仍为 `crysister/rtl9617c-immortalwrt`（master）。

## 相对基线的改动

1. **只编译一款机型**：`build.yml` 的 matrix 仅保留 `youhua_pt1500_h10_2p5g`。
2. **去掉插件**：`openclash`、`ddns-go`、`adguardhome`、`ddnsto`（ddns.to）——
   从 `configs/common.config` 移除对应 `CONFIG_PACKAGE_*`，并从 `scripts/diy-part1.sh`
   移除 openclash 与 ddnsto 的源码拉取/修补逻辑；`defconfig.sh` 增加反向校验。
3. **保留 PassWall 并加 Xray 内核**：`CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Xray=y`
   （`xray-core` 来自已 pin 的 immortalwrt packages feed），其余 passwall 内核/插件保持关闭。
4. **修复概述页 CPU 温度显示**：基线 `71acdce` **未修复**该 bug（修复是在其后的
   `aac6223` 中才加入的）。这里按等价方式启用 `CONFIG_PACKAGE_autocore=y`，
   使 LuCI 状态概览页在“架构”后显示 CPU 频率/温度。

## 如何应用并触发云编译

当前 WorkBuddy 的 GitHub 连接器为只读（写入返回 403），因此改动已在此目录备好。
请在本机用你自己的 GitHub 凭据 push（需有 `lion3326/rtl9617c-youhua` 写权限）：

```bash
cd rtl9617c-youhua-pt1500-h10-xray
git init
git remote add origin https://github.com/lion3326/rtl9617c-youhua.git
git fetch --depth=1 origin 71acdceb98b9c09153f245cf19334336388f7620
git checkout -b pt1500-h10-xray FETCH_HEAD
# 用本目录内容覆盖同名文件后：
git add -A
git commit -m "build: H10 only, passwall+xray, drop openclash/ddns-go/adguardhome/ddnsto, fix overview CPU temp"
git push -u origin pt1500-h10-xray
```

push 到 `pt1500-h10-xray` 会自动触发 `Build RTL9617C 友华固件 (PT1500-H10 / Xray)`。
也可以在 Actions 页面手动 Run workflow（`ignore_cache` 可选 `true` 强制全量重编）。

固件产物：`bin/targets/rtl9617c/generic/*.itb`，会同时上传 Artifacts 与 Release
（tag 形如 `rtl9617c-youhua-pt1500-h10-xray-YYYYMMDD-HHMM`）。
