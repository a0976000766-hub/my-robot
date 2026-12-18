import { describe, expect, it } from 'vitest';
import { FALLBACK_CONFIG, mergeConfig } from '../src/config';
import { LocalStorageAdapter, validateSaveData } from '../src/storage';
import { addRobot, capacityOf, createInitialSave, removeRobot, renamePlayer, renameRobot, toggleTeam, upgradeBase } from '../src/domain';

const cfg = FALLBACK_CONFIG;
class MemStore {
  m = new Map<string, string>();
  getItem(k: string) { return this.m.get(k) ?? null; }
  setItem(k: string, v: string) { this.m.set(k, v); }
  removeItem(k: string) { this.m.delete(k); }
  clear() { this.m.clear(); }
  key() { return null; }
  get length() { return this.m.size; }
}
const adapter = () => new LocalStorageAdapter('test-save', new MemStore() as unknown as Storage);

describe('M1-1 設定檔', () => {
  it('不合法欄位 fallback 並警告', () => {
    const { config, warnings } = mergeConfig({ game_settings: { teamMax: -1 }, robot_settings: { coreParts: ['head'] } });
    expect(config.teamMax).toBe(5);
    expect(config.coreParts).toHaveLength(7);
    expect(warnings.length).toBeGreaterThan(0);
  });
  it('合法設定被採用', () => {
    const { config } = mergeConfig({ game_settings: { teamMax: 3 } });
    expect(config.teamMax).toBe(3);
  });
});

describe('M1-2 存檔', () => {
  it('首次建立 PlayerAccount 與初始機器人，容量1', () => {
    const d = createInitialSave(cfg);
    expect(d.player.playerId).toBeTruthy();
    expect(d.robots).toHaveLength(1);
    expect(capacityOf(cfg, d.base.level)).toBe(1);
    expect(validateSaveData(d)).toBe(true);
  });
  it('改名不改 ID', () => {
    const d = createInitialSave(cfg);
    const d2 = renameRobot(renamePlayer(d, '新名字'), d.robots[0].robotId, '新機');
    expect(d2.player.playerId).toBe(d.player.playerId);
    expect(d2.robots[0].robotId).toBe(d.robots[0].robotId);
  });
  it('存檔 saveVersion 遞增、重讀恢復、重置、匯出匯入', () => {
    const a = adapter();
    const saved = a.save(createInitialSave(cfg));
    expect(saved.player.saveVersion).toBe(1);
    expect(a.load()?.player.playerId).toBe(saved.player.playerId);
    const backup = a.exportBackup(saved);
    a.reset();
    expect(a.load()).toBeNull();
    const imported = a.importBackup(backup);
    expect(imported.player.playerId).toBe(saved.player.playerId);
    expect(() => a.importBackup('{"bad":1}')).toThrow();
    expect(() => a.importBackup('not json')).toThrow();
  });
  it('存檔失敗不覆蓋有效資料', () => {
    const store = new MemStore();
    const a = new LocalStorageAdapter('k', store as unknown as Storage);
    const saved = a.save(createInitialSave(cfg));
    const broken = { ...saved, robots: [] } as never;
    expect(() => a.save(broken)).toThrow();
    expect(a.load()?.player.playerId).toBe(saved.player.playerId);
  });
});

describe('M1-3 基地機庫編隊', () => {
  it('容量1不能新增，升級扣資源後可新增第二台', () => {
    let d = createInitialSave(cfg);
    expect(() => addRobot(cfg, d)).toThrow(/容量/);
    d = upgradeBase(cfg, d);
    expect(d.base.level).toBe(2);
    expect(d.base.testResource).toBe(cfg.initialTestResource - 100);
    d = addRobot(cfg, d);
    expect(d.robots).toHaveLength(2);
    expect(new Set(d.robots.map((r) => r.robotId)).size).toBe(2);
  });
  it('資源不足與達上限不能升級', () => {
    const d = createInitialSave(cfg);
    expect(() => upgradeBase(cfg, { ...d, base: { level: 1, testResource: 0 } })).toThrow(/不足/);
    const max = cfg.baseLevels[cfg.baseLevels.length - 1].level;
    expect(() => upgradeBase(cfg, { ...d, base: { level: max, testResource: 99999 } })).toThrow(/上限/);
  });
  it('編隊上限5、不能選未擁有、刪除檢查編隊', () => {
    let d = createInitialSave(cfg);
    expect(() => toggleTeam(cfg, d, 'not-owned')).toThrow(/未擁有/);
    expect(() => removeRobot(cfg, d, d.robots[0].robotId)).toThrow();
    d = upgradeBase(cfg, d); d = addRobot(cfg, d);
    expect(() => removeRobot(cfg, d, d.robots[0].robotId)).toThrow(/編隊/);
    d = toggleTeam(cfg, d, d.robots[0].robotId);
    d = removeRobot(cfg, d, d.robots[0].robotId);
    expect(d.robots).toHaveLength(1);
    const full = { ...d, team: ['a', 'b', 'c', 'd', 'e'] };
    expect(() => toggleTeam(cfg, full, d.robots[0].robotId)).toThrow(/最多/);
  });
});
