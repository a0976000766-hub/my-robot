import type { EquipmentItem, SaveData } from './types';
import { CATALOG, SLOT_IDS, seedEquipment } from './equipment';

/** 資料存取介面：未來可替換/擴充為 SupabaseAdapter 等雲端來源（M2 未連接）。 */
export interface StorageAdapter {
  load(): SaveData | null;
  save(data: SaveData): SaveData;
  reset(): void;
  exportBackup(data: SaveData): string;
  importBackup(json: string): SaveData;
}

const isItem = (v: unknown): v is EquipmentItem => {
  if (!v || typeof v !== 'object') return false;
  const i = v as Record<string, unknown>;
  return typeof i.instanceId === 'string' && !!i.instanceId &&
    typeof i.defId === 'string' && CATALOG.some((c) => c.defId === i.defId) &&
    typeof i.level === 'number' &&
    (i.boundRobotId === null || typeof i.boundRobotId === 'string') &&
    (i.ammo === null || (typeof i.ammo === 'number' && i.ammo >= 0));
};

function validateBase(v: unknown): v is Record<string, unknown> {
  if (!v || typeof v !== 'object') return false;
  const d = v as Record<string, unknown>;
  const p = d.player as Record<string, unknown> | undefined;
  const b = d.base as Record<string, unknown> | undefined;
  if (!p || typeof p.playerId !== 'string' || !p.playerId || typeof p.playerName !== 'string' ||
      typeof p.createdAt !== 'string' || typeof p.updatedAt !== 'string' ||
      typeof p.saveVersion !== 'number' || typeof p.schemaVersion !== 'number') return false;
  if (!b || typeof b.level !== 'number' || typeof b.testResource !== 'number') return false;
  if (!Array.isArray(d.robots) || d.robots.length === 0) return false;
  for (const r of d.robots as Record<string, unknown>[]) {
    if (!r || typeof r.robotId !== 'string' || !r.robotId || typeof r.robotName !== 'string' ||
        r.ownerPlayerId !== p.playerId) return false;
  }
  if (!Array.isArray(d.team)) return false;
  const ids = new Set((d.robots as { robotId: string }[]).map((r) => r.robotId));
  if (!(d.team as unknown[]).every((id) => typeof id === 'string' && ids.has(id))) return false;
  if (typeof d.selectedRobotId !== 'string' || !ids.has(d.selectedRobotId)) return false;
  return true;
}

/** M2 schema v2 完整驗證：16+1 槽、裝備實例引用完整、同一實例不可重複裝備。 */
export function validateSaveData(v: unknown): v is SaveData {
  if (!validateBase(v)) return false;
  const d = v as unknown as SaveData;
  if (d.player.schemaVersion !== 2) return false;
  if (!Array.isArray(d.backpack) || !Array.isArray(d.overflow)) return false;
  if (![...d.backpack, ...d.overflow].every(isItem)) return false;
  const itemIds = new Set([...d.backpack, ...d.overflow].map((i) => i.instanceId));
  if (itemIds.size !== d.backpack.length + d.overflow.length) return false;
  const used = new Set<string>();
  for (const r of d.robots) {
    if (!r.equipment || typeof r.shoulderUnlocked !== 'boolean') return false;
    for (const slot of SLOT_IDS) {
      if (!(slot in r.equipment)) return false;
      const id = r.equipment[slot];
      if (id !== null) {
        if (typeof id !== 'string' || !itemIds.has(id) || used.has(id)) return false;
        used.add(id);
      }
    }
  }
  return true;
}

/** M1 schema v1 存檔遷移至 v2：保留玩家/基地/機器人/編隊，補發裝備與背包。 */
export function migrateSave(v: unknown): SaveData | null {
  if (validateSaveData(v)) return v;
  if (!validateBase(v)) return null;
  const d = v as Record<string, unknown>;
  const player = d.player as SaveData['player'];
  if (player.schemaVersion !== 1) return null;
  const newId = () => crypto.randomUUID();
  const backpack: EquipmentItem[] = [];
  const robots = (d.robots as Record<string, unknown>[]).map((r, idx) => {
    const seed = seedEquipment(newId);
    // 第一台補發完整初始裝備（含 B/C 與武器），其餘只補 A 型七部位
    backpack.push(...(idx === 0 ? seed.items : seed.items.slice(0, 7)));
    return {
      robotId: r.robotId as string, robotName: r.robotName as string,
      createdAt: (r.createdAt as string) ?? player.createdAt,
      updatedAt: (r.updatedAt as string) ?? player.updatedAt,
      ownerPlayerId: player.playerId,
      equipment: seed.equipped, shoulderUnlocked: false,
    };
  });
  const migrated: SaveData = {
    player: { ...player, schemaVersion: 2 },
    base: d.base as SaveData['base'],
    robots,
    team: d.team as string[],
    selectedRobotId: d.selectedRobotId as string,
    backpack, overflow: [],
  };
  return validateSaveData(migrated) ? migrated : null;
}

export class LocalStorageAdapter implements StorageAdapter {
  constructor(private key: string, private store: Storage = localStorage) {}

  load(): SaveData | null {
    const raw = this.store.getItem(this.key);
    if (!raw) return null;
    try {
      const parsed: unknown = JSON.parse(raw);
      // v1 存檔自動遷移 v2；遷移後由呼叫端存回
      return migrateSave(parsed);
    } catch { return null; }
  }

  save(data: SaveData): SaveData {
    const next: SaveData = {
      ...data,
      player: { ...data.player, saveVersion: data.player.saveVersion + 1, updatedAt: new Date().toISOString() },
    };
    if (!validateSaveData(next)) throw new Error('存檔資料不完整，拒絕寫入');
    const json = JSON.stringify(next);
    const tmpKey = `${this.key}.tmp`;
    this.store.setItem(tmpKey, json);
    const check = this.store.getItem(tmpKey);
    if (check !== json || !validateSaveData(JSON.parse(check))) {
      this.store.removeItem(tmpKey);
      throw new Error('存檔驗證失敗，原資料保留');
    }
    this.store.setItem(this.key, json);
    this.store.removeItem(tmpKey);
    return next;
  }

  reset(): void { this.store.removeItem(this.key); this.store.removeItem(`${this.key}.tmp`); }
  exportBackup(data: SaveData): string { return JSON.stringify(data, null, 2); }

  importBackup(json: string): SaveData {
    let parsed: unknown;
    try { parsed = JSON.parse(json); } catch { throw new Error('備份不是有效 JSON'); }
    const migrated = migrateSave(parsed);
    if (!migrated) throw new Error('備份格式不合法，拒絕匯入');
    return this.save(migrated);
  }
}
