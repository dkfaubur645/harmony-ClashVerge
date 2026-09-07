/**
 * 公共组件: 卡片容器 / 设置行 / 标签 / 延迟徽标 / 流量图表
 */
import { T } from '../common/Theme';
import { TrafficPoint } from '../model/AppTypes';

@Component
export struct Card {
  @BuilderParam content: () => void = emptyBuilder;
  @Prop marginV: number = 8;
  @Prop padding: number | string = 16;

  build() {
    Column() {
      this.content()
    }
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(16)
    .padding(this.padding)
    .margin({ left: 12, right: 12, top: this.marginV, bottom: this.marginV })
    .alignItems(HorizontalAlign.Start)
  }
}

@Builder
function emptyBuilder(): void {
}

/** 列表行: 左标题/副标题, 右侧 slot */
@Component
export struct Row {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop showArrow: boolean = false;
  @BuilderParam rightSlot: () => void = emptyRightBuilder;
  @Prop clickable: boolean = true;
  onTap?: () => void = undefined;

  build() {
    Row() {
      Column() {
        if (this.title.length > 0) {
          Text(this.title)
            .fontSize(16)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      this.rightSlot()
      if (this.showArrow) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([$r('app.color.text_tertiary')])
          .margin({ left: 6 })
      }
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .onClick(() => {
      if (this.onTap) {
        this.onTap();
      }
    })
  }
}

@Builder
function emptyRightBuilder(): void {
}

/** 小标签 */
@Component
export struct Chip {
  @Prop text: string = '';
  @Prop colorStr: string = '';
  @Prop bgStr: string = '';

  build() {
    Text(this.text)
      .fontSize(10)
      .fontColor(this.colorStr.length > 0 ? this.colorStr : '#7B8194')
      .backgroundColor(this.bgStr.length > 0 ? this.bgStr : '#EEF0F6')
      .borderRadius(4)
      .padding({ left: 5, right: 5, top: 2, bottom: 2 })
      .maxLines(1)
  }
}

/** 延迟徽标: -2 testing / 0 超时 / ms */
@Component
export struct DelayBadge {
  @Prop delay: number = -1;
  @Prop testing: boolean = false;
  @Prop compact: boolean = false;

  build() {
    if (this.testing) {
      LoadingProgress()
        .size(this.compact ? 12 : 16)
        .color($r('app.color.primary'))
    } else if (this.delay > 0) {
      Text(T.delayText(this.delay))
        .fontSize(this.compact ? 10 : 12)
        .fontWeight(FontWeight.Medium)
        .fontColor(T.delayColor(this.delay))
    } else if (this.delay === 0) {
      Text('Timeout')
        .fontSize(this.compact ? 9 : 11)
        .fontColor(T.delayColor(0))
    } else {
      Text('--')
        .fontSize(this.compact ? 10 : 12)
        .fontColor($r('app.color.text_tertiary'))
    }
  }
}

/**
 * 实时速率图(上/下双曲线,Canvas 绘制)
 * points 为采样序列;seq 变化时触发重绘
 */
@Component
export struct TrafficGraph {
  @Prop points: TrafficPoint[] = [];
  @Prop heightVp: number = 96;
  @Prop @Watch('onSeq') seq: number = 0;
  private painter: TrafficGraphPainter = new TrafficGraphPainter();
  private ready: boolean = false;

  build() {
    Canvas(this.painter.canvas)
      .width('100%')
      .height(this.heightVp)
      .onReady(() => {
        this.ready = true;
        this.redraw();
      })
  }

  onSeq(): void {
    if (this.ready) {
      this.redraw();
    }
  }

  private redraw(): void {
    this.painter.draw(this.points, this.heightVp);
  }
}

export class TrafficGraphPainter {
  ctx: RenderingContextSettings = new RenderingContextSettings(true);
  canvas: CanvasRenderingContext2D =
    new CanvasRenderingContext2D(this.ctx, 'vp');

  draw(points: TrafficPoint[], h: number): void {
    const c = this.canvas;
    const w = Math.max(c.width, 1);
    const height = Math.max(h - 8, 1);
    c.clearRect(0, 0, w, h);
    if (points.length < 2) {
      return;
    }
    let max = 1024;
    for (const p of points) {
      if (p.down > max) {
        max = p.down;
      }
      if (p.up > max) {
        max = p.up;
      }
    }
    // 基线
    c.strokeStyle = T.CHART_GRID;
    c.lineWidth = 0.5;
    for (let i = 1; i <= 3; i++) {
      const y = height * i / 4;
      c.beginPath();
      c.moveTo(0, y);
      c.lineTo(w, y);
      c.stroke();
    }
    const n = points.length;
    const step = w / (n - 1);
    this.drawLine(points, (p: TrafficPoint): number => p.down, max, height, step, T.CHART_DOWN, true);
    this.drawLine(points, (p: TrafficPoint): number => p.up, max, height, step, T.CHART_UP, false);
  }

  private drawLine(points: TrafficPoint[], pick: (p: TrafficPoint) => number,
    max: number, height: number, step: number, color: string, fill: boolean): void {
    const c = this.canvas;
    const n = points.length;
    c.beginPath();
    for (let i = 0; i < n; i++) {
      const v = pick(points[i]);
      const y = height - Math.min(v / max, 1) * height;
      const x = i * step;
      if (i === 0) {
        c.moveTo(x, y);
      } else {
        c.lineTo(x, y);
      }
    }
    c.strokeStyle = color;
    c.lineWidth = 1.5;
    c.stroke();
    if (fill) {
      c.lineTo((n - 1) * step, height);
      c.lineTo(0, height);
      c.closePath();
      c.globalAlpha = 0.12;
      c.fillStyle = color;
      c.fill();
      c.globalAlpha = 1;
    }
  }
}
