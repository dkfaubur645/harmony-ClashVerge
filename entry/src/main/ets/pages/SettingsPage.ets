/**
 * 设置页: 主题 / Clash 参数 / 外部控制器 / 测速 / 内核 / 关于
 */
import { promptAction, router } from '@kit.ArkUI';
import { AppKernel } from '../service/AppKernel';
import { Prefs } from '../service/Prefs';
import { Row } from '../components/Widgets';

@Component
export default struct SettingsPage {
  private kernel: AppKernel = AppKernel.getInstance();
  @StorageLink('cvCoreVersion') coreVersion: string = '';
  @StorageLink('cvCoreStatus') coreStatus: string = 'stopped';
  @StorageLink('cvVpnOn') vpnOn: boolean = false;
  @StorageLink('cvMode') mode: string = 'rule';
  @State theme: string = 'auto';
  @State mixedPort: number = 7897;
  @State allowLan: boolean = false;
  @State ipv6: boolean = true;
  @State logLevel: string = 'info';
  @State controller: string = '127.0.0.1:9090';
  @State secret: string = '';
  @State urlTest: string = '';
  @State timeoutSec: number = 5;
  @State autoStart: boolean = false;

  aboutToAppear(): void {
    const c = this.kernel.cfg;
    this.theme = c.theme;
    this.mixedPort = c.mixedPort;
    this.allowLan = c.allowLan;
    this.ipv6 = c.ipv6;
    this.logLevel = c.logLevel;
    this.controller = c.externalController;
    this.secret = c.secret;
    this.urlTest = c.urlTest;
    this.timeoutSec = Math.round(c.timeout / 1000);
    this.autoStart = c.autoStart;
  }

  private async save(patch: Record<string, Object>): Promise<void> {
    try {
      await this.kernel.applyConfigChanges(patch);
      promptAction.showToast({ message: '已保存' });
    } catch (e) {
      promptAction.showToast({ message: e instanceof Error ? e.message : '保存失败' });
    }
  }

  build() {
    Scroll() {
      Column() {
        Text('设置')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 6 })

        this.section('外观')
        this.themeCard()
        this.section('Clash')
        this.clashCard()
        this.section('外部控制器')
        this.controllerCard()
        this.section('延迟测试')
        this.testCard()
        this.section('内核')
        this.coreCard()
        this.section('日志与规则')
        this.entryCard()
        this.section('关于')
        this.aboutCard()
      }
      .width('100%')
      .padding({ bottom: 24 })
    }
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }

  @Builder
  section(title: string) {
    Text(title)
      .fontSize(12)
      .fontColor($r('app.color.text_tertiary'))
      .width('100%')
      .padding({ left: 20, top: 14, bottom: 4 })
  }

  @Builder
  card(content: () => void) {
    Column() {
      content()
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .borderRadius(16)
    .backgroundColor($r('app.color.card_bg'))
    .margin({ left: 12, right: 12 })
  }

  @Builder
  switchRow(title: string, sub: string, isOn: boolean, cb: (v: boolean) => void) {
    Row() {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontColor($r('app.color.text_primary'))
        if (sub.length > 0) {
          Text(sub)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor($r('app.color.primary'))
        .onChange(cb)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  selectRow(title: string, options: string[], value: string, cb: (v: string) => void) {
    Row({ space: 8 }) {
      Text(title)
        .fontSize(15)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
      Row({ space: 4 }) {
        ForEach(options, (opt: string) => {
          Text(opt)
            .fontSize(12)
            .fontColor(value === opt ? '#FFFFFF' : $r('app.color.text_secondary'))
            .backgroundColor(value === opt ? $r('app.color.primary') : $r('app.color.chip_bg'))
            .borderRadius(6)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .onClick(() => cb(opt))
        }, (opt: string) => opt)
      }
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  inputRow(title: string, value: string, placeholder: string, cb: (v: string) => void) {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(15)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      TextInput({ text: value, placeholder: placeholder })
        .fontSize(13)
        .backgroundColor($r('app.color.chip_bg'))
        .borderRadius(8)
        .height(38)
        .width('100%')
        .onChange(cb)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  stepperRow(title: string, value: number, unit: string, cb: (v: number) => void) {
    Row({ space: 8 }) {
      Text(title)
        .fontSize(15)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
      Row({ space: 10 }) {
        Text('−')
          .fontSize(18)
          .fontColor($r('app.color.primary'))
          .padding({ left: 10, right: 10 })
          .onClick(() => cb(value - 1))
        Text(`${value}${unit}`)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width(64)
          .textAlign(TextAlign.Center)
        Text('+')
          .fontSize(18)
          .fontColor($r('app.color.primary'))
          .padding({ left: 10, right: 10 })
          .onClick(() => cb(value + 1))
      }
      .backgroundColor($r('app.color.chip_bg'))
      .borderRadius(8)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  themeCard() {
    this.card(() => {
      this.selectRow('主题模式', ['auto', 'light', 'dark'], this.theme, (v: string) => {
        this.theme = v;
        this.kernel.cfg.theme = v;
        this.kernel.applyThemeMode();
        Prefs.save(this.kernel.cfg);
      })
    })
  }

  @Builder
  clashCard() {
    this.card(() => {
      this.stepperRow('混合端口', this.mixedPort, '', (v: number) => {
        if (v >= 1024 && v <= 65535) {
          this.mixedPort = v;
          this.save({ 'mixedPort': v });
        }
      })
      Divider().color($r('app.color.divider'))
      this.switchRow('允许局域网', '其他设备可通过本机代理端口上网', this.allowLan, (v: boolean) => {
        this.allowLan = v;
        this.save({ 'allowLan': v });
      })
      Divider().color($r('app.color.divider'))
      this.switchRow('IPv6', '', this.ipv6, (v: boolean) => {
        this.ipv6 = v;
        this.save({ 'ipv6': v });
      })
      Divider().color($r('app.color.divider'))
      this.selectRow('日志等级', ['debug', 'info', 'warning', 'error'], this.logLevel, (v: string) => {
        this.logLevel = v;
        this.save({ 'logLevel': v });
      })
      Divider().color($r('app.color.divider'))
      this.switchRow('启动时自动开启', '应用启动后自动运行内核(代理端口模式)', this.autoStart, (v: boolean) => {
        this.autoStart = v;
        this.kernel.cfg.autoStart = v;
        Prefs.save(this.kernel.cfg);
      })
    })
  }

  @Builder
  controllerCard() {
    this.card(() => {
      this.inputRow('控制器地址', this.controller, '127.0.0.1:9090', (v: string) => {
        this.controller = v;
      })
      Divider().color($r('app.color.divider'))
      this.inputRow('Secret', this.secret, 'API 认证密钥', (v: string) => {
        this.secret = v;
      })
      Row() {
        Blank()
        Button('保存控制器设置')
          .fontSize(13)
          .height(36)
          .backgroundColor($r('app.color.primary'))
          .onClick(() => {
            this.save({
              'externalController': this.controller.trim(),
              'secret': this.secret.trim()
            });
          })
      }
      .width('100%')
      .padding({ top: 4, bottom: 8 })
    })
  }

  @Builder
  testCard() {
    this.card(() => {
      this.inputRow('测速 URL', this.urlTest, 'https://…/generate_204', (v: string) => {
        this.urlTest = v;
      })
      Divider().color($r('app.color.divider'))
      this.stepperRow('测速超时', this.timeoutSec, 's', (v: number) => {
        if (v >= 1 && v <= 30) {
          this.timeoutSec = v;
          this.save({ 'timeout': v * 1000 });
        }
      })
      Row() {
        Blank()
        Button('保存测速设置')
          .fontSize(13)
          .height(36)
          .backgroundColor($r('app.color.primary'))
          .onClick(() => {
            this.save({ 'urlTest': this.urlTest.trim() });
          })
      }
      .width('100%')
      .padding({ top: 4, bottom: 8 })
    })
  }

  @Builder
  coreCard() {
    this.card(() => {
      Row() {
        Column({ space: 2 }) {
          Text('内核状态')
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
          Text(this.coreVersion.length > 0 ? `mihomo ${this.coreVersion}` : '未检测到内核')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Circle({ width: 10, height: 10 })
          .fill(this.coreStatus === 'running' ? $r('app.color.success') :
            this.coreStatus === 'error' ? $r('app.color.danger') : $r('app.color.text_tertiary'))
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })

      Divider().color($r('app.color.divider'))
      Row() {
        Column({ space: 2 }) {
          Text('内核入口')
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
          Text(this.kernel.cfg.coreEntryPoint)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ top: 10, bottom: 10 })

      Divider().color($r('app.color.divider'))
      Row() {
        Text('重启内核')
          .fontSize(15)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.arrow_clockwise'))
          .fontSize(16)
          .fontColor([$r('app.color.text_secondary')])
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })
      .onClick(() => {
        this.kernel.restartCore().then(() => {
          promptAction.showToast({ message: '内核已重启' });
        }).catch((e: Object) => {
          promptAction.showToast({ message: e instanceof Error ? e.message : '重启失败' });
        });
      })

      Divider().color($r('app.color.divider'))
      Row() {
        Text('更新 Geo 数据库')
          .fontSize(15)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.globe'))
          .fontSize(16)
          .fontColor([$r('app.color.text_secondary')])
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })
      .onClick(() => {
        this.kernel.api.updateGeoDatabases().then(() => {
          promptAction.showToast({ message: '已触发 Geo 更新' });
        }).catch(() => {
          promptAction.showToast({ message: '更新失败,请确认内核运行中' });
        });
      })
    })
  }

  @Builder
  entryCard() {
    this.card(() => {
      Row() {
        Text('规则')
          .fontSize(15)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([$r('app.color.text_tertiary')])
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })
      .onClick(() => {
        router.pushUrl({ url: 'pages/RulesPage' });
      })

      Divider().color($r('app.color.divider'))
      Row() {
        Text('运行日志')
          .fontSize(15)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([$r('app.color.text_tertiary')])
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })
      .onClick(() => {
        router.pushUrl({ url: 'pages/LogsPage' });
      })
    })
  }

  @Builder
  aboutCard() {
    this.card(() => {
      Row() {
        Column({ space: 2 }) {
          Text('Clash Verge Harmony')
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
          Text('v1.0.0 · 基于 mihomo 内核 · GPL-3.0')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })

      Divider().color($r('app.color.divider'))
      Text('内核说明: 应用通过 startNativeChildProcess 拉起 HAP 内打包的 libmihomo.so(见工程 docs/BUILD-CORE.md);未打包内核时可作为纯控制器连接外部内核(在"外部控制器"中配置地址)。')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .padding({ top: 10, bottom: 12 })
    })
  }
}
