import { describe, expect, it } from 'vitest';
import { FALLBACK_CONFIG } from '../src/config';
import { addRobot, createInitialSave, removeRobot, upgradeBase } from '../src/domain';
import {
  SLOT_IDS, backpackItems, backpackUsed, checkCompatibility, consumeAmmo, defOf, equipItem,
  findItem, loadoutSummary, replenishAmmo, unbindItem, unequipItem, unlockShoulder, variantMap,
} from '../src/equipment';
import { LocalStorageAdapter, migrateSave, validateSaveData } from '../src/storage';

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
const byDef = (d: ReturnType<typeof createInitialSave>, defId: string) =>
  backpackItems(d).find((i) => i.defId === defId)!;

describe('M2-1 16+1 槽與初始裝備', () => {
  it('17 槽齊全、A型七部位已裝備、B/C 在背包、存檔驗證通過', () => {
    const d = createInitialSave(cfg);
    expect(SLOT_IDS).toHaveLength(17);
    const r = d.robots[0];
    for (const slot of SLOT_IDS) expect(slot in r.equipment).toBe(true);
    expect(variantMap(d, r)).toEqual({ head: 'A', torso: 'A', armL: 'A', armR: 'A', legL: 'A', legR: 'A', backpack: 'A' });
    expect(backpackItems(d).filter((i) => i.defId.startsWith('core-b-'))).toHaveLength(7);
    expect(backpackItems(d).filter((i) => i.defId.startsWith('core-c-'))).toHaveLength(7);
    expect(validateSaveData(d)).toBe(true);
    expect(d.player.schemaVersion).toBe(2);
  });
});

describe('M2-2 七部位外觀同步 A/B/C 混搭', () => {
  it('換 B 型頭 + C 型背包，variantMap 同步、原 A 型回背包', () => {
    let d = createInitialSave(cfg);
    const rid = d.robots[0].robotId;
    d = equipItem(cfg, d, rid, byDef(d, 'core-b-head').instanceId);
    d = equipItem(cfg, d, rid, byDef(d, 'core-c-backpack').instanceId);
    const v = variantMap(d, d.robots[0]);
    expect(v.head).toBe('B');
    expect(v.backpack).toBe('C');
    expect(v.torso).toBe('A');
    expect(backpackItems(d).some((i) => i.defId === 'core-a-head')).toBe(true);
    expect(validateSaveData(d)).toBe(true);
  });
  it('左右臂獨立 Slot ID', () => {
    let d = createInitialSave(cfg);
    const rid = d.robots[0].robotId;
    d = equipItem(cfg, d, rid, byDef(d, 'core-b-armL').instanceId);
    const v = variantMap(d, d.robots[0]);
    expect(v.armL).toBe('B');
    expect(v.armR).toBe('A');
  });
});

describe('M2-3 背包共用與容量', () => {
  it('背包容量只計未裝備、卸下受容量限制、同一實例不可重複裝備', () => {
    let d = createInitialSave(cfg);
    const rid = d.robots[0].robotId;
    expect(backpackUsed(d)).toBeLessThanOrEqual(cfg.equipment.backpackCapacity);
    const rifle = byDef(d, 'rifle-r');
    d = equipItem(cfg, d, rid, rifle.instanceId);
    expect(() => equipItem(cfg, d, rid, rifle.instanceId)).toThrow(/已被裝備/);
    const tiny = { ...cfg, equipment: { ...cfg.equipment, backpackCapacity: backpackUsed(d) } };
    expect(() => unequipItem(tiny, d, rid, 'weaponR')).toThrow(/背包已滿/);
    d = unequipItem(cfg, d, rid, 'weaponR');
    expect(backpackItems(d).some((i) => i.instanceId === rifle.instanceId)).toBe(true);
  });
  it('刪除機器人裝備回背包不遺失', () => {
    let d = createInitialSave(cfg);
    d = upgradeBase(cfg, d);
    d = addRobot(cfg, d);
    const second = d.robots[1];
    d = { ...d, team: [d.robots[0].robotId] };
    const before = d.backpack.length;
    d = removeRobot(cfg, d, second.robotId);
    expect(d.robots).toHaveLength(1);
    expect(d.backpack.length + d.overflow.length).toBe(before);
    expect(validateSaveData(d)).toBe(true);
  });
});

describe('M2-4 相容性檢查', () => {
  it('L 型尺寸不相容、重量/能量超限被擋', () => {
    const d = createInitialSave(cfg);
    const r = d.robots[0];
    expect(checkCompatibility(cfg, d, r, byDef(d, 'railgun-r'))).toMatch(/尺寸/);
    const heavy = { ...cfg, equipment: { ...cfg.equipment, maxWeight: 10 } };
    expect(checkCompatibility(heavy, d, r, byDef(d, 'shield-rare'))).toMatch(/重量/);
    const lowEnergy = { ...cfg, equipment: { ...cfg.equipment, baseEnergy: 0 } };
    // A型軀幹供應30、七部位耗28；再加能量護盾15必超
    expect(checkCompatibility(lowEnergy, d, r, byDef(d, 'shield-epic'))).toMatch(/能量/);
    expect(checkCompatibility(cfg, d, r, byDef(d, 'rifle-r'))).toBeNull();
  });
  it('裝備後總能力正確加總', () => {
    let d = createInitialSave(cfg);
    const rid = d.robots[0].robotId;
    const before = loadoutSummary(cfg, d, d.robots[0]);
    d = equipItem(cfg, d, rid, byDef(d, 'rifle-r').instanceId);
    const after = loadoutSummary(cfg, d, d.robots[0]);
    expect(after.stats.atk).toBe(before.stats.atk + defOf('rifle-r').stats.atk);
    expect(after.weight).toBe(before.weight + defOf('rifle-r').weight);
  });
});

describe('M2-5 綁定與解綁', () => {
  it('史詩首次裝備綁定、綁定他人不可裝、解綁扣資源', () => {
    let d = createInitialSave(cfg);
    d = upgradeBase(cfg, d);
    d = addRobot(cfg, d);
    const [r1, r2] = d.robots;
    const rifle = byDef(d, 'rifle-r');
    d = equipItem(cfg, d, r1.robotId, rifle.instanceId);
    expect(findItem(d, rifle.instanceId)!.boundRobotId).toBe(r1.robotId);
    d = unequipItem(cfg, d, r1.robotId, 'weaponR');
    expect(() => equipItem(cfg, d, r2.robotId, rifle.instanceId)).toThrow(/綁定/);
    const resBefore = d.base.testResource;
    d = unbindItem(cfg, d, rifle.instanceId);
    expect(findItem(d, rifle.instanceId)!.boundRobotId).toBeNull();
    expect(d.base.testResource).toBe(resBefore - cfg.equipment.unbindCost);
    d = equipItem(cfg, d, r2.robotId, rifle.instanceId);
    expect(findItem(d, rifle.instanceId)!.boundRobotId).toBe(r2.robotId);
  });
  it('稀有以下不綁定', () => {
    let d = createInitialSave(cfg);
    const rid = d.robots[0].robotId;
    const saber = byDef(d, 'saber-l');
    d = equipItem(cfg, d, rid, saber.instanceId);
    expect(findItem(d, saber.instanceId)!.boundRobotId).toBeNull();
  });
});

describe('M2-6 彈藥與補給', () => {
  it('史詩武器有限彈藥、消耗不消失、部分補給扣資源', () => {
    let d = createInitialSave(cfg);
    const rifle = byDef(d, 'rifle-r');
    expect(rifle.ammo).toBe(defOf('rifle-r').ammoMax);
    d = consumeAmmo(d, rifle.instanceId, 30);
    expect(findItem(d, rifle.instanceId)!.ammo).toBe(0);
    expect(findItem(d, rifle.instanceId)).toBeTruthy(); // 本體不消失
    expect(() => consumeAmmo(d, rifle.instanceId, 1)).toThrow(/彈藥不足/);
    const resBefore = d.base.testResource;
    d = replenishAmmo(cfg, d, rifle.instanceId, 10);
    expect(findItem(d, rifle.instanceId)!.ammo).toBe(10);
    expect(d.base.testResource).toBe(resBefore - 10 * cfg.equipment.ammoCostPerUnit);
    expect(() => replenishAmmo(cfg, d, byDef(d, 'saber-l').instanceId, 10)).toThrow(/無彈藥/);
  });
});

describe('M2-7 第17肩掛槽', () => {
  it('未解鎖不可裝、解鎖扣資源且每台一次、解鎖後可裝', () => {
    let d = createInitialSave(cfg);
    const rid = d.robots[0].robotId;
    const missile = byDef(d, 'shoulder-missile');
    expect(() => equipItem(cfg, d, rid, missile.instanceId)).toThrow(/肩掛/);
    const resBefore = d.base.testResource;
    d = unlockShoulder(cfg, d, rid);
    expect(d.base.testResource).toBe(resBefore - cfg.equipment.shoulderUnlockCost);
    expect(() => unlockShoulder(cfg, d, rid)).toThrow(/已解鎖/);
    d = equipItem(cfg, d, rid, missile.instanceId);
    expect(d.robots[0].equipment.shoulderWeapon).toBe(missile.instanceId);
  });
});

describe('M2-8 存檔遷移 v1→v2', () => {
  const v1 = () => {
    const d = createInitialSave(cfg);
    return {
      player: { ...d.player, schemaVersion: 1 },
      base: { level: 2, testResource: 200 },
      robots: d.robots.map((r) => ({
        robotId: r.robotId, robotName: '舊存檔機', createdAt: r.createdAt,
        updatedAt: r.updatedAt, ownerPlayerId: d.player.playerId,
      })),
      team: d.team, selectedRobotId: d.selectedRobotId,
    };
  };
  it('遷移保留玩家/基地/機器人並補發裝備', () => {
    const old = v1();
    const migrated = migrateSave(old)!;
    expect(migrated).toBeTruthy();
    expect(migrated.player.playerId).toBe(old.player.playerId);
    expect(migrated.player.schemaVersion).toBe(2);
    expect(migrated.base).toEqual({ level: 2, testResource: 200 });
    expect(migrated.robots[0].robotName).toBe('舊存檔機');
    expect(variantMap(migrated, migrated.robots[0]).head).toBe('A');
    expect(validateSaveData(migrated)).toBe(true);
  });
  it('adapter load 自動遷移、匯入 v1 備份遷移、壞備份拒絕', () => {
    const store = new MemStore();
    const a = new LocalStorageAdapter('k', store as unknown as Storage);
    store.setItem('k', JSON.stringify(v1()));
    const loaded = a.load()!;
    expect(loaded.player.schemaVersion).toBe(2);
    const saved = a.save(loaded);
    expect(a.load()?.player.playerId).toBe(saved.player.playerId);
    const imported = a.importBackup(JSON.stringify(v1()));
    expect(imported.player.schemaVersion).toBe(2);
    expect(() => a.importBackup('{"bad":1}')).toThrow();
  });
  it('重複裝備同一實例的存檔驗證失敗', () => {
    const d = createInitialSave(cfg);
    const broken = JSON.parse(JSON.stringify(d));
    broken.robots[0].equipment.weaponR = broken.robots[0].equipment.head;
    expect(validateSaveData(broken)).toBe(false);
  });
});
