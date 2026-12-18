import type { GameConfig, Robot, SaveData } from './types';

const now = () => new Date().toISOString();
export const newId = () => crypto.randomUUID();

export function createInitialSave(cfg: GameConfig): SaveData {
  const playerId = newId();
  const robot: Robot = { robotId: newId(), robotName: cfg.defaultRobotName, createdAt: now(), updatedAt: now(), ownerPlayerId: playerId };
  return {
    player: { playerId, playerName: cfg.defaultPlayerName, createdAt: now(), updatedAt: now(), saveVersion: 0, schemaVersion: cfg.schemaVersion },
    base: { level: cfg.baseLevels[0].level, testResource: cfg.initialTestResource },
    robots: [robot], team: [robot.robotId], selectedRobotId: robot.robotId,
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
  const robot: Robot = {
    robotId: newId(), robotName: `${cfg.newRobotNamePrefix} ${d.robots.length + 1}`,
    createdAt: now(), updatedAt: now(), ownerPlayerId: d.player.playerId,
  };
  return { ...d, robots: [...d.robots, robot], selectedRobotId: robot.robotId };
}

export function removeRobot(d: SaveData, robotId: string): SaveData {
  if (d.robots.length <= 1) throw new Error('至少保留一台機器人');
  if (d.team.includes(robotId)) throw new Error('此機器人在編隊中，先移出編隊才能刪除');
  const robots = d.robots.filter((r) => r.robotId !== robotId);
  return { ...d, robots, selectedRobotId: d.selectedRobotId === robotId ? robots[0].robotId : d.selectedRobotId };
}

export function toggleTeam(cfg: GameConfig, d: SaveData, robotId: string): SaveData {
  if (!d.robots.some((r) => r.robotId === robotId)) throw new Error('編隊不能選擇未擁有的機器人');
  if (d.team.includes(robotId)) return { ...d, team: d.team.filter((id) => id !== robotId) };
  if (d.team.length >= cfg.teamMax) throw new Error(`編隊最多 ${cfg.teamMax} 台`);
  return { ...d, team: [...d.team, robotId] };
}
