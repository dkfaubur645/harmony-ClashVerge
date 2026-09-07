/**
 * mihomo 内核进程管理
 *
 * 内核形态: HAP 内打包的 native 库 libs/arm64-v8a/libmihomo.so,
 * 通过 childProcessManager.startNativeChildProcess(entryPoint, args) 拉起。
 * 入口约定(见 docs/BUILD-CORE.md):
 *   Main(const char* args): args 为空格分隔的 mihomo 命令行
 *     "-d <home> -f <config> [-e <tunFd>]"
 *   -e 指定 TUN 的外部 fd(VPN 模式由 VpnExtAbility 创建并传入)
 *
 * 另支持"外部内核模式": 内核由用户自行运行(仅连接其 external controller)。
 */
import { childProcessManager } from '@kit.AbilityKit';
import process from '@ohos.process';
import { ClashApi } from './ClashApi';
import { Log } from './Log';
import { ProfileManager } from './ProfileManager';
import { CoreStatus, VergeConfig } from '../model/AppTypes';

const STARTUP_TIMEOUT_MS = 10000;
const HEALTH_POLL_MS = 500;

export class CoreManager {
  private api: ClashApi;
  private profiles: ProfileManager;
  private pid: number = -1;
  private status: CoreStatus = 'stopped';
  private lastError: string = '';

  constructor(api: ClashApi, profiles: ProfileManager) {
    this.api = api;
    this.profiles = profiles;
  }

  getStatus(): CoreStatus {
    return this.status;
  }

  getLastError(): string {
    return this.lastError;
  }

  isManaged(): boolean {
    return this.pid > 0;
  }

  /**
   * 启动内核(生成运行时配置 → 拉起子进程 → 健康检查)
   * @param tunFd VPN 模式的 TUN fd,非 VPN 模式传 -1
   */
  async start(cfg: VergeConfig, tunFd: number): Promise<void> {
    if (this.status === 'running' || this.status === 'starting') {
      return;
    }
    this.status = 'starting';
    try {
      // 已有外部内核在运行则直接接管
      const existing = await this.api.ping();
      if (existing.length > 0) {
        this.status = 'running';
        Log.info('Core', `takeover external core ${existing}`);
        return;
      }

      const configPath = this.profiles.generateRuntimeConfig(cfg, tunFd >= 0);
      const parts: string[] = [
        '-d', this.profiles.runtimePath(),
        '-f', configPath
      ];
      let fds: Record<string, number> = {};
      if (tunFd >= 0) {
        parts.push('-e', `${tunFd}`);
        fds = { 'tunFd': tunFd };
      }
      const pid = await childProcessManager.startNativeChildProcess(
        cfg.coreEntryPoint,
        { entryParams: parts.join(' '), fds: fds }
      );
      this.pid = pid;
      Log.info('Core', `native child process started pid=${pid}`);

      // 健康检查等待 API 就绪
      const deadline = Date.now() + STARTUP_TIMEOUT_MS;
      while (Date.now() < deadline) {
        await this.sleep(HEALTH_POLL_MS);
        const v = await this.api.ping();
        if (v.length > 0) {
          this.status = 'running';
          Log.info('Core', `core is up: ${v}`);
          return;
        }
        // 进程可能已退出
        if (!this.isPidAlive(pid)) {
          break;
        }
      }
      this.status = 'error';
      this.lastError = '内核启动超时,请检查内核是否适配 OHOS(见 docs/BUILD-CORE.md)';
      await this.stop();
      throw new Error(this.lastError);
    } catch (e) {
      if (this.status !== 'error') {
        this.status = 'error';
      }
      this.lastError = e instanceof Error ? e.message : `${e}`;
      Log.error('Core', `start failed: ${this.lastError}`);
      throw e as Error;
    }
  }

  /** 停止内核(仅本应用拉起的进程) */
  async stop(): Promise<void> {
    if (this.pid > 0) {
      const pid = this.pid;
      try {
        process.kill(15, pid);
        await this.sleep(400);
        try {
          process.kill(9, pid);
        } catch (e2) {
          // 已退出
        }
      } catch (e) {
        Log.debug('Core', `kill ${pid}: ${JSON.stringify(e)}`);
      }
      this.pid = -1;
    }
    this.status = 'stopped';
  }

  /** 重启内核 */
  async restart(cfg: VergeConfig, tunFd: number): Promise<void> {
    this.status = 'restarting';
    await this.stop();
    await this.start(cfg, tunFd);
  }

  /**
   * 重新加载配置(切换订阅/修改设置后)
   * 内核在线则热重载,失败抛错
   */
  async reloadConfig(cfg: VergeConfig, tunFd: number): Promise<void> {
    const path = this.profiles.generateRuntimeConfig(cfg, tunFd >= 0);
    await this.api.putConfigs(path);
  }

  private isPidAlive(pid: number): boolean {
    try {
      return process.kill(0, pid);
    } catch (e) {
      return false;
    }
  }

  private sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(() => resolve(), ms);
    });
  }
}
