import type { GameConfig, Robot, SaveData } from './types';
import { backpackUsed, defaultRobotEquipment, equippedInstanceIds, seedEquipment } from './equipment';

const now = () => new Date().toISOString();
export const newId = () => crypto.randomUUID();

export function createInitialSave(cfg: GameConfig): SaveData {
  const playerId = newId();
  const seed = seedEquipment(newId);
  const robot: Robot = {
    robotId: newId(), robotName: cfg.defaultRobotName, createdAt: now(), updatedAt: now(),
    ownerPlayerId: playerId, equipment: seed.equipped, shoulderUnlocked: false,
  };
  return {
    player: { playerId, playerName: cfg.defaultPlayerName, createdAt: now(), updatedAt: now(), saveVersion: 0, schemaVersion: cfg.schemaVersion },
    base: { level: cfg.baseLevels[0].level, testResource: cfg.initialTestResource },
    robots: [robot], team: [robot.robotId], selectedRobotId: robot.robotId,
    backpack: seed.items, overflow: [],
  };
}

export const capacityOf = (cfg: GameConfig, level: number) =>
  cfg.baseLevels.find((l) => l.level === level)?.hangarCapacity ?? cfg.initialCapacity;
export const nextLevel = (cfg: GameConfig, level: number) =>
  cfg.baseLevels.find((l) => l.level === level + 1) ?? null;

export function renamePlayer(d: SaveData, name: string): SaveData {
  if (!name.trim()) throw new Error('玩家名稱不可空白');
  return { ...d, player: { ...d.player, playerName: name.trim(), updatedAt: now() } };
}
export function renameRobot(d: SaveData, robotId: string, name: string): SaveData {
  if (!name.trim()) throw new Error('機器人名稱不可空白');
  return { ...d, robots: d.robots.map((r) => r.robotId === robotId ? { ...r, robotName: name.trim(), updatedAt: now() } : r) };
}

export function upgradeBase(cfg: GameConfig, d: SaveData): SaveData {
  const next = nextLevel(cfg, d.base.level);
  if (!next) throw new Error('基地已達設定檔上限，不能再升級');
  if (d.base.testResource < next.upgradeCost) throw new Error('測試資源不足，不能升級');
  return { ...d, base: { level: next.level, testResource: d.base.testResource - next.upgradeCost } };
}

export function addRobot(cfg: GameConfig, d: SaveData): SaveData {
  if (d.robots.length >= capacityOf(cfg, d.base.level)) throw new Error('機庫容量不足，先升級基地');
  const seed = defaultRobotEquipment(newId);
  const robot: Robot = {
    robotId: newId(), robotName: `${cfg.newRobotNamePrefix} ${d.robots.length + 1}`,
    createdAt: now(), updatedAt: now(), ownerPlayerId: d.player.playerId,
    equipment: seed.equipped, shoulderUnlocked: false,
  };
  return { ...d, robots: [...d.robots, robot], selectedRobotId: robot.robotId, backpack: [...d.backpack, ...seed.items] };
}

/** 刪除機器人：編隊檢查；已裝備物品回背包（滿則進暫存區不遺失），綁定清除。 */
export function removeRobot(cfg: GameConfig, d: SaveData, robotId: string): SaveData {
  if (d.robots.length <= 1) throw new Error('至少保留一台機器人');
  if (d.team.includes(robotId)) throw new Error('此機器人在編隊中，先移出編隊才能刪除');
  const target = d.robots.find((r) => r.robotId === robotId);
  if (!target) throw new Error('機器人不存在');
  const next: SaveData = JSON.parse(JSON.stringify(d));
  const returning = Object.values(target.equipment).filter((x): x is string => !!x);
  next.robots = next.robots.filter((r) => r.robotId !== robotId);
  for (const item of [...next.backpack, ...next.overflow]) {
    if (item.boundRobotId === robotId) item.boundRobotId = null;
  }
  // 背包容量不足以容納回歸裝備時，超出部分移入暫存區
  let used = backpackUsed(next);
  for (const id of returning) {
    if (used >= cfg.equipment.backpackCapacity) {
      const idx = next.backpack.findIndex((i) => i.instanceId === id);
      if (idx >= 0) next.overflow.push(next.backpack.splice(idx, 1)[0]);
    } else used++;
  }
  void equippedInstanceIds;
  next.selectedRobotId = next.selectedRobotId === robotId ? next.robots[0].robotId : next.selectedRobotId;
  return next;
}

export function toggleTeam(cfg: GameConfig, d: SaveData, robotId: string): SaveData {
  if (!d.robots.some((r) => r.robotId === robotId)) throw new Error('編隊不能選擇未擁有的機器人');
  if (d.team.includes(robotId)) return { ...d, team: d.team.filter((id) => id !== robotId) };
  if (d.team.length >= cfg.teamMax) throw new Error(`編隊最多 ${cfg.teamMax} 台`);
  return { ...d, team: [...d.team, robotId] };
}
