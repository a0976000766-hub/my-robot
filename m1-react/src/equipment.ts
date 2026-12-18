import type { CorePart, EquipmentItem, GameConfig, Rarity, Robot, SaveData, SlotId, Variant } from './types';

/**
 * M2 裝備系統：16 槽 + 第 17 肩掛槽。
 * 七個物理核心部位（head/torso/armL/armR/legL/legR/backpack）有 A/B/C 外觀；
 * 其餘槽位為掛載於核心部位的邏輯槽（第 8 核心擴充為邏輯管理層）。
 * 數值設定（容量/重量/能量/費用）由 public/configs/equipment.json 提供。
 */

export const SLOT_DEFS: { id: SlotId; label: string; mount: string }[] = [
  { id: 'head', label: '頭部', mount: 'head' },
  { id: 'torso', label: '軀幹', mount: 'torso' },
  { id: 'armL', label: '左臂', mount: 'armL' },
  { id: 'armR', label: '右臂', mount: 'armR' },
  { id: 'legL', label: '左腿', mount: 'legL' },
  { id: 'legR', label: '右腿', mount: 'legR' },
  { id: 'backpack', label: '背包', mount: 'backpack' },
  { id: 'weaponL', label: '左手武器', mount: 'armL' },
  { id: 'weaponR', label: '右手武器', mount: 'armR' },
  { id: 'shield', label: '護盾', mount: 'armL' },
  { id: 'sensor', label: '感測器', mount: 'head' },
  { id: 'core', label: '動力核心', mount: 'torso' },
  { id: 'thruster', label: '推進器', mount: 'backpack' },
  { id: 'armorPlate', label: '附加裝甲', mount: 'torso' },
  { id: 'moduleA', label: '擴充模組A', mount: 'backpack' },
  { id: 'moduleB', label: '擴充模組B', mount: 'backpack' },
  { id: 'shoulderWeapon', label: '肩掛武器（第17槽）', mount: 'shoulder' },
];
export const SLOT_IDS = SLOT_DEFS.map((s) => s.id);
export const CORE_PARTS: CorePart[] = ['head', 'torso', 'armL', 'armR', 'legL', 'legR', 'backpack'];

export const RARITY_LABEL: Record<Rarity, string> = {
  common: '普通', good: '優良', rare: '稀有', epic: '史詩', legendary: '傳說', mythic: '神話',
};
export const RARITY_RANK: Record<Rarity, number> = { common: 0, good: 1, rare: 2, epic: 3, legendary: 4, mythic: 5 };
/** 史詩以上：首次裝備綁定 + 武器/護盾/肩掛有限彈藥。 */
export const isEpicPlus = (r: Rarity) => RARITY_RANK[r] >= RARITY_RANK.epic;

export interface Stats { atk: number; def: number; hp: number; spd: number; }
export interface EquipmentDef {
  defId: string; name: string; slot: SlotId; rarity: Rarity;
  stats: Stats; weight: number; energyUse: number; energySupply: number;
  size: 'S' | 'M' | 'L';
  /** 核心部位外觀型號（A/B/C），非核心為 undefined。 */
  variant?: Variant;
  /** 3D 武器外觀（weapon_a 光束步槍 / weapon_b 磁軌炮）。 */
  visual?: 'weapon_a' | 'weapon_b';
  /** 史詩以上武器/護盾/肩掛的彈藥/能量上限。 */
  ammoMax?: number;
}

const coreSet = (variant: Variant, name: string, s: Stats, w: number): EquipmentDef[] =>
  CORE_PARTS.map((part) => ({
    defId: `core-${variant.toLowerCase()}-${part}`,
    name: `${name}${SLOT_DEFS.find((x) => x.id === part)!.label}`,
    slot: part, rarity: 'rare' as Rarity,
    stats: { atk: Math.round(s.atk / 7), def: Math.round(s.def / 7), hp: Math.round(s.hp / 7), spd: Math.round(s.spd / 7) },
    weight: w, energyUse: 4, energySupply: part === 'torso' ? 30 : 0, size: 'M' as const, variant,
  }));

export const CATALOG: EquipmentDef[] = [
  ...coreSet('A', 'A型・均衡', { atk: 70, def: 70, hp: 700, spd: 70 }, 9),
  ...coreSet('B', 'B型・重裝突擊', { atk: 63, def: 105, hp: 980, spd: 42 }, 12),
  ...coreSet('C', 'C型・高速', { atk: 98, def: 56, hp: 630, spd: 105 }, 8),
  { defId: 'saber-l', name: '光束軍刀', slot: 'weaponL', rarity: 'rare', stats: { atk: 45, def: 0, hp: 0, spd: 5 }, weight: 6, energyUse: 8, energySupply: 0, size: 'M' },
  { defId: 'rifle-r', name: '光束步槍', slot: 'weaponR', rarity: 'epic', stats: { atk: 80, def: 0, hp: 0, spd: 0 }, weight: 10, energyUse: 12, energySupply: 0, size: 'M', visual: 'weapon_a', ammoMax: 30 },
  { defId: 'railgun-r', name: '重型磁軌炮', slot: 'weaponR', rarity: 'legendary', stats: { atk: 150, def: 0, hp: 0, spd: -10 }, weight: 55, energyUse: 25, energySupply: 0, size: 'L', visual: 'weapon_b', ammoMax: 12 },
  { defId: 'shield-rare', name: '合金盾', slot: 'shield', rarity: 'rare', stats: { atk: 0, def: 40, hp: 150, spd: -3 }, weight: 12, energyUse: 2, energySupply: 0, size: 'M' },
  { defId: 'shield-epic', name: '能量護盾', slot: 'shield', rarity: 'epic', stats: { atk: 0, def: 70, hp: 250, spd: 0 }, weight: 8, energyUse: 15, energySupply: 0, size: 'M', ammoMax: 20 },
  { defId: 'sensor-rare', name: '戰術感測器', slot: 'sensor', rarity: 'rare', stats: { atk: 10, def: 5, hp: 0, spd: 8 }, weight: 2, energyUse: 5, energySupply: 0, size: 'S' },
  { defId: 'core-rare', name: '核融合核心', slot: 'core', rarity: 'rare', stats: { atk: 5, def: 5, hp: 100, spd: 5 }, weight: 6, energyUse: 0, energySupply: 40, size: 'M' },
  { defId: 'core-epic', name: '反物質核心', slot: 'core', rarity: 'epic', stats: { atk: 15, def: 10, hp: 200, spd: 10 }, weight: 6, energyUse: 0, energySupply: 70, size: 'M' },
  { defId: 'thruster-rare', name: '離子推進器', slot: 'thruster', rarity: 'rare', stats: { atk: 0, def: 0, hp: 0, spd: 25 }, weight: 7, energyUse: 10, energySupply: 0, size: 'M' },
  { defId: 'plate-rare', name: '反應裝甲板', slot: 'armorPlate', rarity: 'rare', stats: { atk: 0, def: 35, hp: 200, spd: -5 }, weight: 14, energyUse: 0, energySupply: 0, size: 'M' },
  { defId: 'module-atk', name: '火控模組', slot: 'moduleA', rarity: 'good', stats: { atk: 20, def: 0, hp: 0, spd: 0 }, weight: 3, energyUse: 6, energySupply: 0, size: 'S' },
  { defId: 'module-def', name: '防禦模組', slot: 'moduleB', rarity: 'good', stats: { atk: 0, def: 20, hp: 100, spd: 0 }, weight: 3, energyUse: 6, energySupply: 0, size: 'S' },
  { defId: 'shoulder-missile', name: '肩掛飛彈莢艙', slot: 'shoulderWeapon', rarity: 'epic', stats: { atk: 90, def: 0, hp: 0, spd: -5 }, weight: 16, energyUse: 10, energySupply: 0, size: 'M', visual: 'weapon_b', ammoMax: 18 },
  { defId: 'shoulder-cannon', name: '肩掛光束炮', slot: 'shoulderWeapon', rarity: 'legendary', stats: { atk: 130, def: 0, hp: 0, spd: -8 }, weight: 20, energyUse: 20, energySupply: 0, size: 'M', visual: 'weapon_a', ammoMax: 10 },
];
export const defOf = (defId: string): EquipmentDef => {
  const d = CATALOG.find((x) => x.defId === defId);
  if (!d) throw new Error(`未知裝備定義 ${defId}`);
  return d;
};

export const emptyEquipment = (): Record<SlotId, string | null> =>
  Object.fromEntries(SLOT_IDS.map((id) => [id, null])) as Record<SlotId, string | null>;

export function makeItem(defId: string, newId: () => string): EquipmentItem {
  const def = defOf(defId);
  return { instanceId: newId(), defId, level: 1, boundRobotId: null, ammo: def.ammoMax ?? null };
}

/** 初始發放：A 型七部位（裝備中）+ B/C 型七部位與常用裝備進背包。 */
export function seedEquipment(newId: () => string): { equipped: Record<SlotId, string | null>; items: EquipmentItem[]; backpack: EquipmentItem[] } {
  const equipped = emptyEquipment();
  const items: EquipmentItem[] = [];
  for (const part of CORE_PARTS) {
    const item = makeItem(`core-a-${part}`, newId);
    equipped[part] = item.instanceId;
    items.push(item);
  }
  const backpackDefs = [
    ...CORE_PARTS.map((p) => `core-b-${p}`),
    ...CORE_PARTS.map((p) => `core-c-${p}`),
    'saber-l', 'rifle-r', 'railgun-r', 'shield-rare', 'shield-epic', 'sensor-rare',
    'core-rare', 'thruster-rare', 'plate-rare', 'module-atk', 'module-def', 'shoulder-missile',
  ];
  const backpack = backpackDefs.map((d) => makeItem(d, newId));
  return { equipped, items: [...items, ...backpack], backpack };
}

/** 新機器人預設 A 型七部位。 */
export function defaultRobotEquipment(newId: () => string): { equipped: Record<SlotId, string | null>; items: EquipmentItem[] } {
  const equipped = emptyEquipment();
  const items: EquipmentItem[] = [];
  for (const part of CORE_PARTS) {
    const item = makeItem(`core-a-${part}`, newId);
    equipped[part] = item.instanceId;
    items.push(item);
  }
  return { equipped, items };
}

export const allItems = (d: SaveData): EquipmentItem[] => {
  const equippedIds = new Set(d.robots.flatMap((r) => Object.values(r.equipment).filter(Boolean)));
  // 已裝備實例保存在 backpack/overflow 之外的 equippedItems 區不可行；
  // 本設計：所有實例都存在 backpack 陣列中，equipped 以 instanceId 引用，
  // 背包容量只計未裝備者。overflow 為背包滿時的未裝備暫存。
  void equippedIds;
  return [...d.backpack, ...d.overflow];
};
export const findItem = (d: SaveData, instanceId: string) => allItems(d).find((i) => i.instanceId === instanceId);
export const equippedInstanceIds = (d: SaveData) =>
  new Set(d.robots.flatMap((r) => Object.values(r.equipment).filter((x): x is string => !!x)));
/** 背包實際佔用 = 未被任何機器人裝備的實例數。 */
export const backpackUsed = (d: SaveData) => {
  const eq = equippedInstanceIds(d);
  return d.backpack.filter((i) => !eq.has(i.instanceId)).length;
};
export const backpackItems = (d: SaveData) => {
  const eq = equippedInstanceIds(d);
  return d.backpack.filter((i) => !eq.has(i.instanceId));
};

export interface LoadoutSummary { stats: Stats; weight: number; energyUse: number; energySupply: number; }
export function loadoutSummary(cfg: GameConfig, d: SaveData, robot: Robot, override?: { slot: SlotId; item: EquipmentItem | null }): LoadoutSummary {
  const stats: Stats = { atk: 0, def: 0, hp: 0, spd: 0 };
  let weight = 0, energyUse = 0, energySupply = cfg.equipment.baseEnergy;
  for (const slot of SLOT_IDS) {
    const item = override && override.slot === slot
      ? override.item
      : (robot.equipment[slot] ? findItem(d, robot.equipment[slot]!) : undefined);
    if (!item) continue;
    const def = defOf(item.defId);
    stats.atk += def.stats.atk; stats.def += def.stats.def; stats.hp += def.stats.hp; stats.spd += def.stats.spd;
    weight += def.weight; energyUse += def.energyUse; energySupply += def.energySupply;
  }
  return { stats, weight, energyUse, energySupply };
}

/** 相容性檢查：槽位/綁定/肩掛解鎖/尺寸/重量/能量。回傳錯誤訊息或 null。 */
export function checkCompatibility(cfg: GameConfig, d: SaveData, robot: Robot, item: EquipmentItem): string | null {
  const def = defOf(item.defId);
  if (def.slot === 'shoulderWeapon' && !robot.shoulderUnlocked)
    return '第17肩掛槽尚未解鎖（LOCAL/MOCK 測試資源解鎖）';
  if (item.boundRobotId && item.boundRobotId !== robot.robotId)
    return '此裝備已綁定其他機器人，先解綁才能裝備';
  if (def.size === 'L' && def.slot !== 'backpack')
    return `尺寸不相容：${def.name} 為 L 型，一般機器人（M 型）無法掛載`;
  const s = loadoutSummary(cfg, d, robot, { slot: def.slot, item });
  if (s.weight > cfg.equipment.maxWeight)
    return `重量超限：${s.weight}／${cfg.equipment.maxWeight}`;
  if (s.energyUse > s.energySupply)
    return `能量不足：需 ${s.energyUse}，供應 ${s.energySupply}（換動力核心可提升）`;
  return null;
}

const clone = (d: SaveData): SaveData => JSON.parse(JSON.stringify(d)) as SaveData;

/** 從背包/暫存區裝備到指定機器人（槽位由裝備定義決定）；原裝備自動回背包。史詩以上首次裝備綁定。 */
export function equipItem(cfg: GameConfig, d: SaveData, robotId: string, instanceId: string): SaveData {
  const next = clone(d);
  const robot = next.robots.find((r) => r.robotId === robotId);
  if (!robot) throw new Error('機器人不存在');
  const item = findItem(next, instanceId);
  if (!item) throw new Error('裝備不存在');
  if (equippedInstanceIds(next).has(instanceId)) throw new Error('此裝備已被裝備，先卸下');
  const def = defOf(item.defId);
  const err = checkCompatibility(cfg, next, robot, item);
  if (err) throw new Error(err);
  // 暫存區物品裝備後移入主清單
  next.overflow = next.overflow.filter((i) => i.instanceId !== instanceId);
  if (!next.backpack.some((i) => i.instanceId === instanceId)) next.backpack.push(item);
  robot.equipment[def.slot] = instanceId;
  if (isEpicPlus(def.rarity) && !item.boundRobotId) item.boundRobotId = robotId;
  robot.updatedAt = new Date().toISOString();
  return next;
}

export function unequipItem(cfg: GameConfig, d: SaveData, robotId: string, slot: SlotId): SaveData {
  const next = clone(d);
  const robot = next.robots.find((r) => r.robotId === robotId);
  if (!robot) throw new Error('機器人不存在');
  if (!robot.equipment[slot]) throw new Error('此槽位是空的');
  if (backpackUsed(next) >= cfg.equipment.backpackCapacity)
    throw new Error('背包已滿，無法卸下（先整理背包）');
  robot.equipment[slot] = null;
  robot.updatedAt = new Date().toISOString();
  return next;
}

/** 解鎖第 17 肩掛槽（每台一次，LOCAL/MOCK 測試資源，非正式付費）。 */
export function unlockShoulder(cfg: GameConfig, d: SaveData, robotId: string): SaveData {
  const next = clone(d);
  const robot = next.robots.find((r) => r.robotId === robotId);
  if (!robot) throw new Error('機器人不存在');
  if (robot.shoulderUnlocked) throw new Error('此機器人肩掛槽已解鎖');
  if (next.base.testResource < cfg.equipment.shoulderUnlockCost) throw new Error('測試資源不足，無法解鎖肩掛槽');
  next.base.testResource -= cfg.equipment.shoulderUnlockCost;
  robot.shoulderUnlocked = true;
  return next;
}

/** 解綁（背包中、已綁定者），消耗測試資源（LOCAL/MOCK，非正式鑽石）。 */
export function unbindItem(cfg: GameConfig, d: SaveData, instanceId: string): SaveData {
  const next = clone(d);
  const item = findItem(next, instanceId);
  if (!item) throw new Error('裝備不存在');
  if (!item.boundRobotId) throw new Error('此裝備未綁定');
  if (equippedInstanceIds(next).has(instanceId)) throw new Error('先卸下裝備才能解綁');
  if (next.base.testResource < cfg.equipment.unbindCost) throw new Error('測試資源不足，無法解綁');
  next.base.testResource -= cfg.equipment.unbindCost;
  item.boundRobotId = null;
  return next;
}

/** LOCAL 測試消耗彈藥（戰鬥 M3 才正式消耗）；裝備本體永不因彈藥歸零消失。 */
export function consumeAmmo(d: SaveData, instanceId: string, amount = 1): SaveData {
  const next = clone(d);
  const item = findItem(next, instanceId);
  if (!item) throw new Error('裝備不存在');
  if (item.ammo === null) throw new Error('此裝備無彈藥限制');
  if (item.ammo < amount) throw new Error('彈藥不足，請補給');
  item.ammo -= amount;
  return next;
}

/** 部分補給：依實際補充量扣測試資源，不會錯誤歸零。 */
export function replenishAmmo(cfg: GameConfig, d: SaveData, instanceId: string, amount: number): SaveData {
  const next = clone(d);
  const item = findItem(next, instanceId);
  if (!item) throw new Error('裝備不存在');
  const def = defOf(item.defId);
  if (item.ammo === null || !def.ammoMax) throw new Error('此裝備無彈藥限制，不需補給');
  const add = Math.min(amount, def.ammoMax - item.ammo);
  if (add <= 0) throw new Error('彈藥已滿');
  const cost = add * cfg.equipment.ammoCostPerUnit;
  if (next.base.testResource < cost) throw new Error(`測試資源不足，補給 ${add} 發需 ${cost}`);
  next.base.testResource -= cost;
  item.ammo += add;
  return next;
}

/** 七部位目前外觀型號（由已裝備核心部位決定；空槽顯示 A 型白模基準）。 */
export function variantMap(d: SaveData, robot: Robot): Record<CorePart, Variant> {
  const map = {} as Record<CorePart, Variant>;
  for (const part of CORE_PARTS) {
    const id = robot.equipment[part];
    const item = id ? findItem(d, id) : undefined;
    map[part] = (item && defOf(item.defId).variant) || 'A';
  }
  return map;
}
export function weaponVisual(d: SaveData, robot: Robot, slot: 'weaponR' | 'shoulderWeapon'): 'weapon_a' | 'weapon_b' | null {
  const id = robot.equipment[slot];
  const item = id ? findItem(d, id) : undefined;
  return (item && defOf(item.defId).visual) || null;
}
