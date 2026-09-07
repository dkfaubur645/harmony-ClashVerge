#!/usr/bin/env bash
# 将 mihomo 编译为 HarmonyOS(OHOS) aarch64 的 libmihomo.so
# 供 harmony-ClashVerge 通过 startNativeChildProcess('libmihomo.so:Main') 拉起
#
# 用法:
#   OHOS_NDK=/path/to/ohos-native ./scripts/build-mihomo-ohos.sh /path/to/mihomo-src
#
# 产物: 当前目录 libmihomo.so → 拷贝到 entry/libs/arm64-v8a/
set -euo pipefail

OHOS_NDK="${OHOS_NDK:?请设置 OHOS_NDK 指向 DevEco SDK 的 openharmony/native 目录}"
SRC="${1:?用法: $0 /path/to/mihomo-src}"
OUT="$(cd "$(dirname "$0")/.." && pwd)/build-core"
mkdir -p "$OUT"

CC="$OHOS_NDK/llvm/bin/aarch64-unknown-linux-ohos-clang"
AR="$OHOS_NDK/llvm/bin/llvm-ar"
for t in "$CC" "$AR"; do
  [ -x "$t" ] || { echo "缺少工具: $t (检查 DevEco Command Line Tools native 组件)"; exit 1; }
done

# ---------- 1. Go c-archive: 导出 mihomo_main ----------
pushd "$SRC"
cat > "$OUT/go_main.go" <<'EOF'
package main

/*
#include <stdlib.h>
int mihomo_main(int argc, char** argv);
*/
import "C"
import (
	"os"
	"strings"

	"github.com/metacubex/mihomo/hub" // 若版本路径不同,替换为实际的 main 入口包
)

//export mihomo_main
func mihomo_main(argc C.int, argv **C.char) C.int {
	args := make([]string, 0, argc)
	for i := 0; i < int(argc); i++ {
		p := *(**C.char)(unsafe.Pointer(uintptr(unsafe.Pointer(argv)) + uintptr(i)*unsafe.Sizeof(uintptr(0))))
		args = append(args, C.GoString(p))
	}
	// 参考仓库根目录 main.go: hub.Parse 会在收到 -v 等参数时打印并退出
	hub.Parse(args)
	os.Exit(0)
	return 0
}

func main() {}
EOF
cp "$OUT/go_main.go" ./go_main_ohos.go
# unsafe 需要显式 import
sed -i 's|"os"\n\t"strings"|&|' go_main_ohos.go

CGO_ENABLED=1 \
CC="$CC" \
GOOS=android GOARCH=arm64 \
go build -trimpath -buildmode=c-archive -o "$OUT/libmihomo.a" .
rm -f go_main_ohos.go
popd

# ---------- 2. C wrapper: 导出 Main(const char* args) ----------
cat > "$OUT/napi_entry.c" <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int mihomo_main(int argc, char **argv);

/* OHOS childProcessManager 入口签名: int Main(const char* args) */
int Main(const char *args) {
    if (args == NULL) return 1;
    /* 按空格切分为 argv("参数值均不含空格"是本应用的传参约定) */
    char *buf = strdup(args);
    char **argv = NULL;
    int argc = 0;
    char *tok = strtok(buf, " ");
    while (tok) {
        argv = realloc(argv, sizeof(char *) * (argc + 1));
        argv[argc++] = tok;
        tok = strtok(NULL, " ");
    }
    /* tun fd 已通过 ChildProcessArgs.fds 表继承到本进程,内核侧用 "-e N" 读取 */
    int rc = mihomo_main(argc, argv);
    free(buf);
    free(argv);
    return rc;
}
EOF

# ---------- 3. 链接为 libmihomo.so ----------
"$CC" -shared -fPIC -o "$OUT/libmihomo.so" \
  "$OUT/napi_entry.c" "$OUT/libmihomo.a" \
  -static-libgcc -l:libc++_static.a -lm -ldl -llog

echo "完成: $OUT/libmihomo.so"
echo "拷贝到 entry/libs/arm64-v8a/ 后重新构建 HAP"
