/**
 * 代理页: 策略组 + 节点选择 + 延迟测试
 * 支持组折叠 / 三种排序 / 单点测速 / 全组测速
 */
import { promptAction } from '@kit.ArkUI';
import { AppKernel } from '../service/AppKernel';
import { Card, Chip, DelayBadge } from '../components/Widgets';
import { T } from '../common/Theme';
import { IProxy } from '../model/ClashTypes';

interface RNode {
  name: string;
  type: string;
  delay: number; // -1 未测 / 0 超时 / >0 ms
  testing: boolean;
}

interface RGroup {
  name: string;
  type: string;
  now: string;
  open: boolean;
  testing: boolean;
  sort: number; // 0 默认 / 1 延迟 / 2 名称
}

const SELECTABLE: string[] = ['Selector', 'URLTest', 'Fallback'];
const PRESET_NODES: string[] = ['DIRECT', 'REJECT', 'REJECT-DROP', 'PASS', 'COMPATIBLE'];

@Component
export default struct ProxiesPage {
  private kernel: AppKernel = AppKernel.getInstance();
  @StorageLink('cvProxiesSeq') @Watch('rebuild') proxiesSeq: number = 0;
  @StorageLink('cvMode') @Watch('rebuild') mode: string = 'rule';
  @StorageLink('cvCoreStatus') coreStatus: string = 'stopped';
  @State groups: RGroup[] = [];
  @State nodeMap: Record<string, RNode[]> = {};

  aboutToAppear(): void {
    this.kernel.refreshProxies();
    this.rebuild();
  }

  /** 从 kernel.proxies 重建渲染数据(保留折叠/排序/延迟) */
  rebuild(): void {
    const proxies = this.kernel.proxies;
    const prevOpen: Record<string, boolean> = {};
    const prevSort: Record<string, number> = {};
    for (const g of this.groups) {
      prevOpen[g.name] = g.open;
      prevSort[g.name] = g.sort;
    }
    const prevDelay: Record<string, number> = {};
    for (const g of this.groups) {
      const nodes = this.nodeMap[g.name];
      if (nodes) {
        for (const n of nodes) {
          prevDelay[n.name] = n.delay;
        }
      }
    }

    const outGroups: RGroup[] = [];
    const outMap: Record<string, RNode[]> = {};

    const names = Object.keys(proxies);
    const groupNames: string[] = [];
    for (const n of names) {
      const p = proxies[n];
      const isGroup = ['Selector', 'URLTest', 'Fallback', 'LoadBalance', 'Relay'].includes(p.type);
      if (!isGroup) {
        continue;
      }
      if (this.mode === 'global') {
        if (n === 'GLOBAL') {
          groupNames.push(n);
        }
      } else if (n !== 'GLOBAL') {
        groupNames.push(n);
      }
    }

    for (const gn of groupNames) {
      const p: IProxy = proxies[gn];
      const g: RGroup = {
        name: gn,
        type: p.type,
        now: p.now ?? '',
        open: prevOpen[gn] ?? true,
        testing: false,
        sort: prevSort[gn] ?? 0
      };
      outGroups.push(g);
      const members = p.all ?? [];
      const nodes: RNode[] = [];
      for (const mn of members) {
        const np = proxies[mn];
        let delay = prevDelay[mn] ?? -1;
        if (delay < 0 && np && np.history && np.history.length > 0) {
          const h = np.history[np.history.length - 1].delay;
          delay = h > 0 ? h : -1;
        }
        nodes.push({
          name: mn,
          type: np ? np.type : '',
          delay: delay,
          testing: false
        });
      }
      outMap[gn] = nodes;
    }
    this.groups = outGroups;
    this.nodeMap = outMap;
  }

  /** 触发视图刷新(nodeMap 整体替换) */
  private commit(): void {
    this.nodeMap = { ...this.nodeMap };
    this.groups = this.groups.slice();
  }

  private sorted(g: RGroup): RNode[] {
    const nodes = this.nodeMap[g.name] ?? [];
    if (g.sort === 1) {
      return nodes.slice().sort((a: RNode, b: RNode) => {
        const av = a.delay > 0 ? a.delay : 99999;
        const bv = b.delay > 0 ? b.delay : 99999;
        return av - bv;
      });
    }
    if (g.sort === 2) {
      return nodes.slice().sort((a: RNode, b: RNode) => a.name.localeCompare(b.name));
    }
    return nodes;
  }

  private async selectNode(g: RGroup, n: RNode): Promise<void> {
    if (!SELECTABLE.includes(g.type)) {
      return;
    }
    try {
      await this.kernel.api.selectProxy(g.name, n.name);
      g.now = n.name;
      this.commit();
    } catch (e) {
      promptAction.showToast({ message: '切换失败' });
    }
  }

  private async testNode(g: RGroup, n: RNode): Promise<void> {
    if (PRESET_NODES.includes(n.name)) {
      promptAction.showToast({ message: '内置节点无需测速' });
      return;
    }
    n.testing = true;
    this.commit();
    try {
      const d = await this.kernel.api.getProxyDelay(n.name,
        this.kernel.cfg.urlTest, this.kernel.cfg.timeout);
      n.delay = d;
    } catch (e) {
      n.delay = -1;
      promptAction.showToast({ message: '测速失败' });
    } finally {
      n.testing = false;
      this.commit();
    }
  }

  private async testGroup(g: RGroup): Promise<void> {
    if (g.testing) {
      return;
    }
    g.testing = true;
    const nodes = this.nodeMap[g.name] ?? [];
    for (const n of nodes) {
      if (!PRESET_NODES.includes(n.name)) {
        n.testing = true;
      }
    }
    this.commit();
    try {
      const result = await this.kernel.api.getGroupDelay(g.name,
        this.kernel.cfg.urlTest, this.kernel.cfg.timeout);
      for (const n of nodes) {
        if (PRESET_NODES.includes(n.name)) {
          continue;
        }
        const d = result[n.name];
        n.delay = d !== undefined && d > 0 ? d : 0;
        n.testing = false;
      }
    } catch (e) {
      promptAction.showToast({ message: '测速失败,请确认内核运行中' });
      for (const n of nodes) {
        n.testing = false;
      }
    } finally {
      g.testing = false;
      this.commit();
    }
  }

  build() {
    Column() {
      this.header()
      if (this.coreStatus !== 'running') {
        this.emptyHint()
      } else if (this.groups.length === 0) {
        Column({ space: 8 }) {
          Text('暂无策略组')
            .fontSize(14)
            .fontColor($r('app.color.text_tertiary'))
          Text('请先在订阅页导入配置')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
        .padding({ top: 80 })
      } else {
        Scroll() {
          Column() {
            ForEach(this.groups, (g: RGroup) => {
              this.groupCard(g)
            }, (g: RGroup) => g.name + g.now + (g.open ? '1' : '0'))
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
    Row({ space: 8 }) {
      Text('代理')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      Blank()
      if (this.mode === 'global') {
        Chip({ text: '全局模式 · GLOBAL', colorStr: '#4C7DDE', bgStr: '#E7EEFB' })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 6 })
  }

  @Builder
  emptyHint() {
    Column({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.wifi_exclamationmark'))
        .fontSize(40)
        .fontColor([$r('app.color.text_tertiary')])
      Text('内核未运行')
        .fontSize(15)
        .fontColor($r('app.color.text_secondary'))
      Text('请在首页开启 VPN 或启动代理模式')
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .padding({ top: 100 })
  }

  @Builder
  groupCard(g: RGroup) {
    Column() {
      // 组头
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text(g.name)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Chip({ text: g.type })
          }
          Text(g.now.length > 0 ? `当前: ${g.now}` : '无选中节点')
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (g.testing) {
          LoadingProgress().size(18).color($r('app.color.primary'))
        } else {
          SymbolGlyph($r('sys.symbol.stopwatch'))
            .fontSize(18)
            .fontColor([$r('app.color.text_secondary')])
            .onClick(() => {
              this.testGroup(g);
            })
        }
        // 排序切换
        Text(['默认', '延迟', '名称'][g.sort])
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .padding({ left: 6, right: 6, top: 3, bottom: 3 })
          .backgroundColor($r('app.color.chip_bg'))
          .borderRadius(6)
          .onClick(() => {
            g.sort = (g.sort + 1) % 3;
            this.commit();
          })
        SymbolGlyph(g.open ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(14)
          .fontColor([$r('app.color.text_tertiary')])
          .onClick(() => {
            g.open = !g.open;
            this.commit();
          })
      }
      .width('100%')

      if (g.open) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
          ForEach(this.sorted(g), (n: RNode) => {
            this.nodeItem(g, n)
          }, (n: RNode) => n.name + n.delay + (n.testing ? 't' : ''))
        }
        .width('100%')
        .margin({ top: 10 })
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor($r('app.color.card_bg'))
    .margin({ left: 12, right: 12, top: 8 })
  }

  @Builder
  nodeItem(g: RGroup, n: RNode) {
    Column({ space: 4 }) {
      Row() {
        Text(n.name)
          .fontSize(12)
          .fontColor(g.now === n.name ? $r('app.color.primary') : $r('app.color.text_primary'))
          .fontWeight(g.now === n.name ? FontWeight.Bold : FontWeight.Normal)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')

      Row() {
        Text(n.type.length > 0 ? n.type : 'Node')
          .fontSize(9)
          .fontColor(g.now === n.name ? '#8FB0EE' : $r('app.color.text_tertiary'))
          .maxLines(1)
        Blank()
        DelayBadge({ delay: n.delay, testing: n.testing, compact: true })
      }
      .width('100%')
    }
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .borderRadius(10)
    .backgroundColor(g.now === n.name ? $r('app.color.selected_node_bg') : $r('app.color.chip_bg'))
    .border({
      width: g.now === n.name ? 1 : 0,
      color: $r('app.color.primary')
    })
    .width('49.5%')
    .margin({ top: 6 })
    .onClick(() => {
      this.selectNode(g, n);
    })
  }
}
