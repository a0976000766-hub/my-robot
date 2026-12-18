export interface PlayerAccount { playerId: string; playerName: string; createdAt: string; updatedAt: string; saveVersion: number; schemaVersion: number; }

/** M2：16 個裝備槽 + 第 17 肩掛武器槽（獨立 Slot ID，左右獨立）。 */
export type SlotId =
  | 'head' | 'torso' | 'armL' | 'armR' | 'legL' | 'legR' | 'backpack'
  | 'weaponL' | 'weaponR' | 'shield' | 'sensor' | 'core' | 'thruster'
  | 'armorPlate' | 'moduleA' | 'moduleB' | 'shoulderWeapon';

export type CorePart = 'head' | 'torso' | 'armL' | 'armR' | 'legL' | 'legR' | 'backpack';
export type Variant = 'A' | 'B' | 'C';
export type Rarity = 'common' | 'good' | 'rare' | 'epic' | 'legendary' | 'mythic';

export interface EquipmentItem {
  instanceId: string;
  defId: string;
  level: number;
  /** 史詩以上首次裝備綁定 robotId；未綁定為 null。 */
  boundRobotId: string | null;
  /** 史詩以上武器/護盾/肩掛有限彈藥/能量；其餘為 null（無限）。 */
  ammo: number | null;
}

export interface Robot {
  robotId: string; robotName: string; createdAt: string; updatedAt: string; ownerPlayerId: string;
  /** slotId -> instanceId（null = 空槽）。16+1 槽全保留。 */
  equipment: Record<SlotId, string | null>;
  /** 第 17 肩掛槽是否已解鎖（M2 為 LOCAL/MOCK 測試資源解鎖，非正式付費）。 */
  shoulderUnlocked: boolean;
}

export interface SaveData {
  player: PlayerAccount;
  base: { level: number; testResource: number };
  robots: Robot[];
  team: string[];
  selectedRobotId: string;
  /** 帳號共用背包。 */
  backpack: EquipmentItem[];
  /** 背包滿時的暫存區，裝備不遺失。 */
  overflow: EquipmentItem[];
}

export interface BaseLevel { level: number; hangarCapacity: number; upgradeCost: number; }

export interface EquipmentSettings {
  backpackCapacity: number;
  maxWeight: number;
  baseEnergy: number;
  unbindCost: number;
  shoulderUnlockCost: number;
  ammoCostPerUnit: number;
}

export interface GameConfig {
  baseLevels: BaseLevel[]; teamMax: number; initialTestResource: number; saveStorageKey: string;
  schemaVersion: number; defaultPlayerName: string; initialCapacity: number;
  cameraDistance: number; cameraHeight: number; defaultRobotName: string; newRobotNamePrefix: string;
  coreParts: string[]; equipment: EquipmentSettings;
}
