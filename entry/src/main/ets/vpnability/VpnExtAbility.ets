/**
 * VPN 扩展: 创建 TUN 网卡并托管 mihomo 内核
 * 生命周期: startVpnExtensionAbility → onCreate → (常驻) → onDestroy
 */
import { VpnExtensionAbility } from '@kit.NetworkKit';
import { connection, vpnExtension } from '@kit.NetworkKit';
import { Want, wantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { Log } from '../service/Log';
import { Prefs } from '../service/Prefs';
import { ProfileManager } from '../service/ProfileManager';
import { ClashApi } from '../service/ClashApi';
import { CoreManager } from '../service/CoreManager';

const TAG = 'VpnExt';

export default class VpnExt extends VpnExtensionAbility {
  private vpnConn?: vpnExtension.VpnConnection;
  private core?: CoreManager;
  private tunFd: number = -1;

  onCreate(want: Want): void {
    Log.info(TAG, 'vpn extension onCreate');
    this.start();
  }

  private async start(): Promise<void> {
    try {
      await Prefs.init(this.context);
      const cfg = await Prefs.load();

      // 1. 创建 TUN(默认路由全接管 v4/v6)
      this.vpnConn = vpnExtension.createVpnConnection(this.context);
      const linkAddr: connection.LinkAddress = {
        address: { address: '172.19.0.1' },
        prefixLength: 30
      };
      const routeV4: connection.RouteInfo = {
        interface: '',
        destination: { address: { address: '0.0.0.0' }, prefixLength: 0 },
        gateway: { address: '0.0.0.0' },
        hasGateway: true,
        isDefaultRoute: true
      };
      const routeV6: connection.RouteInfo = {
        interface: '',
        destination: { address: { address: '::' }, prefixLength: 0 },
        gateway: { address: '::' },
        hasGateway: true,
        isDefaultRoute: true
      };
      const vpnConfig: vpnExtension.VpnConfig = {
        addresses: [linkAddr],
        routes: [routeV4, routeV6],
        dnsAddresses: ['198.18.0.2', '223.5.5.5'],
        mtu: 9000,
        isIPv4Accepted: true,
        isIPv6Accepted: true,
        isBlocking: false
      };
      this.tunFd = await this.vpnConn.create(vpnConfig);
      Log.info(TAG, `tun created fd=${this.tunFd}`);

      // 2. 生成 TUN 模式运行配置并拉起内核
      const api = new ClashApi();
      api.configure(cfg.externalController, cfg.secret);
      const profiles = new ProfileManager();
      profiles.init(this.context);
      this.core = new CoreManager(api, profiles);
      await this.core.start(cfg, this.tunFd);

      // 3. 内核出站流量绕行 VPN(best-effort,内核侧也应自处理)
      try {
        await this.vpnConn.protectProcessNet();
        Log.info(TAG, 'protectProcessNet ok');
      } catch (e) {
        Log.warn(TAG, `protectProcessNet unsupported: ${JSON.stringify(e)}`);
      }

      // 4. 长驻任务保活(DATA_TRANSFER)
      this.startContinuousTask();
    } catch (e) {
      Log.error(TAG, `start failed: ${e instanceof Error ? e.message : JSON.stringify(e)}`);
      await this.cleanup();
    }
  }

  private startContinuousTask(): void {
    try {
      const mainWant: Want = {
        bundleName: 'com.razor.tools.clashverge',
        abilityName: 'EntryAbility'
      };
      const wantAgentInfo: wantAgent.WantAgentInfo = {
        wants: [mainWant],
        requestCode: 0
      };
      wantAgent.getWantAgent(wantAgentInfo).then((agent: object) => {
        return backgroundTaskManager.startBackgroundRunning(
          this.context, backgroundTaskManager.BackgroundMode.DATA_TRANSFER, agent);
      }).then(() => {
        Log.info(TAG, 'continuous task started');
      }).catch((e: Object) => {
        Log.warn(TAG, `continuous task failed: ${JSON.stringify(e)}`);
      });
    } catch (e) {
      Log.warn(TAG, `continuous task api error: ${JSON.stringify(e)}`);
    }
  }

  private async cleanup(): Promise<void> {
    try {
      await this.core?.stop();
    } catch (e) {
      // ignore
    }
    try {
      this.vpnConn?.destroy();
    } catch (e) {
      // ignore
    }
    this.tunFd = -1;
    try {
      backgroundTaskManager.stopBackgroundRunning(this.context);
    } catch (e) {
      // ignore
    }
  }

  onDestroy(): void {
    Log.info(TAG, 'vpn extension onDestroy');
    this.cleanup();
  }
}
