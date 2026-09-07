/**
 * 精简 YAML 解析/序列化(零依赖)
 * 覆盖 Clash 订阅常见语法:
 *  - 嵌套 map / list(缩进式)
 *  - list 项内联 map ("- name: x" 后续字段对齐)
 *  - 单行 flow 序列 [a, b] 与 flow map {a: 1}
 *  - 引号字符串 / 数字 / 布尔 / null / 注释
 *  - 块标量 | 与 > (按字面合并)
 * 不支持: anchors/aliases(&a *a)、多文档(---)、复杂标签
 * 解析结果为 Object:运行时为 string | number | boolean | Record<string, Object> | Object[]
 */

const SCALAR_NULL = 'null';
const SCALAR_TRUE = 'true';
const SCALAR_FALSE = 'false';

export class Yaml {
  // ---------- 运行时类型判断辅助 ----------
  static isMap(v: Object | undefined): boolean {
    return v !== undefined && v !== null && typeof v === 'object' && !Array.isArray(v);
  }

  static isList(v: Object | undefined): boolean {
    return v !== undefined && v !== null && typeof v === 'object' && Array.isArray(v);
  }

  static asMap(v: Object | undefined, def?: Record<string, Object>): Record<string, Object> {
    if (Yaml.isMap(v)) {
      return v as Record<string, Object>;
    }
    return def ?? {} as Record<string, Object>;
  }

  static asList(v: Object | undefined, def?: Object[]): Object[] {
    if (Yaml.isList(v)) {
      return v as Object[];
    }
    return def ?? [];
  }

  static asString(v: Object | undefined, def: string = ''): string {
    if (v === undefined || v === null) {
      return def;
    }
    if (typeof v === 'string') {
      return v;
    }
    if (typeof v === 'number' || typeof v === 'boolean') {
      return `${v}`;
    }
    return def;
  }

  static asNumber(v: Object | undefined, def: number = 0): number {
    if (typeof v === 'number') {
      return v;
    }
    if (typeof v === 'string' && v.length > 0) {
      const n = Number(v);
      if (!Number.isNaN(n)) {
        return n;
      }
    }
    return def;
  }

  static asBool(v: Object | undefined, def: boolean = false): boolean {
    if (typeof v === 'boolean') {
      return v;
    }
    if (typeof v === 'string') {
      return v === SCALAR_TRUE || v === 'yes' || v === 'on';
    }
    if (typeof v === 'number') {
      return v !== 0;
    }
    return def;
  }

  // ---------- 解析 ----------

  /**
   * 解析 YAML 文本,失败抛出 Error(带行号)
   */
  static parse(text: string): Record<string, Object> {
    const lines = Yaml.splitLines(text);
    const ctx = new ParseCtx(lines);
    ctx.skipJunk();
    if (ctx.eof() || ctx.cur().trim() === '---') {
      // 空文档或多文档头
      if (!ctx.eof() && ctx.cur().trim() === '---') {
        ctx.i++;
      }
    }
    const result = Yaml.parseMap(ctx, 0);
    return result;
  }

  private static splitLines(text: string): string[] {
    const out: string[] = [];
    let cur = '';
    for (let i = 0; i < text.length; i++) {
      const ch = text[i];
      if (ch === '\n') {
        out.push(cur.replace(/\r/g, ''));
        cur = '';
      } else {
        cur += ch;
      }
    }
    if (cur.length > 0) {
      out.push(cur.replace(/\r/g, ''));
    }
    return out;
  }

  private static indentOf(line: string): number {
    let n = 0;
    while (n < line.length && line[n] === ' ') {
      n++;
    }
    return n;
  }

  /** 解析一个 map 块,所有键缩进为 indent */
  private static parseMap(ctx: ParseCtx, indent: number): Record<string, Object> {
    const map: Record<string, Object> = {};
    while (true) {
      ctx.skipJunk();
      if (ctx.eof()) {
        break;
      }
      const line = ctx.cur();
      const ind = Yaml.indentOf(line);
      if (ind < indent) {
        break;
      }
      if (ind > indent) {
        throw new Error(`YAML 缩进异常 第${ctx.i + 1}行: "${line.trim()}"`);
      }
      const trimmed = line.trim();
      if (trimmed.startsWith('- ') || trimmed === '-') {
        break; // 属于上层 list
      }
      const kv = Yaml.splitKey(trimmed);
      if (kv === null) {
        throw new Error(`YAML 语法错误 第${ctx.i + 1}行: "${trimmed}"`);
      }
      const key = kv[0];
      const rest = kv[1];
      ctx.i++;
      if (rest.length > 0) {
        // 同行值
        map[key] = Yaml.parseInlineValue(rest, ctx, indent + 2);
      } else {
        // 值在后续行(嵌套 map/list/block scalar)
        map[key] = Yaml.parseChild(ctx, indent);
      }
    }
    return map;
  }

  /** 解析 key 后续行的子节点 */
  private static parseChild(ctx: ParseCtx, parentIndent: number): Object {
    ctx.skipJunk();
    if (ctx.eof()) {
      return '';
    }
    const line = ctx.cur();
    const ind = Yaml.indentOf(line);
    const trimmed = line.trim();
    if (Yaml.isBlockScalarMarker(trimmed)) {
      ctx.i++;
      return Yaml.parseBlockScalar(ctx, parentIndent, trimmed);
    }
    if (ind <= parentIndent) {
      // 空值
      if (trimmed.startsWith('- ') || trimmed === '-') {
        // 同缩进的 list 仍是子节点
        if (ind === parentIndent) {
          return Yaml.parseList(ctx, ind);
        }
      }
      return '';
    }
    if (trimmed.startsWith('- ') || trimmed === '-') {
      return Yaml.parseList(ctx, ind);
    }
    return Yaml.parseMap(ctx, ind);
  }

  /** 解析 list 块,项缩进为 indent */
  private static parseList(ctx: ParseCtx, indent: number): Object[] {
    const list: Object[] = [];
    while (true) {
      ctx.skipJunk();
      if (ctx.eof()) {
        break;
      }
      const line = ctx.cur();
      const ind = Yaml.indentOf(line);
      const trimmed = line.trim();
      if (ind !== indent || !(trimmed.startsWith('- ') || trimmed === '-')) {
        if (ind > indent) {
          throw new Error(`YAML 列表缩进异常 第${ctx.i + 1}行: "${trimmed}"`);
        }
        break;
      }
      const itemIndent = ind + 2;
      let rest: string;
      if (trimmed === '-') {
        rest = '';
      } else {
        rest = trimmed.slice(2);
      }
      // list item 可能:纯 scalar / flow / "- key: value" 开头的 map
      const kv = rest.length > 0 ? Yaml.splitKey(rest) : null;
      if (kv !== null) {
        // map item:回退当前行,将 "- " 替换为空格参与 map 解析
        ctx.replaceCur(' '.repeat(itemIndent) + rest);
        const m = Yaml.parseMap(ctx, itemIndent);
        list.push(m);
      } else {
        ctx.i++;
        if (rest.length === 0) {
          // 嵌套块
          list.push(Yaml.parseChild(ctx, indent));
        } else {
          list.push(Yaml.parseInlineValue(rest, ctx, itemIndent));
        }
      }
    }
    return list;
  }

  /** 是否为块标量标记: | > |- >- |+ >+ |2 等 */
  private static isBlockScalarMarker(s: string): boolean {
    if (s.length < 1 || (s[0] !== '|' && s[0] !== '>')) {
      return false;
    }
    const rest = s.slice(1);
    return /^[+-]?\d*[+-]?$/.test(rest) && rest.length < 3;
  }

  /** 块标量: 收集比 parentIndent 更深的连续行 */
  private static parseBlockScalar(ctx: ParseCtx, parentIndent: number, marker: string): string {
    const parts: string[] = [];
    const isFolded = marker.startsWith('>');
    let blockIndent = -1;
    while (!ctx.eof()) {
      const l = ctx.cur();
      if (l.trim().length === 0) {
        parts.push('');
        ctx.i++;
        continue;
      }
      const li = Yaml.indentOf(l);
      if (li <= parentIndent) {
        break;
      }
      if (blockIndent < 0) {
        blockIndent = li;
      }
      if (li < blockIndent) {
        break;
      }
      parts.push(l.slice(blockIndent));
      ctx.i++;
    }
    while (parts.length > 0 && parts[parts.length - 1].length === 0) {
      parts.pop();
    }
    return parts.join(isFolded ? ' ' : '\n');
  }

  /** 解析同行值:flow / scalar / 引号 / 块标量 */
  private static parseInlineValue(raw: string, ctx: ParseCtx, childIndent: number): Object {
    let s = raw.trim();
    if (s.startsWith('&') || s.startsWith('*')) {
      throw new Error(`暂不支持 YAML 锚点/引用: "${s.slice(0, 24)}"`);
    }
    if (Yaml.isBlockScalarMarker(s)) {
      return Yaml.parseBlockScalar(ctx, childIndent - 2, s);
    }
    if (s.startsWith('[')) {
      return Yaml.parseFlow(s, ctx);
    }
    if (s.startsWith('{')) {
      return Yaml.parseFlow(s, ctx);
    }
    return Yaml.parseScalar(s);
  }

  /** 解析标量值(供 FlowParser 复用) */
  static parseScalar(s: string): Object {
    s = Yaml.stripComment(s).trim();
    if (s.length === 0) {
      return '';
    }
    if (s.length >= 2 && s[0] === '"' && s[s.length - 1] === '"') {
      return Yaml.unescapeDouble(s.slice(1, s.length - 1));
    }
    if (s.length >= 2 && s[0] === '\'' && s[s.length - 1] === '\'') {
      return s.slice(1, s.length - 1).replace(/''/g, '\'');
    }
    const low = s.toLowerCase();
    if (low === SCALAR_NULL || low === '~') {
      return '';
    }
    if (low === SCALAR_TRUE) {
      return true;
    }
    if (low === SCALAR_FALSE) {
      return false;
    }
    if (/^-?\d+$/.test(s)) {
      const n = Number(s);
      if (Number.isSafeInteger(n)) {
        return n;
      }
    }
    if (/^-?\d*\.\d+$/.test(s)) {
      return Number(s);
    }
    return s;
  }

  /** 去掉行内注释:# 前有空白或位于引号外 */
  private static stripComment(s: string): string {
    let inS = false;
    let inD = false;
    for (let i = 0; i < s.length; i++) {
      const c = s[i];
      if (c === '\'' && !inD) {
        inS = !inS;
      } else if (c === '"' && !inS) {
        inD = !inD;
      } else if (c === '#' && !inS && !inD) {
        if (i === 0 || s[i - 1] === ' ' || s[i - 1] === '\t') {
          return s.slice(0, i);
        }
      }
    }
    return s;
  }

  /** 拆分 key: value。返回 [key, rest],无冒号返回 null */
  private static splitKey(s: string): [string, string] | null {
    if (s.length === 0) {
      return null;
    }
    let inS = false;
    let inD = false;
    let depth = 0;
    for (let i = 0; i < s.length; i++) {
      const c = s[i];
      if (c === '\'' && !inD) {
        inS = !inS;
      } else if (c === '"' && !inS) {
        inD = !inD;
      } else if (!inS && !inD) {
        if (c === '[' || c === '{') {
          depth++;
        } else if (c === ']' || c === '}') {
          depth--;
        } else if (c === ':' && depth === 0) {
          if (i + 1 >= s.length) {
            return [Yaml.keyStr(s.slice(0, i).trim()), ''];
          }
          const after = s[i + 1];
          if (after === ' ' || after === '\t') {
            return [Yaml.keyStr(s.slice(0, i).trim()), s.slice(i + 1).trim()];
          }
        }
      }
    }
    return null;
  }

  private static keyStr(k: string): string {
    if (k.length >= 2 && ((k[0] === '"' && k[k.length - 1] === '"') || (k[0] === '\'' && k[k.length - 1] === '\''))) {
      return k.slice(1, k.length - 1);
    }
    return k;
  }

  private static unescapeDouble(s: string): string {
    let out = '';
    for (let i = 0; i < s.length; i++) {
      const c = s[i];
      if (c === '\\' && i + 1 < s.length) {
        const n = s[i + 1];
        if (n === 'n') {
          out += '\n';
        } else if (n === 't') {
          out += '\t';
        } else if (n === '\\') {
          out += '\\';
        } else if (n === '"') {
          out += '"';
        } else {
          out += n;
        }
        i++;
      } else {
        out += c;
      }
    }
    return out;
  }

  /** 解析 flow 语法 [..] {..},可能跨行 */
  private static parseFlow(first: string, ctx: ParseCtx): Object {
    let s = first.trim();
    while (!Yaml.flowBalanced(s) && !ctx.eof()) {
      s += ' ' + ctx.cur().trim();
      ctx.i++;
    }
    const p = new FlowParser(s);
    return p.parseValue();
  }

  private static flowBalanced(s: string): boolean {
    let inS = false;
    let inD = false;
    let depth = 0;
    for (let i = 0; i < s.length; i++) {
      const c = s[i];
      if (c === '\'' && !inD) {
        inS = !inS;
      } else if (c === '"' && !inS) {
        inD = !inD;
      } else if (!inS && !inD) {
        if (c === '[' || c === '{') {
          depth++;
        } else if (c === ']' || c === '}') {
          depth--;
        }
      }
    }
    return depth <= 0;
  }

  // ---------- 序列化 ----------

  static stringify(value: Object): string {
    const sb: string[] = [];
    Yaml.emit(value, 0, sb);
    let out = sb.join('\n');
    if (!out.endsWith('\n')) {
      out += '\n';
    }
    return out;
  }

  private static emit(value: Object, indent: number, sb: string[]): void {
    Yaml.emitNode(value, indent, sb, false);
  }

  private static emitNode(value: Object, indent: number, sb: string[], inList: boolean): void {
    const pad = ' '.repeat(inList ? 0 : indent);
    if (Yaml.isList(value)) {
      const arr = value as Object[];
      for (const item of arr) {
        sb.push(`${' '.repeat(indent)}- ${Yaml.inlineOf(item, indent + 2)}`);
      }
      if (arr.length === 0) {
        sb.push(`${' '.repeat(indent)}- []`);
      }
      return;
    }
    if (Yaml.isMap(value)) {
      const m = value as Record<string, Object>;
      const keys = Object.keys(m);
      for (const k of keys) {
        const v = m[k];
        const ks = Yaml.encodeKey(k);
        if (typeof v === 'string' && v.includes('\n')) {
          // 多行字符串输出为块标量,保证 roundtrip 可解析
          sb.push(`${pad}${ks}: |`);
          const lines = v.split('\n');
          for (const ln of lines) {
            sb.push(`${' '.repeat(indent + 2)}${ln}`);
          }
        } else if (Yaml.isMap(v) || Yaml.isList(v)) {
          sb.push(`${pad}${ks}:`);
          Yaml.emitNode(v, indent + 2, sb, false);
        } else {
          sb.push(`${pad}${ks}: ${Yaml.inlineOf(v, indent + 2)}`);
        }
      }
      if (keys.length === 0) {
        sb.push(`${pad}__empty__: {}`);
      }
      return;
    }
    sb.push(`${pad}${Yaml.inlineOf(value, indent)}`);
  }

  /** 标量/flow 的单行表示 */
  private static inlineOf(v: Object, childIndent: number): string {
    if (v === undefined || v === null) {
      return SCALAR_NULL;
    }
    if (typeof v === 'boolean') {
      return v ? SCALAR_TRUE : SCALAR_FALSE;
    }
    if (typeof v === 'number') {
      return `${v}`;
    }
    if (typeof v === 'string') {
      return Yaml.encodeString(v);
    }
    if (Yaml.isList(v)) {
      const arr = v as Object[];
      return '[' + arr.map((x: Object) => Yaml.inlineOf(x, childIndent)).join(', ') + ']';
    }
    if (Yaml.isMap(v)) {
      const m = v as Record<string, Object>;
      const keys = Object.keys(m);
      return '{' + keys.map((k: string) => `${Yaml.encodeKey(k)}: ${Yaml.inlineOf(m[k], childIndent)}`).join(', ') + '}';
    }
    return SCALAR_NULL;
  }

  private static encodeKey(k: string): string {
    return Yaml.encodeString(k);
  }

  private static encodeString(s: string): string {
    const needQuote = s.length === 0 ||
      /^[\s#\-?:\[{|,&*!%@`>'"%]/.test(s[0]) ||
      s.includes(': ') || s.includes(' #') || s.endsWith(':') ||
      s.includes('\n') || s.includes('\t') ||
      ['true', 'false', 'null', 'yes', 'no', 'on', 'off', '~'].includes(s.toLowerCase()) ||
      /^-?\d+$/.test(s) || /^-?\d*\.\d+$/.test(s);
    if (!needQuote) {
      return s;
    }
    return `'${s.replace(/'/g, '\'\'')}'`;
  }

  /** 浅合并:src 的键覆盖 dst */
  static merge(dst: Record<string, Object>, src: Record<string, Object>): Record<string, Object> {
    const keys = Object.keys(src);
    for (const k of keys) {
      dst[k] = src[k];
    }
    return dst;
  }

  /** 深拷贝(JSON 往返,对象均为可序列化结构) */
  static clone<T>(v: T): T {
    return JSON.parse(JSON.stringify(v)) as T;
  }
}

/** 解析上下文 */
class ParseCtx {
  lines: string[];
  i: number = 0;

  constructor(lines: string[]) {
    this.lines = lines;
  }

  eof(): boolean {
    return this.i >= this.lines.length;
  }

  cur(): string {
    return this.lines[this.i];
  }

  replaceCur(line: string): void {
    this.lines[this.i] = line;
  }

  skipJunk(): void {
    while (!this.eof()) {
      const t = this.cur().trim();
      if (t.length === 0 || t.startsWith('#') || t === '---' || t === '...') {
        this.i++;
      } else {
        break;
      }
    }
  }
}

/** flow ([..] {..}) 词法解析器 */
class FlowParser {
  private s: string;
  private p: number = 0;

  constructor(s: string) {
    this.s = s;
  }

  parseValue(): Object {
    this.skipWs();
    if (this.eof()) {
      return '';
    }
    const c = this.s[this.p];
    if (c === '[') {
      this.p++;
      const arr: Object[] = [];
      this.skipWs();
      if (!this.eof() && this.s[this.p] === ']') {
        this.p++;
        return arr;
      }
      while (!this.eof()) {
        arr.push(this.parseValue());
        this.skipWs();
        if (!this.eof() && this.s[this.p] === ',') {
          this.p++;
          continue;
        }
        if (!this.eof() && this.s[this.p] === ']') {
          this.p++;
          break;
        }
        break;
      }
      return arr;
    }
    if (c === '{') {
      this.p++;
      const m: Record<string, Object> = {};
      this.skipWs();
      if (!this.eof() && this.s[this.p] === '}') {
        this.p++;
        return m;
      }
      while (!this.eof()) {
        this.skipWs();
        const key = this.parseScalarRaw([',', ':', '}', ']']);
        this.skipWs();
        if (!this.eof() && this.s[this.p] === ':') {
          this.p++;
          m[key] = this.parseValue();
        } else {
          m[key] = '';
        }
        this.skipWs();
        if (!this.eof() && this.s[this.p] === ',') {
          this.p++;
          continue;
        }
        if (!this.eof() && this.s[this.p] === '}') {
          this.p++;
          break;
        }
        break;
      }
      return m;
    }
    // 纯 scalar(遇 , ] } 停)
    const raw = this.parseScalarRaw([',', ']', '}']);
    return Yaml.parseScalar(raw);
  }

  private parseScalarRaw(stops: string[]): string {
    this.skipWs();
    let out = '';
    if (!this.eof() && (this.s[this.p] === '"' || this.s[this.p] === '\'')) {
      const q = this.s[this.p];
      this.p++;
      while (!this.eof()) {
        const c = this.s[this.p];
        if (c === '\\' && q === '"' && this.p + 1 < this.s.length) {
          out += c + this.s[this.p + 1];
          this.p += 2;
          continue;
        }
        if (c === q) {
          if (q === '\'' && this.p + 1 < this.s.length && this.s[this.p + 1] === '\'') {
            out += '\'\'';
            this.p += 2;
            continue;
          }
          this.p++;
          break;
        }
        out += c;
        this.p++;
      }
      return q + out + q;
    }
    while (!this.eof() && !stops.includes(this.s[this.p])) {
      out += this.s[this.p];
      this.p++;
    }
    return out;
  }

  private skipWs(): void {
    while (!this.eof() && (this.s[this.p] === ' ' || this.s[this.p] === '\t')) {
      this.p++;
    }
  }

  private eof(): boolean {
    return this.p >= this.s.length;
  }
}
