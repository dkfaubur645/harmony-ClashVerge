/**
 * 应用核心编排(主进程单例):
 *  - 组装 ClashApi / ProfileManager / CoreManager
 *  - 维护全局运行状态并通过 AppStorage 序列号驱动 UI 刷新
 *  - 非VPN模式下由主进程拉起内核;VPN 模式由 VpnExtAbility 进程管理内核
 */
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { abilityAccessCtrl, Want } from '@kit.AbilityKit';
import { vpnExtension } from '@kit.NetworkKit';
import { Log } from './Log';
import { ClashApi } from './ClashApi';
import { CoreManager } from './CoreManager';
import { Prefs } from './Prefs';
import { ProfileManager } from './ProfileManager';
import { IConnection, IConnectionsData, IProxy, IRule } from '../model/ClashTypes';
import { CoreStatus, IpInfo, TrafficPoint, VergeConfig } from '../model/AppTypes';

const TICK_MS = 3000;
const TRAFFIC_RING = 60;
const LOG_RING = 500;

interface LogLine {
  time: string;
  type: string;
  payload: string;
}

export class AppKernel {
  private static instance?: AppKernel;

  static getInstance(): AppKernel {
    if (!AppKernel.instance) {
      AppKernel.instance = new AppKernel();
    }
    return AppKernel.instance;
  }

  api: ClashApi = new ClashApi();
  profiles: ProfileManager = new ProfileManager();
  core: CoreManager;
  cfg: VergeConfig = Prefs.defaults();
  private context?: common.Context;

  // ---- 运行时状态(主进程) ----
  proxies: Record<string, IProxy> = {};
  groupOrder: string[] = [];
  rules: IRule[] = [];
  connections: IConnectionsData | undefined;
  logLines: LogLine[] = [];
  trafficRing: TrafficPoint[] = [];
  upTotal: number = 0;
  downTotal: number = 0;
  coreVersion: string = '';
  ipInfo?: IpInfo;
  vpnRequested: boolean = false;
  private tickTimer?: number;
  private liveStarted: boolean = false;
  private logsWatched: boolean = false;

  private constructor() {
    this.core = new CoreManager(this.api, this.profiles);
  }

  init(context: common.Context): void {
    this.context = context;
    this.profiles.init(context);
  }

  getContext(): common.Context | undefined {
    return this.context;
  }

  /** 应用主题模式(light/dark/auto) */
  applyThemeMode(): void {
    const ui = this.context as common.UIAbilityContext;
    if (!ui) {
      return;
    }
    let mode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (this.cfg.theme === 'dark') {
      mode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    } else if (this.cfg.theme === 'light') {
      mode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    }
    ui.getApplicationContext().setColorMode(mode);
  }

  async boot(): Promise<void> {
    this.cfg = await Prefs.load();
    this.api.configure(this.cfg.externalController, this.cfg.secret);
    this.push('cvMode', this.cfg.mode);
    this.push('cvCoreStatus', 'stopped');
    this.push('cvVpnOn', false);
    this.push('cvActiveProfile', this.activeProfileName());
    this.startTick();
    if (this.cfg.autoStart && this.profiles.currentItem() !== undefined && !this.vpnRequested) {
      // 自动启动:仅起代理端口模式
      try {
        await this.core.start(this.cfg, -1);
        this.push('cvCoreStatus', this.core.getStatus());
        await this.afterCoreUp();
      } catch (e) {
        Log.warn('Kernel', `autostart failed: ${JSON.stringify(e)}`);
      }
    }
  }

  private activeProfileName(): string {
    const it = this.profiles.currentItem();
    return it ? it.name : '未选择';
  }

  // ---------- AppStorage ----------

  private push(key: string, value: Object): void {
    AppStorage.setOrCreate(key, value);
  }

  private bump(key: string): void {
    this.push(key, (AppStorage.get<number>(key) ?? 0) + 1);
  }

  // ---------- 轮询 ----------

  private startTick(): void {
    if (this.tickTimer !== undefined) {
      return;
    }
    this.tickTimer = setInterval(() => {
      this.tick();
    }, TICK_MS);
  }

  private async tick(): Promise<void> {
    try {
      const v = await this.api.ping();
      this.coreVersion = v;
      this.push('cvCoreVersion', v);
      const alive = v.length > 0;
      if (alive && this.core.getStatus() === 'stopped') {
        this.push('cvCoreStatus', 'running');
      } else if (!alive && this.core.getStatus() === 'running') {
        this.push('cvCoreStatus', 'stopped');
      }
      if (alive) {
        await this.refreshProxies();
        await this.refreshMode();
      }
    } catch (e) {
      // 网络抖动忽略
    }
  }

  private async refreshMode(): Promise<void> {
    try {
      const c = await this.api.getConfigs();
      if (c.mode !== this.cfg.mode) {
        this.cfg.mode = c.mode;
        this.push('cvMode', c.mode);
      }
    } catch (e) {
      // ignore
    }
  }

  // ---------- 实时流 ----------

  /** 首页可见时开始订阅 traffic/connections */
  startLive(): void {
    if (this.liveStarted) {
      return;
    }
    this.liveStarted = true;
    this.watchCoreStreams();
    if (this.logsWatched) {
      this.watchLogs();
    }
  }

  private watchCoreStreams(): void {
    this.api.watchTraffic((up: number, down: number, upT: number, downT: number) => {
      if (upT >= 0) {
        this.upTotal = upT;
        this.downTotal = downT;
      } else {
        this.upTotal += up;
        this.downTotal += down;
      }
      this.push('cvUpTotal', this.upTotal);
      this.push('cvDownTotal', this.downTotal);
      const p: TrafficPoint = { up: up, down: down, ts: Date.now() };
      this.trafficRing.push(p);
      if (this.trafficRing.length > TRAFFIC_RING) {
        this.trafficRing.shift();
      }
      this.bump('cvTrafficSeq');
    });
    this.api.watchConnections((data: IConnectionsData) => {
      this.connections = data;
      this.bump('cvConnsSeq');
    });
  }

  stopLive(): void {
    if (this.liveStarted) {
      this.api.stopWatching();
      this.liveStarted = false;
      this.logsWatched = false;
    }
  }

  watchLogs(): void {
    this.logsWatched = true;
    this.api.watchLogs(this.cfg.logLevel, (type: string, payload: string) => {
      const line: LogLine = {
        time: this.nowStr(),
        type: type,
        payload: payload
      };
      this.logLines.push(line);
      if (this.logLines.length > LOG_RING) {
        this.logLines.shift();
      }
      this.bump('cvLogsSeq');
    });
  }

  /** 暂停日志(停止日志 WS,保持流量/连接流) */
  pauseLogs(): void {
    this.logsWatched = false;
    this.api.stopLogs();
  }

  /** 日志页退出后恢复基础实时流 */
  resumeLiveAfterLogs(): void {
    this.logsWatched = false;
    this.api.stopWatching();
    if (this.liveStarted) {
      this.watchCoreStreams();
    }
  }

  clearLogs(): void {
    this.logLines = [];
    this.bump('cvLogsSeq');
  }

  private nowStr(): string {
    const d = new Date();
    const p2 = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${p2(d.getHours())}:${p2(d.getMinutes())}:${p2(d.getSeconds())}`;
  }

  // ---------- 数据刷新 ----------

  async refreshProxies(): Promise<void> {
    try {
      const data = await this.api.getProxies();
      this.proxies = data.proxies;
      this.rebuildGroupOrder();
      this.bump('cvProxiesSeq');
    } catch (e) {
      // ignore
    }
  }

  /** 组排序: proxy-groups 声明顺序优先,否则按出现顺序 */
  private rebuildGroupOrder(): void {
    const order: string[] = [];
    const groups = this.getGroups();
    for (const g of groups) {
      order.push(g.name);
    }
    this.groupOrder = order;
  }

  private static readonly GROUP_TYPES: string[] =
    ['Selector', 'URLTest', 'Fallback', 'LoadBalance', 'Relay'];

  getGroups(): IProxy[] {
    const out: IProxy[] = [];
    const names = Object.keys(this.proxies);
    for (const n of names) {
      const p = this.proxies[n];
      if (AppKernel.GROUP_TYPES.includes(p.type) && n !== 'GLOBAL') {
        out.push(p);
      }
    }
    return out;
  }

  async refreshRules(): Promise<void> {
    try {
      this.rules = await this.api.getRules();
      this.bump('cvRulesSeq');
    } catch (e) {
      // ignore
    }
  }

  // ---------- 动作 ----------

  private async afterCoreUp(): Promise<void> {
    this.startLive();
    await this.refreshProxies();
    await this.refreshRules();
  }

  /**
   * 启动内核(非 VPN 模式,仅混合端口)
   */
  async startProxyMode(): Promise<void> {
    await this.core.start(this.cfg, -1);
    this.push('cvCoreStatus', this.core.getStatus());
    await this.afterCoreUp();
  }

  async stopProxyMode(): Promise<void> {
    await this.core.stop();
    this.push('cvCoreStatus', 'stopped');
  }

  /**
   * VPN 总开关
   */
  async toggleVpn(on: boolean): Promise<void> {
    const want: Want = {
      deviceId: '',
      bundleName: 'com.razor.tools.clashverge',
      abilityName: 'VpnExtAbility',
      parameters: {}
    };
    if (on) {
      await this.ensureVpnPermission();
      await vpnExtension.startVpnExtensionAbility(want);
      // 等待内核就绪
      const deadline = Date.now() + 15000;
      while (Date.now() < deadline) {
        await this.sleep(500);
        if ((await this.api.ping()).length > 0) {
          break;
        }
      }
      this.vpnRequested = true;
      this.push('cvVpnOn', true);
      this.push('cvCoreStatus', 'running');
      this.afterCoreUp();
    } else {
      await this.core.stop();
      await vpnExtension.stopVpnExtensionAbility(want);
      const deadline = Date.now() + 5000;
      while (Date.now() < deadline) {
        await this.sleep(300);
        if ((await this.api.ping()).length === 0) {
          break;
        }
      }
      this.vpnRequested = false;
      this.push('cvVpnOn', false);
      this.push('cvCoreStatus', 'stopped');
    }
  }

  private async ensureVpnPermission(): Promise<void> {
    const ctx = this.context as common.UIAbilityContext;
    const atm = abilityAccessCtrl.createAtManager();
    const result = await atm.requestPermissionsFromUser(ctx, ['ohos.permission.MANAGE_VPN']);
    const ok = result.authResults.length > 0 && result.authResults[0] === 0;
    if (!ok) {
      throw new Error('未授予 VPN 权限');
    }
  }

  /** 切换出站模式 */
  async setMode(mode: string): Promise<void> {
    await this.api.patchConfigs({ 'mode': mode });
    this.cfg.mode = mode;
    this.push('cvMode', mode);
    await Prefs.save(this.cfg);
    await this.api.closeAllConnections();
  }

  /** 切换激活订阅 → 重载内核配置 → 断开连接 */
  async switchProfile(uid: string): Promise<void> {
    this.profiles.activate(uid);
    this.push('cvActiveProfile', this.activeProfileName());
    const alive = (await this.api.ping()).length > 0;
    if (alive) {
      await this.core.reloadConfig(this.cfg, this.vpnRequested ? 0 : -1);
      await this.api.closeAllConnections();
      await this.refreshProxies();
    }
  }

  /**
   * 应用设置变更: 持久化 + 内核在线则热应用
   * changed 的键为 VergeConfig 字段名
   */
  async applyConfigChanges(changed: Record<string, Object>): Promise<void> {
    const keys = Object.keys(changed);
    for (const k of keys) {
      this.assignCfgField(k, changed[k]);
    }
    await Prefs.save(this.cfg);
    this.api.configure(this.cfg.externalController, this.cfg.secret);
    const alive = (await this.api.ping()).length > 0;
    if (alive) {
      try {
        await this.api.patchConfigs(this.clashPatchFromPrefs(changed));
        await this.core.reloadConfig(this.cfg, this.vpnRequested ? 0 : -1);
      } catch (e) {
        Log.warn('Kernel', `hot apply failed: ${JSON.stringify(e)}`);
      }
    }
    this.push('cvActiveProfile', this.activeProfileName());
  }

  /** ArkTS 不支持 Record 直接 cast 到 class,逐字段显式赋值 */
  private assignCfgField(k: string, v: Object | undefined): void {
    if (v === undefined) {
      return;
    }
    if (k === 'language') {
      this.cfg.language = v as string;
    } else if (k === 'theme') {
      this.cfg.theme = v as string;
    } else if (k === 'mixedPort') {
      this.cfg.mixedPort = v as number;
    } else if (k === 'allowLan') {
      this.cfg.allowLan = v as boolean;
    } else if (k === 'mode') {
      this.cfg.mode = v as string;
    } else if (k === 'logLevel') {
      this.cfg.logLevel = v as string;
    } else if (k === 'ipv6') {
      this.cfg.ipv6 = v as boolean;
    } else if (k === 'externalController') {
      this.cfg.externalController = v as string;
    } else if (k === 'secret') {
      this.cfg.secret = v as string;
    } else if (k === 'urlTest') {
      this.cfg.urlTest = v as string;
    } else if (k === 'timeout') {
      this.cfg.timeout = v as number;
    } else if (k === 'autoUpdateHours') {
      this.cfg.autoUpdateHours = v as number;
    } else if (k === 'coreEntryPoint') {
      this.cfg.coreEntryPoint = v as string;
    } else if (k === 'autoStart') {
      this.cfg.autoStart = v as boolean;
    }
  }

  private clashPatchFromPrefs(changed: Record<string, Object>): Record<string, Object> {
    const patch: Record<string, Object> = {};
    if (changed['allowLan'] !== undefined) {
      patch['allow-lan'] = changed['allowLan'];
    }
    if (changed['logLevel'] !== undefined) {
      patch['log-level'] = changed['logLevel'];
    }
    if (changed['ipv6'] !== undefined) {
      patch['ipv6'] = changed['ipv6'];
    }
    if (changed['mode'] !== undefined) {
      patch['mode'] = changed['mode'];
    }
    return patch;
  }

  /** 全部重建: 设置页"重启内核" */
  async restartCore(): Promise<void> {
    if (this.vpnRequested) {
      await this.toggleVpn(false);
      await this.sleep(500);
      await this.toggleVpn(true);
    } else {
      await this.core.restart(this.cfg, -1);
      this.push('cvCoreStatus', this.core.getStatus());
      this.afterCoreUp();
    }
  }

  closeAllConnections(): Promise<void> {
    return this.api.closeAllConnections();
  }

  closeConnection(id: string): Promise<void> {
    return this.api.closeConnection(id);
  }

  getConnections(): IConnection[] {
    return this.connections?.connections ?? [];
  }

  private sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(() => resolve(), ms);
    });
  }
}
