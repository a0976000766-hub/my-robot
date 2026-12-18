export interface PlayerAccount { playerId: string; playerName: string; createdAt: string; updatedAt: string; saveVersion: number; schemaVersion: number; }
export interface Robot { robotId: string; robotName: string; createdAt: string; updatedAt: string; ownerPlayerId: string; }
export interface SaveData { player: PlayerAccount; base: { level: number; testResource: number }; robots: Robot[]; team: string[]; selectedRobotId: string; }
export interface BaseLevel { level: number; hangarCapacity: number; upgradeCost: number; }
export interface GameConfig { baseLevels: BaseLevel[]; teamMax: number; initialTestResource: number; saveStorageKey: string; schemaVersion: number; defaultPlayerName: string; initialCapacity: number; cameraDistance: number; cameraHeight: number; defaultRobotName: string; newRobotNamePrefix: string; coreParts: string[]; }
