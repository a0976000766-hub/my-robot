import type { SaveData } from './types';

/** 資料存取介面：未來可替換/擴充為 SupabaseAdapter 等雲端來源（M1 未連接）。 */
export interface StorageAdapter {
  load(): SaveData | null;
  save(data: SaveData): SaveData;
  reset(): void;
  exportBackup(data: SaveData): string;
  importBackup(json: string): SaveData;
}

export function validateSaveData(v: unknown): v is SaveData {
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

export class LocalStorageAdapter implements StorageAdapter {
  constructor(private key: string, private store: Storage = localStorage) {}

  load(): SaveData | null {
    const raw = this.store.getItem(this.key);
    if (!raw) return null;
    try {
      const parsed: unknown = JSON.parse(raw);
      return validateSaveData(parsed) ? parsed : null;
    } catch { return null; }
  }

  save(data: SaveData): SaveData {
    const next: SaveData = {
      ...data,
      player: { ...data.player, saveVersion: data.player.saveVersion + 1, updatedAt: new Date().toISOString() },
    };
    if (!validateSaveData(next)) throw new Error('存檔資料不完整，拒絕寫入');
    const json = JSON.stringify(next);
    // 先寫暫存鍵並讀回驗證，成功才覆蓋主鍵；失敗不覆蓋原本有效資料。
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
    if (!validateSaveData(parsed)) throw new Error('備份格式不合法，拒絕匯入');
    return this.save(parsed);
  }
}
