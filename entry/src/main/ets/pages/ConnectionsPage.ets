/**
 * 连接页: 实时活动连接列表 / 速率 / 搜索 / 排序 / 单条与全部关闭
 */
import { promptAction } from '@kit.ArkUI';
import { AppKernel } from '../service/AppKernel';
import { T } from '../common/Theme';
import { Chip } from '../components/Widgets';
import { IConnection } from '../model/ClashTypes';

@Component
export default struct ConnectionsPage {
  private kernel: AppKernel = AppKernel.getInstance();
  @StorageLink('cvConnsSeq') @Watch('onSnapshot') connsSeq: number = 0;
  @StorageLink('cvUpTotal') upTotal: number = 0;
  @StorageLink('cvDownTotal') downTotal: number = 0;
  @StorageLink('cvCoreStatus') coreStatus: string = 'stopped';
  @State list: ConnView[] = [];
  @State query: string = '';
  @State sortMode: number = 0; // 0 默认 / 1 上行 / 2 下行
  private prevBytes: Record<string, string> = {};

  aboutToAppear(): void {
    this.onSnapshot();
  }

  /** 快照 → 视图模型(与上一快照差值即近似速率,WS 约每秒推送) */
  onSnapshot(): void {
    const conns = this.kernel.getConnections();
    const nextPrev: Record<string, string> = {};
    const views: ConnView[] = [];
    for (const c of conns) {
      const key = `${c.upload}:${c.download}`;
      const prev = this.prevBytes[c.id];
      nextPrev[c.id] = key;
      let rateUp = 0;
      let rateDown = 0;
      if (prev !== undefined) {
        const pv = prev.split(':');
        rateUp = Math.max(c.upload - Number(pv[0]), 0);
        rateDown = Math.max(c.download - Number(pv[1]), 0);
      }
      views.push({
        conn: c,
        host: this.hostOf(c),
        rateUp: rateUp,
        rateDown: rateDown
      });
    }
    this.prevBytes = nextPrev;
    this.list = views;
  }

  private hostOf(c: IConnection): string {
    if (c.metadata.host && c.metadata.host.length > 0) {
      return c.metadata.host;
    }
    if (c.metadata.sniffHost && c.metadata.sniffHost.length > 0) {
      return c.metadata.sniffHost;
    }
    return c.metadata.destinationIP;
  }

  private filtered(): ConnView[] {
    let out = this.list;
    if (this.query.trim().length > 0) {
      const q = this.query.trim().toLowerCase();
      out = out.filter((v: ConnView) => {
        const c = v.conn;
        return v.host.toLowerCase().includes(q) ||
          c.metadata.destinationIP.toLowerCase().includes(q) ||
          (c.metadata.process ?? '').toLowerCase().includes(q) ||
          c.chains.join('>').toLowerCase().includes(q);
      });
    }
    if (this.sortMode === 1) {
      out = out.slice().sort((a: ConnView, b: ConnView) => b.conn.upload - a.conn.upload);
    } else if (this.sortMode === 2) {
      out = out.slice().sort((a: ConnView, b: ConnView) => b.conn.download - a.conn.download);
    } else {
      out = out.slice().sort((a: ConnView, b: ConnView) => {
        return new Date(b.conn.start).getTime() - new Date(a.conn.start).getTime();
      });
    }
    return out;
  }

  build() {
    Column() {
      this.header()
      if (this.coreStatus !== 'running') {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.paperplane'))
            .fontSize(40)
            .fontColor([$r('app.color.text_tertiary')])
          Text('内核未运行')
            .fontSize(14)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
        .padding({ top: 100 })
      } else {
        Scroll() {
          Column() {
            ForEach(this.filtered(), (v: ConnView) => {
              this.connRow(v)
            }, (v: ConnView) => v.conn.id + v.conn.upload + v.conn.download)
          }
          .width('100%')
          .padding({ bottom: 24 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.Top)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  header() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('连接')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Text('↑ ' + T.fmtBytes(this.upTotal))
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
        Text('↓ ' + T.fmtBytes(this.downTotal))
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
        SymbolGlyph($r('sys.symbol.xmark_circle'))
          .fontSize(16)
          .fontColor([$r('app.color.danger')])
          .onClick(() => {
            this.kernel.closeAllConnections().catch((e: Object) => {
              promptAction.showToast({ message: '操作失败' });
            });
          })
      }
      .width('100%')

      Row({ space: 8 }) {
        TextInput({ placeholder: '搜索主机 / IP / 进程 / 链' })
          .fontSize(13)
          .backgroundColor($r('app.color.chip_bg'))
          .borderRadius(10)
          .height(36)
          .layoutWeight(1)
          .onChange((v: string) => {
            this.query = v;
          })
        Text(['默认', '↑排序', '↓排序'][this.sortMode])
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .padding({ left: 8, right: 8, top: 5, bottom: 5 })
          .backgroundColor($r('app.color.chip_bg'))
          .borderRadius(6)
          .onClick(() => {
            this.sortMode = (this.sortMode + 1) % 3;
          })
      }
      .width('100%')

      Text(`活动连接 ${this.list.length}`)
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14 })
  }

  @Builder
  connRow(v: ConnView) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text(v.host)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Chip({ text: v.conn.metadata.network.toUpperCase() })
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(13)
          .fontColor([$r('app.color.text_tertiary')])
          .onClick(() => {
            this.kernel.closeConnection(v.conn.id).catch(() => {
            });
          })
      }
      .width('100%')

      Row({ space: 6 }) {
        Text(`${v.conn.metadata.destinationIP}:${v.conn.metadata.destinationPort}`)
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(v.conn.chains.length > 0 ? v.conn.chains.join(' › ') : v.conn.rule)
          .fontSize(10)
          .fontColor($r('app.color.primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1.2)
      }
      .width('100%')

      Row({ space: 10 }) {
        Text('↑ ' + T.fmtBytes(v.conn.upload) + (v.rateUp > 0 ? ` (${T.fmtRate(v.rateUp)})` : ''))
          .fontSize(10)
          .fontColor($r('app.color.text_secondary'))
        Text('↓ ' + T.fmtBytes(v.conn.download) + (v.rateDown > 0 ? ` (${T.fmtRate(v.rateDown)})` : ''))
          .fontSize(10)
          .fontColor($r('app.color.text_secondary'))
        Blank()
        Text(v.conn.rule)
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor($r('app.color.card_bg'))
    .margin({ left: 12, right: 12, top: 6 })
    .onClick(() => {
      this.showDetail(v);
    })
  }

  private showDetail(v: ConnView): void {
    const m = v.conn.metadata;
    promptAction.showDialog({
      title: v.host,
      message: [
        `类型: ${m.network} / ${m.type}`,
        `目标: ${m.destinationIP}:${m.destinationPort}`,
        `来源: ${m.sourceIP}:${m.sourcePort}`,
        `进程: ${m.process ?? '-'}`,
        `规则: ${v.conn.rule}(${v.conn.rulePayload})`,
        `链: ${v.conn.chains.join(' › ')}`,
        `上传: ${T.fmtBytes(v.conn.upload)}`,
        `下载: ${T.fmtBytes(v.conn.download)}`,
        `开始: ${v.conn.start}`
      ].join('\n'),
      buttons: [
        { text: '关闭连接', color: '#E5484D' },
        { text: '返回', color: '#4C7DDE' }
      ]
    }).then((r) => {
      if (r.index === 0) {
        this.kernel.closeConnection(v.conn.id).catch(() => {
        });
      }
    });
  }
}

interface ConnView {
  conn: IConnection;
  host: string;
  rateUp: number;
  rateDown: number;
}
