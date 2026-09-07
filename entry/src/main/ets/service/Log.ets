import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0C07;

export class Log {
  private static prefix: string = 'ClashVerge';

  static debug(tag: string, msg: string): void {
    hilog.debug(DOMAIN, `${Log.prefix}/${tag}`, '%{public}s', msg);
  }

  static info(tag: string, msg: string): void {
    hilog.info(DOMAIN, `${Log.prefix}/${tag}`, '%{public}s', msg);
  }

  static warn(tag: string, msg: string): void {
    hilog.warn(DOMAIN, `${Log.prefix}/${tag}`, '%{public}s', msg);
  }

  static error(tag: string, msg: string): void {
    hilog.error(DOMAIN, `${Log.prefix}/${tag}`, '%{public}s', msg);
  }
}
