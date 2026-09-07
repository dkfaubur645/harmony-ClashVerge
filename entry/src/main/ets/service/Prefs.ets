/**
 * 应用设置持久化(preferences)
 */
import { preferences } from '@kit.ArkData';
import { Context } from '@kit.AbilityKit';
import { DEFAULT_EXT_CTL, DEFAULT_TEST_URL, VergeConfig } from '../model/AppTypes';
import { Log } from './Log';

const PREF_NAME = 'clash_verge_prefs';
const KEY_CONFIG = 'verge_config_json';

export class Prefs {
  private static store?: preferences.Preferences;

  static async init(context: Context): Promise<void> {
    if (Prefs.store) {
      return;
    }
    try {
      Prefs.store = await preferences.getPreferences(context, PREF_NAME);
    } catch (e) {
      Log.error('Prefs', `init failed: ${JSON.stringify(e)}`);
      Prefs.store = await preferences.getPreferences(context, `${PREF_NAME}_fallback`);
    }
  }

  static defaults(): VergeConfig {
    return {
      language: '',
      theme: 'auto',
      mixedPort: 7897,
      allowLan: false,
      mode: 'rule',
      logLevel: 'info',
      ipv6: true,
      externalController: DEFAULT_EXT_CTL,
      secret: 'clash-verge-harmony',
      urlTest: DEFAULT_TEST_URL,
      timeout: 5000,
      autoUpdateHours: 0,
      coreEntryPoint: 'libmihomo.so:Main',
      autoStart: false
    };
  }

  static async load(): Promise<VergeConfig> {
    const def = Prefs.defaults();
    if (!Prefs.store) {
      return def;
    }
    const raw = Prefs.store.getSync(KEY_CONFIG, '') as string;
    if (raw.length === 0) {
      return def;
    }
    try {
      const saved = JSON.parse(raw) as VergeConfig;
      // 逐字段合并,容忍旧版本缺字段
      def.language = saved.language ?? def.language;
      def.theme = saved.theme ?? def.theme;
      def.mixedPort = saved.mixedPort ?? def.mixedPort;
      def.allowLan = saved.allowLan ?? def.allowLan;
      def.mode = saved.mode ?? def.mode;
      def.logLevel = saved.logLevel ?? def.logLevel;
      def.ipv6 = saved.ipv6 ?? def.ipv6;
      def.externalController = saved.externalController ?? def.externalController;
      def.secret = saved.secret ?? def.secret;
      def.urlTest = saved.urlTest ?? def.urlTest;
      def.timeout = saved.timeout ?? def.timeout;
      def.autoUpdateHours = saved.autoUpdateHours ?? def.autoUpdateHours;
      def.coreEntryPoint = saved.coreEntryPoint ?? def.coreEntryPoint;
      def.autoStart = saved.autoStart ?? def.autoStart;
    } catch (e) {
      Log.error('Prefs', 'parse saved config failed, using defaults');
    }
    return def;
  }

  static async save(cfg: VergeConfig): Promise<void> {
    if (!Prefs.store) {
      return;
    }
    await Prefs.store.put(KEY_CONFIG, JSON.stringify(cfg));
    await Prefs.store.flush();
  }
}
