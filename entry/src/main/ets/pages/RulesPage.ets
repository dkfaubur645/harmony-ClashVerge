/**
 * 规则页: 规则列表 + 搜索
 */
import { router } from '@kit.ArkUI';
import { AppKernel } from '../service/AppKernel';
import { Chip } from '../components/Widgets';

@Entry
@Component
struct RulesPage {
  private kernel: AppKernel = AppKernel.getInstance();
  @State rules: string[][] = [];
  @State query: string = '';
  @StorageLink('cvRulesSeq') @Watch('onRules') rulesSeq: number = 0;

  aboutToAppear(): void {
    this.kernel.refreshRules().then(() => this.load());
  }

  onRules(): void {
    this.load();
  }

  load(): void {
    const out: string[][] = [];
    for (const r of this.kernel.rules) {
      out.push([r.type, r.payload, r.proxy]);
    }
    this.rules = out;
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
        Text('规则')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Text(`共 ${this.rules.length} 条`)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      TextInput({ placeholder: '搜索规则内容' })
        .fontSize(13)
        .backgroundColor($r('app.color.chip_bg'))
        .borderRadius(10)
        .height(38)
        .margin({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.query = v;
        })

      Scroll() {
        Column() {
          ForEach(this.filtered(), (r: string[], idx: number) => {
            Row({ space: 8 }) {
              Text(`${idx + 1}`)
                .fontSize(10)
                .fontColor($r('app.color.text_tertiary'))
                .width(30)
              Column({ space: 3 }) {
                Text(r[1])
                  .fontSize(13)
                  .fontColor($r('app.color.text_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(r[0])
                  .fontSize(10)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Chip({ text: r[2] })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor($r('app.color.card_bg'))
            .margin({ left: 12, right: 12, top: 4 })
          }, (r: string[], idx: number) => `${idx}-${r[1]}`)
        }
        .width('100%')
        .padding({ bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)
      .margin({ top: 8 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }

  private filtered(): string[][] {
    if (this.query.trim().length === 0) {
      return this.rules;
    }
    const q = this.query.trim().toLowerCase();
    return this.rules.filter((r: string[]) =>
      r[0].toLowerCase().includes(q) || r[1].toLowerCase().includes(q) || r[2].toLowerCase().includes(q));
  }
}
