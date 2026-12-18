# 資料模型

PlayerAccount：playerId（UUID，穩定）、playerName、createdAt、updatedAt、saveVersion、schemaVersion。
Robot：robotId（UUID）、robotName、createdAt、updatedAt、ownerPlayerId。改名不改 ID。
SaveData：player、base{level,testResource}、robots[]、team[]（robotId）、selectedRobotId。
