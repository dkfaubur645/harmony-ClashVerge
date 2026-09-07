/**
 * 主页面: 底部 Tab 导航(首页/代理/订阅/连接/设置)
 */
import { AppKernel } from '../service/AppKernel';
import { Log } from '../service/Log';
import HomePage from './HomePage';
import ProxiesPage from './ProxiesPage';
import ProfilesPage from './ProfilesPage';
import ConnectionsPage from './ConnectionsPage';
import SettingsPage from './SettingsPage';

@Entry
@Component
struct Index {
  @State currentTab: number = 0;
  private kernel: AppKernel = AppKernel.getInstance();

  aboutToAppear(): void {
    this.kernel.boot().then(() => {
      this.kernel.applyThemeMode();
      this.kernel.startLive();
    }).catch((e: Object) => {
      Log.error('Index', `boot failed: ${JSON.stringify(e)}`);
    });
  }

  build() {
    Tabs({ barPosition: BarPosition.End, index: this.currentTab }) {
      TabContent() {
        HomePage()
      }
      .tabBar(this.tabBar(0, $r('sys.symbol.house'), $r('sys.symbol.house_fill'), '首页'))

      TabContent() {
        ProxiesPage()
      }
      .tabBar(this.tabBar(1, $r('sys.symbol.globe'), $r('sys.symbol.globe'), '代理'))

      TabContent() {
        ProfilesPage()
      }
      .tabBar(this.tabBar(2, $r('sys.symbol.doc_text'), $r('sys.symbol.doc_text'), '订阅'))

      TabContent() {
        ConnectionsPage()
      }
      .tabBar(this.tabBar(3, $r('sys.symbol.paperplane'), $r('sys.symbol.paperplane_fill'), '连接'))

      TabContent() {
        SettingsPage()
      }
      .tabBar(this.tabBar(4, $r('sys.symbol.gearshape'), $r('sys.symbol.gearshape_fill'), '设置'))
    }
    .scrollable(false)
    .barMode(BarMode.Fixed)
    .onChange((idx: number) => {
      this.currentTab = idx;
      if (idx === 1) {
        this.kernel.refreshProxies();
      }
    })
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }

  @Builder
  tabBar(idx: number, icon: Resource, iconActive: Resource, label: string) {
    Column({ space: 2 }) {
      SymbolGlyph(this.currentTab === idx ? iconActive : icon)
        .fontSize(22)
        .fontColor([this.currentTab === idx ? $r('app.color.primary') : $r('app.color.text_secondary')])
      Text(label)
        .fontSize(10)
        .fontColor(this.currentTab === idx ? $r('app.color.primary') : $r('app.color.text_secondary'))
    }
    .width('100%')
    .height(56)
    .justifyContent(FlexAlign.Center)
  }
}
