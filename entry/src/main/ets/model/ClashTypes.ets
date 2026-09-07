/**
 * mihomo (Clash.Meta) external controller API 数据结构
 * 与桌面版 clash-verge-rev 的 src/types/clash.d.ts 对齐
 */

export interface DelayHistory {
  time: string;
  delay: number;
  meanDelay?: number;
  maxDelay?: number;
  minDelay?: number;
}

/** GET /proxies 中单个代理/策略组对象 */
export interface IProxy {
  /** 显示名称 */
  name: string;
  /** direct | reject | selector | urltest | fallback | load-balance | relay | ss | vmess | trojan | vless | hysteria2 | tuic | wireguard ... */
  type: string;
  udp: boolean;
  xudp?: boolean;
  tfo?: boolean;
  /** 策略组当前选中节点 */
  now?: string;
  /** 策略组成员(仅 group) */
  all?: string[];
  /** 延迟历史 */
  history: DelayHistory[];
  alive?: boolean;
  id?: string;
  /** 策略组图标/名称扩展 */
  icon?: string;
  /** 订阅 provider 名 */
  provider?: string;
}

export interface IProxiesData {
  proxies: Record<string, IProxy>;
}

/** GET /configs 运行时配置(节选) */
export interface IClashConfig {
  'mixed-port'?: number;
  port?: number;
  'socks-port'?: number;
  'redir-port'?: number;
  'allow-lan'?: boolean;
  'bind-address'?: string;
  mode: string;
  'unified-delay'?: boolean;
  'log-level'?: string;
  'ipv6'?: boolean;
  'external-controller'?: string;
  'external-ui'?: string;
  secret?: string;
  tun?: Record<string, Object>;
  dns?: Record<string, Object>;
}

export interface IVersionData {
  version: string;
  meta: boolean;
}

export interface IRule {
  type: string;
  payload: string;
  proxy: string;
  size?: number;
}

export interface IRulesData {
  rules: IRule[];
}

export interface IConnectionMetaData {
  network: 'tcp' | 'udp';
  type: string;
  sourceIP: string;
  destinationIP: string;
  sourcePort: string;
  destinationPort: string;
  host: string;
  process?: string;
  processPath?: string;
  sniffHost?: string;
  dscp?: number;
}

export interface IConnection {
  id: string;
  metadata: IConnectionMetaData;
  upload: number;
  download: number;
  start: string;
  chains: string[];
  rule: string;
  rulePayload: string;
}

export interface IConnectionsData {
  downloadTotal: number;
  uploadTotal: number;
  connections?: IConnection[];
  memory?: number;
}

/** WS /traffic 每秒推送 */
export interface ITrafficItem {
  up: number;
  down: number;
}

/** WS /memory */
export interface IMemoryItem {
  inuse: number;
  oslimit?: number;
}

/** WS /logs */
export interface ILogItem {
  type: string;
  payload: string;
}

export interface ISubscriptionInfo {
  Upload?: number;
  Download?: number;
  Total?: number;
  Expire?: number;
}

export interface IProxyProvider {
  name: string;
  type: string;
  vehicleType: string;
  proxies?: IProxy[];
  subscriptionInfo?: ISubscriptionInfo;
  updatedAt?: string;
  alive?: boolean;
}
