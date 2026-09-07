/**
 * 首页: VPN 总开关 / 出站模式 / 实时速率 / 累计流量 / IP 信息 / 快捷操作
 */
import { promptAction } from '@kit.ArkUI';
import http from '@ohos.net.http';
import { AppKernel } from '../service/AppKernel';
import { T } from '../common/Theme';
import { Card, Chip, TrafficGraph } from '../components/Widgets';
import { IpInfo, TrafficPoint } from '../model/AppTypes';

@Component
export default struct HomePage {
  private kernel: AppKernel = AppKernel.getInstance();
  @StorageLink('cvVpnOn') @Watch('onStatus') vpnOn: boolean = false;
  @StorageLink('cvCoreStatus') coreStatus: string = 'stopped';
  @StorageLink('cvCoreVersion') coreVersion: string = '';
  @StorageLink('cvMode') @Watch('onStatus') mode: string = 'rule';
  @StorageLink('cvActiveProfile') activeProfile: string = '';
  @StorageLink('cvUpTotal') upTotal: number = 0;
  @StorageLink('cvDownTotal') downTotal: number = 0;
  @StorageLink('cvTrafficSeq') @Watch('onTraffic') trafficSeq: number = 0;
  @State upRate: number = 0;
  @State downRate: number = 0;
  @State ring: TrafficPoint[] = [];
  @State toggling: boolean = false;
  @State ipInfo?: IpInfo;
  @State ipLoading: boolean = false;
  @State mainGroupNow: string = '';

  aboutToAppear(): void {
    this.refreshMainGroup();
  }

  onStatus(): void {
    this.refreshMainGroup();
  }

  private refreshMainGroup(): void {
    const groups = this.kernel.getGroups();
    if (groups.length > 0) {
      this.mainGroupNow = groups[0].now ?? '';
    } else {
      const g = this.kernel.proxies['GLOBAL'];
      this.mainGroupNow = g ? (g.now ?? '') : '';
    }
  }

  onTraffic(): void {
    const ring = this.kernel.trafficRing;
    this.ring = ring.slice();
    const last = ring.length > 0 ? ring[ring.length - 1] : undefined;
    this.upRate = last ? last.up : 0;
    this.downRate = last ? last.down : 0;
  }

  private async toggleVpn(on: boolean): Promise<void> {
    if (this.toggling) {
      return;
    }
    this.toggling = true;
    try {
      await this.kernel.toggleVpn(on);
    } catch (e) {
      promptAction.showToast({ message: e instanceof Error ? e.message : '操作失败' });
      this.vpnOn = !on;
    } finally {
      this.toggling = false;
    }
  }

  private statusText(): string {
    if (this.toggling) {
      return this.vpnOn ? '正在停止…' : '正在启动…';
    }
    if (this.vpnOn) {
      return 'VPN 已连接';
    }
    if (this.coreStatus === 'running') {
      return '内核运行中(仅代理端口)';
    }
    if (this.coreStatus === 'error') {
      return '内核异常';
    }
    return '未连接';
  }

  private async refreshIp(): Promise<void> {
    this.ipLoading = true;
    try {
      const inst = http.createHttp();
      try {
        const resp = await inst.request('https://api.ip.sb/geoip', {
          method: http.RequestMethod.GET,
          header: { 'User-Agent': 'clash-verge-harmony/1.0' },
          connectTimeout: 8000,
          readTimeout: 8000,
          expectDataType: http.HttpDataType.STRING
        });
        if (resp.responseCode === 200) {
          const m = JSON.parse(resp.result as string) as Record<string, Object>;
          const info: IpInfo = {
            ip: (m['ip'] as string) ?? '',
            country: (m['country'] as string) ?? '',
            countryCode: (m['country_code'] as string) ?? '',
            city: (m['city'] as string) ?? '',
            isp: (m['organization'] as string) ?? ''
          };
          this.ipInfo = info;
        } else {
          promptAction.showToast({ message: `IP 查询失败 ${resp.responseCode}` });
        }
      } finally {
        inst.destroy();
      }
    } catch (e) {
      promptAction.showToast({ message: 'IP 查询失败' });
    } finally {
      this.ipLoading = false;
    }
  }

  build() {
    Scroll() {
      Column() {
        this.heroCard()
        this.rateCard()
        this.ipCard()
        this.actionCard()
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }

  @Builder
  heroCard() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 2 }) {
          Text(this.statusText())
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.vpnOn ? '#FFFFFF' : $r('app.color.text_primary'))
          Text(this.vpnOn ? `mihomo ${this.coreVersion}` : '点击开关建立 TUN 透明代理')
            .fontSize(12)
            .fontColor(this.vpnOn ? '#C8D4F5' : $r('app.color.text_secondary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.vpnOn })
          .selectedColor('#FFFFFF')
          .switchPointColor('#4C7DDE')
          .onChange((on: boolean) => {
            this.toggleVpn(on);
          })
      }
      .width('100%')

      if (this.vpnOn) {
        Row({ space: 6 }) {
          Text('↑ ' + T.fmtRate(this.upRate))
            .fontSize(12)
            .fontColor('#C8D4F5')
          Text('↓ ' + T.fmtRate(this.downRate))
            .fontSize(12)
            .fontColor('#C8D4F5')
        }
      }

      // 出站模式
      Row({ space: 0 }) {
        this.modeChip('rule', '规则')
        this.modeChip('global', '全局')
        this.modeChip('direct', '直连')
      }
      .backgroundColor(this.vpnOn ? '#331FFFFFF' : $r('app.color.chip_bg'))
      .borderRadius(10)
      .padding(3)

      if (this.mainGroupNow.length > 0) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.wifi'))
            .fontSize(14)
            .fontColor([this.vpnOn ? '#C8D4F5' : $r('app.color.text_secondary')])
          Text(this.mainGroupNow)
            .fontSize(13)
            .fontColor(this.vpnOn ? '#E6EDFB' : $r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(18)
    .linearGradient(this.vpnOn ? {
      angle: 135,
      colors: [['#3D6BE0', 0], ['#5B8DEF', 0.55], ['#4C7DDE', 1]]
    } : {
      angle: 135,
      colors: [['#252C3D', 0], ['#1B2130', 1]]
    })
    .margin({ left: 12, right: 12, top: 10 })
    .shadow({ radius: 12, color: this.vpnOn ? '#334C7DDE' : '#11000000', offsetY: 4 })
  }

  @Builder
  modeChip(m: string, label: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.mode === m ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.vpnOn ? (this.mode === m ? '#FFFFFF' : '#C8D4F5')
        : (this.mode === m ? $r('app.color.primary') : $r('app.color.text_secondary')))
      .backgroundColor(this.mode === m ? (this.vpnOn ? '#FFFFFF' : $r('app.color.card_bg')) : Color.Transparent)
      .borderRadius(8)
      .padding({ left: 14, right: 14, top: 6, bottom: 6 })
      .onClick(() => {
        if (this.mode !== m && !this.toggling) {
          this.kernel.setMode(m).catch((e: Object) => {
            promptAction.showToast({ message: '切换失败,请确认内核运行中' });
          });
        }
      })
  }

  @Builder
  rateCard() {
    Column({ space: 10 }) {
      Row() {
        Text('实时速率')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Row({ space: 12 }) {
          Row({ space: 4 }) {
            Circle({ width: 7, height: 7 }).fill(T.CHART_DOWN)
            Text(T.fmtRate(this.downRate))
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
          }
          Row({ space: 4 }) {
            Circle({ width: 7, height: 7 }).fill(T.CHART_UP)
            Text(T.fmtRate(this.upRate))
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
          }
        }
      }
      .width('100%')

      TrafficGraph({ points: this.ring, seq: this.trafficSeq, heightVp: 92 })

      Row() {
        this.statCol('上传', T.fmtBytes(this.upTotal))
        Divider().vertical(true).height(26).color($r('app.color.divider'))
        this.statCol('下载', T.fmtBytes(this.downTotal))
        Divider().vertical(true).height(26).color($r('app.color.divider'))
        this.statCol('订阅', this.activeProfile)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceAround)
    }
    .width('100%')
    .padding(16)
    .borderRadius(18)
    .backgroundColor($r('app.color.card_bg'))
    .margin({ left: 12, right: 12, top: 12 })
  }

  @Builder
  statCol(label: string, value: string) {
    Column({ space: 3 }) {
      Text(value)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 96 })
      Text(label)
        .fontSize(10)
        .fontColor($r('app.color.text_tertiary'))
    }
  }

  @Builder
  ipCard() {
    Column({ space: 10 }) {
      Row() {
        Text('出口 IP')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Blank()
        if (this.ipLoading) {
          LoadingProgress().size(16).color($r('app.color.primary'))
        } else {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(16)
            .fontColor([$r('app.color.text_secondary')])
            .onClick(() => {
              this.refreshIp();
            })
        }
      }
      .width('100%')

      if (this.ipInfo) {
        Row() {
          this.ipCol('IP', this.ipInfo.ip)
          this.ipCol('位置', this.ipInfo.country.length > 0 ?
            `${this.ipInfo.country} ${this.ipInfo.city}` : '-')
          this.ipCol('运营商', this.ipInfo.isp.length > 32 ? this.ipInfo.isp.slice(0, 32) : this.ipInfo.isp)
        }
        .width('100%')
      } else {
        Text('点击右上角刷新查询当前出口 IP')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .onClick(() => {
            this.refreshIp();
          })
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(18)
    .backgroundColor($r('app.color.card_bg'))
    .margin({ left: 12, right: 12, top: 12 })
  }

  @Builder
  ipCol(label: string, value: string) {
    Column({ space: 3 }) {
      Text(label)
        .fontSize(10)
        .fontColor($r('app.color.text_tertiary'))
      Text(value.length > 0 ? value : '-')
        .fontSize(12)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
  }

  @Builder
  actionCard() {
    Column({ space: 0 }) {
      this.actionRow('重启内核', this.coreVersion.length > 0 ? `内核 ${this.coreVersion}` : '内核未运行', () => {
        this.kernel.restartCore().then(() => {
          promptAction.showToast({ message: '内核已重启' });
        }).catch((e: Object) => {
          promptAction.showToast({ message: e instanceof Error ? e.message : '重启失败' });
        });
      })
      Divider().color($r('app.color.divider')).margin({ left: 4 })
      this.actionRow('关闭全部连接', '断开当前所有活动连接', () => {
        this.kernel.closeAllConnections().then(() => {
          promptAction.showToast({ message: '已关闭全部连接' });
        }).catch((e: Object) => {
          promptAction.showToast({ message: '操作失败' });
        });
      })
    }
    .width('100%')
    .borderRadius(18)
    .backgroundColor($r('app.color.card_bg'))
    .margin({ left: 12, right: 12, top: 12, bottom: 24 })
  }

  @Builder
  actionRow(title: string, sub: string, onTap: () => void) {
    Row() {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontColor($r('app.color.text_primary'))
        Text(sub)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width('100%')
    .padding(14)
    .onClick(() => onTap())
  }
}
