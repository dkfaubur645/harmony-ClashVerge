# Clash Verge for HarmonyOS

参照桌面版 [clash-verge-rev](https://github.com/clash-verge-rev/clash-verge-rev)(见 `_ref/`)
移植的鸿蒙手机版 Clash/mihomo 客户端。

- **bundleName**: `com.razor.tools.clashverge`
- **内核**: mihomo(OHOS aarch64,见 `docs/BUILD-CORE.md`)
- **UI**: ArkTS / ArkUI(Stage 模型,API 24 / HarmonyOS 6.1 编译)

## 功能总览(对应桌面版页面)

| 手机页面 | 对应桌面版 | 功能 |
|---|---|---|
| 首页 | Home | VPN 总开关(TUN)、出站模式(规则/全局/直连)、实时速率图、累计流量、出口 IP、重启内核、断开全部连接 |
| 代理 | Proxies | 策略组/节点两列卡片、点击切换节点、单点测速、全组测速、默认/延迟/名称排序、组折叠 |
| 订阅 | Profiles | URL 导入(解析 `subscription-userinfo` 流量/到期)、本地 YAML 导入、切换激活(热重载)、单项/全部更新、YAML 编辑、删除 |
| 连接 | Connections | WebSocket 实时连接流、速率计算、搜索(主机/IP/进程/链)、排序、单条/全部关闭、详情 |
| 设置 | Settings | 主题(亮/暗/跟随系统)、混合端口、允许局域网、IPv6、日志等级、外部控制器地址/secret、测速 URL/超时、内核状态/重启、Geo 更新、规则与日志入口 |

## 架构

```
应用(单 HAP entry)
├── 主进程
│   ├── EntryAbility → Index(底部 5 Tab)
│   ├── AppKernel      全局编排: 状态/轮询/WS 订阅/动作(VPN开关/切订阅/改设置)
│   ├── ClashApi       mihomo RESTful(Bearer) + WebSocket(?token=) 客户端,自动重连
│   ├── ProfileManager 订阅下载/校验/落盘;runtime/config.yaml 合成(应用权威字段覆盖)
│   ├── CoreManager    startNativeChildProcess('libmihomo.so:Main') 拉起/杀停/健康检查
│   ├── Prefs          应用设置持久化(preferences)
│   └── Yaml           零依赖 YAML 子集解析/序列化(订阅与配置合成)
└── VpnExtAbility(vpn 扩展进程)
    └── createVpnConnection().create() 建 TUN → fd 经 ChildProcessArgs.fds + '-e <fd>'
        传给内核 → protectProcessNet() → DATA_TRANSFER 长驻任务保活
```

数据流(与桌面版一致):App ⇄ mihomo external controller(`127.0.0.1:9090`),
REST `Authorization: Bearer <secret>`,WS `?token=<secret>`。

## 内核说明(重要)

应用不内置代理内核。两种使用方式:

1. **完整 VPN 模式**:按 `docs/BUILD-CORE.md` 编译/获取 `libmihomo.so`
   (导出 `Main(const char*)` 入口,支持 `-e <tunFd>`),放入 `entry/libs/arm64-v8a/`
   重新打包。首页开关即可建立 TUN 透明代理。
2. **纯控制器模式**:设备上已有任意方式运行的 mihomo(如开发者调试),
   在 设置 → 外部控制器 填地址与 secret,全部管理功能可用。

## 构建

DevEco Studio 6.1+(HarmonyOS 6.1.1 / API 24 SDK)打开工程根目录,Run 即可;
或命令行:

```bash
hvigorw assembleHap   # 产物 entry/build/default/outputs/default/*.hap(未签名)
```

签名后在真机安装:`hdc install entry-default-signed.hap`。

## 目录

```
AppScope/                     应用级配置与图标
entry/src/main/ets/
  ├── entryability/           EntryAbility
  ├── vpnability/             VpnExtAbility(TUN + 内核宿主)
  ├── pages/                  Index + 5 Tab 页 + 规则/日志/编辑页
  ├── components/             卡片/延迟徽标/流量图等公共组件
  ├── service/                AppKernel/ClashApi/ProfileManager/CoreManager/Prefs/Yaml
  ├── model/                  clash API 与应用类型定义
  └── common/Theme.ets        延迟配色/流量格式化
docs/BUILD-CORE.md            mihomo OHOS 编译指南
scripts/build-mihomo-ohos.sh  交叉编译脚本模板
_ref/clash-verge-rev          桌面版参考工程(只读)
```

## 已知限制(v1)

- 订阅增强链为简化版(端口/TUN/控制器覆盖 + DNS 兜底),未实现桌面版的
  Merge/Script/规则链文件;
- 无 WebDAV 备份、流媒体解锁检测、托盘等桌面专属功能;
- 内核需自行编译打包(法务与体积考虑)。
