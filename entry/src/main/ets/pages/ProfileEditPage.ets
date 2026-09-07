/**
 * 订阅编辑页: YAML 文本编辑 + 名称修改 + 保存
 */
import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { AppKernel } from '../service/AppKernel';
import { ProfileItem } from '../model/AppTypes';

@Entry
@Component
struct ProfileEditPage {
  private kernel: AppKernel = AppKernel.getInstance();
  @State text: string = '';
  @State name: string = '';
  @State uid: string = '';
  private item?: ProfileItem;

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, Object>;
    this.uid = (params['uid'] as string) ?? '';
    this.item = this.kernel.profiles.findByUid(this.uid);
    if (this.item) {
      this.name = this.item.name;
      try {
        this.text = this.kernel.profiles.readProfileText(this.item);
      } catch (e) {
        this.text = '';
        promptAction.showToast({ message: '读取文件失败' });
      }
    }
  }

  private async save(): Promise<void> {
    if (!this.item) {
      return;
    }
    try {
      this.kernel.profiles.writeProfileText(this.item, this.text);
      if (this.name.length > 0 && this.name !== this.item.name) {
        this.kernel.profiles.rename(this.uid, this.name);
      }
      const alive = (await this.kernel.api.ping()).length > 0;
      if (alive && this.kernel.profiles.getMeta().current === this.uid) {
        await this.kernel.switchProfile(this.uid);
      }
      promptAction.showToast({ message: '已保存' });
      setTimeout(() => {
        router.back();
      }, 500);
    } catch (e) {
      promptAction.showToast({ message: e instanceof Error ? e.message : '保存失败(YAML 语法错误)' });
    }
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
        Text('编辑配置')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Text('保存')
          .fontSize(14)
          .fontColor($r('app.color.primary'))
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .onClick(() => {
            this.save();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      TextInput({ text: this.name, placeholder: '配置名称' })
        .fontSize(14)
        .backgroundColor($r('app.color.chip_bg'))
        .borderRadius(10)
        .height(40)
        .margin({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.name = v;
        })

      TextArea({ text: this.text, placeholder: 'YAML 内容' })
        .fontSize(11)
        .fontFamily('monospace')
        .backgroundColor($r('app.color.card_bg'))
        .fontColor($r('app.color.text_primary'))
        .constraintSize({ minHeight: 380 })
        .margin(12)
        .borderRadius(12)
        .onChange((v: string) => {
          this.text = v;
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
