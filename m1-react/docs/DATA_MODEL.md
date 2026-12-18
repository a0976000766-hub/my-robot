# 資料模型

PlayerAccount：playerId（UUID，穩定）、playerName、createdAt、updatedAt、saveVersion、schemaVersion。
Robot：robotId（UUID）、robotName、createdAt、updatedAt、ownerPlayerId。改名不改 ID。
SaveData：player、base{level,testResource}、robots[]、team[]（robotId）、selectedRobotId。

## M2 裝備
Robot.equipment：16+1 SlotId -> instanceId|null；shoulderUnlocked 布林。
EquipmentItem：instanceId、defId、level、boundRobotId（史詩以上綁定）、ammo（史詩以上武器/護盾/肩掛）。
SaveData.backpack（所有裝備實例，容量計未裝備者）、overflow 暫存區。schemaVersion=2。
