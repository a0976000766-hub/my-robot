# 資料模型
Player{id,name,diamonds,created_at,save_version}
Robot{id,player_id,name,frame_id,slots:{slot_id:equipment_instance_id},shoulder_unlocked:bool}
Slot定義16+1：slot_id,type,core_part,mount_point；七核心映射，第八擴充邏輯層，17肩掛獨立。
EquipmentDef{id,name,slot_type,rarity,level,base_stats,affix_pool,weight,energy,size,model_path}
EquipmentInstance{id,def_id,owner_player_id,bound_robot_id,locked,affixes[],durability,ammo}
Inventory{player_id,instance_ids[],capacity}
Mech{id,player_id,state:LOCKED|ASSEMBLING|ASSEMBLED|ACTIVE,modules{}}
Transaction{id,type,player_id,payload,status,created_at} 防重複冪等鍵。
Save{version,player,robots[],inventory,mech,updated_at,checksum}
規則：同裝備單一位置、綁定檢查、相容檢查、補給與本體分離。

M4 欄位（additive，舊存檔自動補齊）：materials{alloy,circuit,core_shard}、credits_local、inventory_capacity（30→60）、transactions[]+tx_seq（冪等鍵）、EquipmentInstance.level/affixes[{stat,value,locked}]。
M5 欄位：mock_dungeon_record{runs,wins,claimed_run_ids[]}（dungeon_run_id 防重複）。
M6 欄位：mech{state,mech_id,name,blueprint,assembly_stage,owned_modules[],modules{slot:module_id},record{battles,wins,losses},settled_battles[]}。
M7 欄位：mech_mock_record{runs,wins,claimed_run_ids[]}、leaderboard{season,boards{mech_dungeon/general_dungeon/mech_wins:[{player_id,name,mech_name,score,wins,runs,mock}]}}（MOCK 本地榜，正式版伺服器判定）。
