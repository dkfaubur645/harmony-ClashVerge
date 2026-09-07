/**
 * mihomo external controller 客户端
 * REST: Authorization: Bearer {secret}
 * WebSocket: ?token={secret} (mihomo 约定)
 */
import http from '@ohos.net.http';
import webSocket from '@ohos.net.webSocket';
import { Log } from './Log';
import {
  IClashConfig, IConnectionsData, IProxiesData, IProxy, IRule, IRulesData, IVersionData
} from '../model/ClashTypes';

export class ApiError extends Error {
  readonly code: number;

  constructor(code: number, message: string) {
    super(message);
    this.code = code;
  }
}

interface WsHandler {
  onMessage: (data: string) => void;
}

/** 带自动重连的 WebSocket */
class ReconnectingWs {
  private ws?: webSocket.WebSocket;
  private url: string = '';
  private token: string = '';
  private closed: boolean = false;
  private retry: number = 0;
  private handler?: WsHandler;
  private reopenTimer?: number;

  start(url: string, token: string, handler: WsHandler): void {
    this.url = url;
    this.token = token;
    this.handler = handler;
    this.closed = false;
    this.open();
  }

  private open(): void {
    if (this.closed) {
      return;
    }
    const ws = webSocket.createWebSocket();
    this.ws = ws;
    ws.on('open', () => {
      this.retry = 0;
      Log.debug('WS', `opened ${this.url}`);
    });
    ws.on('message', (err, value) => {
      if (!err && typeof value === 'string') {
        this.handler?.onMessage(value);
      }
    });
    ws.on('close', () => {
      this.scheduleReconnect();
    });
    ws.on('error', () => {
      this.scheduleReconnect();
    });
    const full = `${this.url}${this.url.includes('?') ? '&' : '?'}token=${encodeURIComponent(this.token)}`;
    ws.connect(full, (err) => {
      if (err) {
        Log.debug('WS', `connect fail ${this.url}: ${err.message}`);
        this.scheduleReconnect();
      }
    });
  }

  private scheduleReconnect(): void {
    if (this.closed) {
      return;
    }
    try {
      this.ws?.off('open');
      this.ws?.off('message');
      this.ws?.off('close');
      this.ws?.off('error');
      this.ws?.close();
    } catch (e) {
      // ignore
    }
    this.ws = undefined;
    this.retry++;
    const delayMs = Math.min(15000, 800 * this.retry);
    this.reopenTimer = setTimeout(() => this.open(), delayMs);
  }

  stop(): void {
    this.closed = true;
    if (this.reopenTimer !== undefined) {
      clearTimeout(this.reopenTimer);
      this.reopenTimer = undefined;
    }
    try {
      this.ws?.off('open');
      this.ws?.off('message');
      this.ws?.off('close');
      this.ws?.off('error');
      this.ws?.close();
    } catch (e) {
      // ignore
    }
    this.ws = undefined;
  }

  get isClosed(): boolean {
    return this.closed;
  }
}

export class ClashApi {
  private baseUrl: string = 'http://127.0.0.1:9090';
  private secret: string = '';

  configure(baseUrl: string, secret: string): void {
    if (!baseUrl.startsWith('http')) {
      this.baseUrl = `http://${baseUrl}`;
    } else {
      this.baseUrl = baseUrl;
    }
    this.secret = secret;
  }

  private headers(): Record<string, string> {
    const h: Record<string, string> = {
      'Content-Type': 'application/json'
    };
    if (this.secret.length > 0) {
      h['Authorization'] = `Bearer ${this.secret}`;
    }
    return h;
  }

  async request(method: string, path: string, body?: string): Promise<Object> {
    const httpInst = http.createHttp();
    try {
      const option: http.HttpRequestOptions = {
        method: method as http.RequestMethod,
        header: this.headers(),
        connectTimeout: 6000,
        readTimeout: 12000,
        expectDataType: http.HttpDataType.STRING,
        extraData: body
      };
      const resp = await httpInst.request(`${this.baseUrl}${path}`, option);
      const code = resp.responseCode;
      if (code >= 200 && code < 300) {
        const text = resp.result as string;
        if (text === undefined || text === null || text.length === 0) {
          const empty: Record<string, Object> = {};
          return empty;
        }
        return JSON.parse(text) as Object;
      }
      let msg = `HTTP ${code}`;
      try {
        const t = resp.result as string;
        const m = JSON.parse(t) as Record<string, Object>;
        if (m['message'] !== undefined) {
          msg = `${msg}: ${m['message']}`;
        }
      } catch (e) {
        // ignore parse error
      }
      throw new ApiError(code, msg);
    } finally {
      httpInst.destroy();
    }
  }

  // ---------- REST ----------

  async getVersion(): Promise<IVersionData> {
    const v = await this.request('GET', '/version');
    const m = v as Record<string, Object>;
    return {
      version: (m['version'] as string) ?? '',
      meta: m['meta'] === true
    };
  }

  /** 健康检查,返回版本号,失败返回空串 */
  async ping(): Promise<string> {
    try {
      const v = await this.getVersion();
      return v.version;
    } catch (e) {
      return '';
    }
  }

  async getConfigs(): Promise<IClashConfig> {
    const v = await this.request('GET', '/configs');
    return v as IClashConfig;
  }

  async patchConfigs(patch: Record<string, Object>): Promise<void> {
    await this.request('PATCH', '/configs', JSON.stringify(patch));
  }

  async putConfigs(path: string): Promise<void> {
    await this.request('PUT', '/configs?force=true', JSON.stringify({ path: path }));
  }

  async getProxies(): Promise<IProxiesData> {
    const v = await this.request('GET', '/proxies');
    const m = v as Record<string, Object>;
    const out: Record<string, IProxy> = {};
    const raw = m['proxies'] as Record<string, Object>;
    if (raw !== undefined && raw !== null) {
      const names = Object.keys(raw);
      for (const n of names) {
        out[n] = raw[n] as IProxy;
      }
    }
    return { proxies: out };
  }

  async selectProxy(group: string, name: string): Promise<void> {
    await this.request('PUT', `/proxies/${encodeURIComponent(group)}`, JSON.stringify({ name: name }));
  }

  /**
   * 单节点测速,超时返回 0(mihomo 408 规约),错误抛出
   */
  async getProxyDelay(name: string, url: string, timeoutMs: number): Promise<number> {
    try {
      const v = await this.request('GET',
        `/proxies/${encodeURIComponent(name)}/delay?timeout=${timeoutMs}&url=${encodeURIComponent(url)}`);
      const m = v as Record<string, Object>;
      const d = m['delay'];
      if (typeof d === 'number') {
        return d;
      }
      return 0;
    } catch (e) {
      if (e instanceof ApiError && e.code === 408) {
        return 0;
      }
      throw e as Error;
    }
  }

  /**
   * 全组测速:返回 { 节点名: 延迟 },超时节点不在结果中
   */
  async getGroupDelay(group: string, url: string, timeoutMs: number): Promise<Record<string, number>> {
    const v = await this.request('GET',
      `/group/${encodeURIComponent(group)}/delay?timeout=${timeoutMs}&url=${encodeURIComponent(url)}`);
    const m = v as Record<string, Object>;
    const out: Record<string, number> = {};
    const keys = Object.keys(m);
    for (const k of keys) {
      const val = m[k];
      if (typeof val === 'number') {
        out[k] = val;
      }
    }
    return out;
  }

  async getRules(): Promise<IRule[]> {
    const v = await this.request('GET', '/rules');
    const d = v as IRulesData;
    return d.rules ?? [];
  }

  async getConnections(): Promise<IConnectionsData> {
    const v = await this.request('GET', '/connections');
    return v as IConnectionsData;
  }

  async closeConnection(id: string): Promise<void> {
    await this.request('DELETE', `/connections/${encodeURIComponent(id)}`);
  }

  async closeAllConnections(): Promise<void> {
    await this.request('DELETE', '/connections');
  }

  async updateGeoDatabases(): Promise<void> {
    await this.request('POST', '/configs/geo');
  }

  // ---------- WebSocket ----------

  private wsTraffic?: ReconnectingWs;
  private wsLogs?: ReconnectingWs;
  private wsConns?: ReconnectingWs;

  private wsUrl(path: string): string {
    const host = this.baseUrl.replace(/^https?:\/\//, '');
    return `ws://${host}${path}`;
  }

  watchTraffic(onItem: (up: number, down: number, upTotal: number, downTotal: number) => void): void {
    this.wsTraffic?.stop();
    const ws = new ReconnectingWs();
    this.wsTraffic = ws;
    ws.start(this.wsUrl('/traffic'), this.secret, {
      onMessage: (data: string) => {
        try {
          const m = JSON.parse(data) as Record<string, Object>;
          const up = (m['up'] as number) ?? 0;
          const down = (m['down'] as number) ?? 0;
          const upT = (m['upTotal'] as number) ?? -1;
          const downT = (m['downTotal'] as number) ?? -1;
          onItem(up, down, upT, downT);
        } catch (e) {
          // ignore malformed frame
        }
      }
    });
  }

  watchLogs(level: string, onItem: (type: string, payload: string) => void): void {
    this.wsLogs?.stop();
    const ws = new ReconnectingWs();
    this.wsLogs = ws;
    ws.start(this.wsUrl(`/logs?level=${level}`), this.secret, {
      onMessage: (data: string) => {
        try {
          const m = JSON.parse(data) as Record<string, Object>;
          onItem((m['type'] as string) ?? 'info', (m['payload'] as string) ?? '');
        } catch (e) {
          // ignore
        }
      }
    });
  }

  watchConnections(onData: (data: IConnectionsData) => void): void {
    this.wsConns?.stop();
    const ws = new ReconnectingWs();
    this.wsConns = ws;
    ws.start(this.wsUrl('/connections'), this.secret, {
      onMessage: (data: string) => {
        try {
          onData(JSON.parse(data) as IConnectionsData);
        } catch (e) {
          // ignore
        }
      }
    });
  }

  /** 仅停止日志订阅 */
  stopLogs(): void {
    this.wsLogs?.stop();
    this.wsLogs = undefined;
  }

  stopWatching(): void {
    this.wsTraffic?.stop();
    this.wsLogs?.stop();
    this.wsConns?.stop();
    this.wsTraffic = undefined;
    this.wsLogs = undefined;
    this.wsConns = undefined;
  }
}
