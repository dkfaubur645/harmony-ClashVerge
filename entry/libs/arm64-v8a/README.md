此目录用于放置 mihomo 内核的 OHOS aarch64 构建产物 `libmihomo.so`。

应用通过 `childProcessManager.startNativeChildProcess('libmihomo.so:Main', ...)` 拉起内核。
编译方法与入口约定见工程根目录 `docs/BUILD-CORE.md`。

放入后重新构建 HAP 即可打包。
