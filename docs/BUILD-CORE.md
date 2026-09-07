# mihomo 内核编译指南(HarmonyOS / OHOS)

应用本身**不包含**代理内核。要在真机上获得完整的 VPN 能力,需要把
[mihomo](https://github.com/MetaCubeX/mihomo) 编译为 OHOS aarch64 的共享库
`libmihomo.so`,放入 `entry/libs/arm64-v8a/`,由应用通过
`childProcessManager.startNativeChildProcess()` 拉起。

> 未打包内核时,应用仍可作为**纯控制器**使用:在 设置 → 外部控制器 中
> 填入已在设备上运行的 mihomo 的 `external-controller` 地址与 secret 即可。

## 1. 入口约定(必须遵守)

`startNativeChildProcess` 会以如下方式调用 native 入口:

```ts
childProcessManager.startNativeChildProcess(
  'libmihomo.so:Main',            // entryPoint: 库名:函数名
  {
    entryParams: '-d <runtimeDir> -f <config.yaml> -e <tunFd>',
    fds: { 'tunFd': tunFd }        // VPN 模式才传入
  }
)
```

因此 `libmihomo.so` 必须导出 C 入口:

```c
// napi_entry.c — 编译进 wrapper
#include <string.h>
#include <stdlib.h>

int Main(const char *args);   /* OHOS child-process 入口签名 */

static int run_mihomo(int argc, char **argv);  /* 由 Go 编译产物提供(cgo/archive) */

int Main(const char *args) {
    /* 空格拆分为 argv("-e N" 的 fd 已由 fds 表继承到本进程) */
    ...
    return run_mihomo(argc, argv);
}
```

社区已有现成适配(推荐直接使用):

- **FlClash 的 OHOS core**(FlClash 仓库 `core/` 目录)——提供 `Main(const char*)` 入口、
  `-e <fd>` 外部 TUN fd 支持,是本应用约定的直接来源。
- 任何导出 `Main` 且支持 `-e` 传 fd 的 mihomo OHOS 构建均可。

## 2. 方式 A: 使用 FlClash 现成内核(最快)

1. 从 FlClash Release(或其 CI 产物)下载 HarmonyOS 版内核 `.so`;
2. 更名为 `libmihomo.so` 放入 `entry/libs/arm64-v8a/`;
3. 用 DevEco Studio 重新构建安装。

## 3. 方式 B: 自行交叉编译

前置:Linux/macOS + Go 1.22+ + OHOS NDK(Command Line Tools 里的 native 目录)。

```bash
export OHOS_NDK=/path/to/DevEco-Studio/sdk/default/openharmony/native
# NDK clang:  $OHOS_NDK/llvm/bin/aarch64-unknown-linux-ohos-clang
git clone https://github.com/MetaCubeX/mihomo && cd mihomo

# 纯静态 Linux/arm64 二进制(OHOS 内核为 Linux,静态链接可直接运行,
# 但无法被 startNativeChildProcess 调用 —— 仅适合 shell/开发者模式调试)
CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -o mihomo .

# 要作为 .so 子进程宿主,需要 cgo wrapper + OHOS 工具链:
# 参见 scripts/build-mihomo-ohos.sh(模板,按本地环境调整路径)
```

`scripts/build-mihomo-ohos.sh` 给出了完整流程模板:
1. 写一个 `main.c` wrapper,导出 `Main(const char* args)`,内部空格切分参数后调用
   `int mihomo_main(int argc, char** argv)`;
2. Go 侧 `-buildmode=c-archive` 产出 `libmihomo.a`(cgo 绑定 `mihomo_main`);
3. 用 OHOS NDK clang 把 wrapper + `libmihomo.a` 链接为 `libmihomo.so`;
4. 产物放入 `entry/libs/arm64-v8a/`。

## 4. TUN / VPN 模式

- 应用侧 `VpnExtAbility` 通过 `vpnExtension.createVpnConnection().create(config)` 创建 TUN,
  得到 fd,并以 `fds: { tunFd }` + `-e <fd>` 传给内核;
- 内核侧需支持"从外部 fd 打开 TUN 设备"(FlClash OHOS core 已实现);
- 内核自身出站流量不应再进 TUN 死循环:由内核内部标记处理;应用也会调用
  `protectProcessNet()` 兜底。

## 5. 验证

打包安装后:

1. 设置 → 外部控制器保持默认 `127.0.0.1:9090`;
2. 首页打开 VPN 开关;
3. 设置页"内核状态"显示 `mihomo vX.X.X` 即拉起成功;
4. 若显示"未检测到内核":`hdc shell hilog | grep ClashVerge` 查看启动错误,
   常见原因是 .so 未导出 `Main` 或未随 HAP 打包(检查 HAP 内 `libs/arm64-v8a/`)。
