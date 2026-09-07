/**
 * 应用层类型:订阅项、应用配置、内核状态等
 */

export type ProfileType = 'remote' | 'local';

/** 订阅流量信息(subscription-userinfo) */
export interface ProfileExtra {
  upload: number;
  download: number;
  total: number;
  expire: number;
}

export interface ProfileItem {
  uid: string;
  type: ProfileType;
  name: string;
  /** 配置文件名(位于 profiles/ 目录) */
  file: string;
  url: string;
  /** 用户订阅自定义 UA */
  userAgent?: string;
  updated: number;
  extra: ProfileExtra;
  /** 更新间隔(毫秒), 0 = 不自动更新 */
  updateInterval: number;
  /** 手动排序 */
  optionOrder?: number;
}

export interface ProfilesMeta {
  current: string;
  items: ProfileItem[];
}

/** 应用设置(持久化到 preferences) */
export interface VergeConfig {
  /** 语言 zh/en,空串=跟随系统 */
  language: string;
  /** 主题 light/dark/auto */
  theme: string;
  /** 混合端口 */
  mixedPort: number;
  /** 允许局域网 */
  allowLan: boolean;
  /** 出站模式 rule/global/direct */
  mode: string;
  /** 日志等级 */
  logLevel: string;
  /** ipv6 */
  ipv6: boolean;
  /** 外部控制器地址 */
  externalController: string;
  /** 控制器 secret */
  secret: string;
  /** 测速 URL */
  urlTest: string;
  /** 测速超时 ms */
  timeout: number;
  /** 自动更新订阅(小时, 0=关闭) */
  autoUpdateHours: number;
  /** 内核 entryPoint, 如 libmihomo.so:Main */
  coreEntryPoint: string;
  /** 启动时自动开启 */
  autoStart: boolean;
}

export type CoreStatus = 'stopped' | 'starting' | 'running' | 'restarting' | 'error';

export type VpnStatus = 'off' | 'on' | 'error';

/** 流量采样点 */
export interface TrafficPoint {
  up: number;
  down: number;
  ts: number;
}

/** 首页 IP 信息 */
export interface IpInfo {
  ip: string;
  country: string;
  countryCode: string;
  city: string;
  isp: string;
}

export const DEFAULT_TEST_URL: string = 'https://www.gstatic.com/generate_204';
export const DEFAULT_EXT_CTL: string = '127.0.0.1:9090';
