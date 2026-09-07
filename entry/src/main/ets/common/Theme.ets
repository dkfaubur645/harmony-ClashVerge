/**
 * 主题工具:延迟配色分级 / 流量格式化 / 时间格式化
 * 图表用固定色板(不随明暗主题切换)
 */
import { Resource } from '@kit.ArkUI';

export class T {
  /** 图表:下载 */
  static readonly CHART_DOWN: string = '#4C7DDE';
  /** 图表:上传 */
  static readonly CHART_UP: string = '#FF8A3D';
  static readonly CHART_GRID: string = '#33888888';

  /**
   * 延迟颜色分级(参考桌面版 250/400 分界)
   * 0 = 超时
   */
  static delayColor(delay: number): string {
    if (delay <= 0) {
      return '#E5484D';
    }
    if (delay < 250) {
      return '#2EBD71';
    }
    if (delay < 400) {
      return '#4C7DDE';
    }
    return '#F5A623';
  }

  static delayText(delay: number): string {
    if (delay === -2) {
      return '···';
    }
    if (delay <= 0) {
      return 'Timeout';
    }
    return `${delay}`;
  }

  /** 字节格式化 */
  static fmtBytes(n: number): string {
    if (n < 0) {
      n = 0;
    }
    if (n < 1024) {
      return `${n} B`;
    }
    const kb = n / 1024;
    if (kb < 1024) {
      return `${kb.toFixed(kb < 100 ? 1 : 0)} KB`;
    }
    const mb = kb / 1024;
    if (mb < 1024) {
      return `${mb.toFixed(mb < 100 ? 1 : 0)} MB`;
    }
    const gb = mb / 1024;
    if (gb < 1024) {
      return `${gb.toFixed(gb < 100 ? 1 : 0)} GB`;
    }
    return `${(gb / 1024).toFixed(2)} TB`;
  }

  /** 速率格式化(字节/秒) */
  static fmtRate(n: number): string {
    return `${T.fmtBytes(n)}/s`;
  }

  /** 秒级时间戳 → 日期 */
  static fmtDate(sec: number): string {
    if (sec <= 0) {
      return '-';
    }
    const d = new Date(sec * 1000);
    return `${d.getFullYear()}-${d.getMonth() + 1 < 10 ? '0' : ''}${d.getMonth() + 1}-${d.getDate() < 10 ? '0' : ''}${d.getDate()}`;
  }

  /** 相对时间 */
  static fmtRelative(sec: number): string {
    if (sec <= 0) {
      return '-';
    }
    const diff = Math.floor(Date.now() / 1000) - sec;
    if (diff < 60) {
      return '刚刚';
    }
    if (diff < 3600) {
      return `${Math.floor(diff / 60)} 分钟前`;
    }
    if (diff < 86400) {
      return `${Math.floor(diff / 3600)} 小时前`;
    }
    return `${Math.floor(diff / 86400)} 天前`;
  }

  static color(res: Resource): Resource {
    return res;
  }
}
