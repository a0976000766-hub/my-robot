import type { GameConfig } from './types';

export const FALLBACK_CONFIG: GameConfig = {
  baseLevels: [
    { level: 1, hangarCapacity: 1, upgradeCost: 0 },
    { level: 2, hangarCapacity: 2, upgradeCost: 100 },
    { level: 3, hangarCapacity: 3, upgradeCost: 250 },
    { level: 4, hangarCapacity: 5, upgradeCost: 500 },
    { level: 5, hangarCapacity: 8, upgradeCost: 1000 },
  ],
  teamMax: 5, initialTestResource: 300, saveStorageKey: 'my-robot-m1-save', schemaVersion: 2,
  defaultPlayerName: '指揮官', initialCapacity: 1, cameraDistance: 9, cameraHeight: 3.2,
  defaultRobotName: '初號機', newRobotNamePrefix: '機器人',
  coreParts: ['head', 'torso', 'armL', 'armR', 'legL', 'legR', 'backpack'],
  equipment: { backpackCapacity: 30, maxWeight: 120, baseEnergy: 40, unbindCost: 50, shoulderUnlockCost: 100, ammoCostPerUnit: 1 },
};

const posNum = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v) && v > 0;
const nonNeg = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v) && v >= 0;
const str = (v: unknown): v is string => typeof v === 'string' && v.length > 0;

/** 合併外部設定；欄位缺失或不合法時逐欄 fallback 並記錄警告。 */
export function mergeConfig(raw: Record<string, unknown>): { config: GameConfig; warnings: string[] } {
  const warnings: string[] = [];
  const c: GameConfig = { ...FALLBACK_CONFIG, equipment: { ...FALLBACK_CONFIG.equipment } };
  const base = raw.base_upgrade as { levels?: unknown } | undefined;
  if (Array.isArray(base?.levels) && base.levels.length > 0 &&
      base.levels.every((l) => { const o = l as Record<string, unknown>; return posNum(o.level) && posNum(o.hangarCapacity) && nonNeg(o.upgradeCost); })) {
    c.baseLevels = base.levels as GameConfig['baseLevels'];
  } else warnings.push('base_upgrade.json 不合法，使用預設');
  const g = (raw.game_settings ?? {}) as Record<string, unknown>;
  if (posNum(g.teamMax)) c.teamMax = g.teamMax; else warnings.push('teamMax 不合法，使用預設');
  if (nonNeg(g.initialTestResource)) c.initialTestResource = g.initialTestResource;
  if (str(g.saveStorageKey)) c.saveStorageKey = g.saveStorageKey;
  if (posNum(g.schemaVersion)) c.schemaVersion = g.schemaVersion;
  if (str(g.defaultPlayerName)) c.defaultPlayerName = g.defaultPlayerName;
  const h = (raw.hangar_settings ?? {}) as Record<string, unknown>;
  if (posNum(h.initialCapacity)) c.initialCapacity = h.initialCapacity;
  if (posNum(h.cameraDistance)) c.cameraDistance = h.cameraDistance;
  if (posNum(h.cameraHeight)) c.cameraHeight = h.cameraHeight;
  const r = (raw.robot_settings ?? {}) as Record<string, unknown>;
  if (str(r.defaultRobotName)) c.defaultRobotName = r.defaultRobotName;
  if (str(r.newRobotNamePrefix)) c.newRobotNamePrefix = r.newRobotNamePrefix;
  if (Array.isArray(r.coreParts) && r.coreParts.length === 7 && r.coreParts.every(str)) c.coreParts = r.coreParts as string[];
  else warnings.push('coreParts 不合法，使用預設七部位');
  const e = (raw.equipment ?? {}) as Record<string, unknown>;
  for (const k of ['backpackCapacity','maxWeight','baseEnergy','unbindCost','shoulderUnlockCost','ammoCostPerUnit'] as const) {
    if (posNum(e[k]) || (k !== 'backpackCapacity' && nonNeg(e[k]))) c.equipment[k] = e[k] as number;
    else if (e[k] !== undefined) warnings.push(`equipment.${k} 不合法，使用預設`);
  }
  return { config: c, warnings };
}

export async function loadConfig(): Promise<{ config: GameConfig; warnings: string[] }> {
  const names = ['base_upgrade', 'game_settings', 'hangar_settings', 'robot_settings', 'equipment'];
  const raw: Record<string, unknown> = {};
  const warnings: string[] = [];
  for (const n of names) {
    try {
      const res = await fetch(`configs/${n}.json`);
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      raw[n] = await res.json();
    } catch (e) {
      warnings.push(`${n}.json 讀取失敗（${(e as Error).message}），使用預設`);
    }
  }
  const merged = mergeConfig(raw);
  return { config: merged.config, warnings: [...warnings, ...merged.warnings] };
}
