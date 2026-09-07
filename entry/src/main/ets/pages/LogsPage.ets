/**
 * 日志页: 实时内核日志 / 暂停 / 清空 / 级别过滤 / 搜索
 */
import { router } from '@kit.ArkUI';
import { AppKernel } from '../service/AppKernel';
import { Chip } from '../components/Widgets';

@Entry
@Component
struct LogsPage {
  private kernel: AppKernel = AppKernel.getInstance();
  @StorageLink('cvLogsSeq') logsSeq: number = 0;
  @State paused: boolean = false;
  @State query: string = '';
  @State filter: string = 'all';
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.kernel.watchLogs();
    this.paused = false;
  }

  aboutToDisappear(): void {
    // 返回时停掉日志订阅,减少后台开销
    this.kernel.api.stopWatching();
    this.kernel.resumeLiveAfterLogs();
  }

  private lines(): string[][] {
    const out: string[][] = [];
    for (const l of this.kernel.logLines) {
      if (this.filter !== 'all' && l.type.toLowerCase() !== this.filter) {
        continue;
      }
      if (this.query.trim().length > 0 && !l.payload.toLowerCase().includes(this.query.trim().toLowerCase())) {
        continue;
      }
      out.push([l.time, l.type, l.payload]);
    }
    return out.slice().reverse().slice(0, 400);
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(22)
          .fontColor([$r('app.color.text_primary')])
          .onClick(() => {
            router.back();
          })
        Text('日志')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Text(this.paused ? '已暂停' : '实时')
          .fontSize(11)
          .fontColor(this.paused ? $r('app.color.warn') : $r('app.color.success'))
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor($r('app.color.chip_bg'))
          .borderRadius(6)
          .onClick(() => {
            if (this.paused) {
              this.kernel.watchLogs();
              this.paused = false;
            } else {
              this.kernel.pauseLogs();
              this.paused = true;
            }
          })
        Text('清空')
          .fontSize(11)
          .fontColor($r('app.color.danger'))
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor($r('app.color.chip_bg'))
          .borderRadius(6)
          .onClick(() => {
            this.kernel.clearLogs();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      Row({ space: 6 }) {
        TextInput({ placeholder: '搜索日志' })
          .fontSize(13)
          .backgroundColor($r('app.color.chip_bg'))
          .borderRadius(10)
          .height(36)
          .layoutWeight(1)
          .onChange((v: string) => {
            this.query = v;
          })
        ForEach(['all', 'info', 'warning', 'error'], (lv: string) => {
          Text(lv === 'all' ? '全部' : lv === 'info' ? '信息' : lv === 'warning' ? '警告' : '错误')
            .fontSize(11)
            .fontColor(this.filter === lv ? '#FFFFFF' : $r('app.color.text_secondary'))
            .backgroundColor(this.filter === lv ? $r('app.color.primary') : $r('app.color.chip_bg'))
            .borderRadius(6)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .onClick(() => {
              this.filter = lv;
            })
        }, (lv: string) => lv)
      }
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 8 })

      List({ scroller: this.scroller, space: 4 }) {
        ForEach(this.lines(), (l: string[], idx: number) => {
          ListItem() {
            Column({ space: 2 }) {
              Row({ space: 6 }) {
                Text(l[0])
                  .fontSize(10)
                  .fontColor($r('app.color.text_tertiary'))
                Chip({ text: l[1].toUpperCase() })
              }
              Text(l[2])
                .fontSize(12)
                .fontColor(l[1] === 'error' ? $r('app.color.danger') :
                  l[1] === 'warning' ? $r('app.color.warn') : $r('app.color.text_primary'))
                .width('100%')
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding(10)
            .borderRadius(10)
            .backgroundColor($r('app.color.card_bg'))
          }
        }, (l: string[], idx: number) => `${idx}-${l[0]}-${l[2]}`)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .padding({ left: 12, right: 12, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
