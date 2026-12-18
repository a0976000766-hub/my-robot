import { useEffect, useMemo, useRef, useState } from 'react';
import { loadConfig } from './config';
import { LocalStorageAdapter } from './storage';
import { addRobot, capacityOf, createInitialSave, nextLevel, removeRobot, renamePlayer, renameRobot, toggleTeam, upgradeBase } from './domain';
import {
  RARITY_LABEL, SLOT_DEFS, backpackItems, backpackUsed, checkCompatibility, consumeAmmo, defOf,
  equipItem, findItem, isEpicPlus, loadoutSummary, replenishAmmo, unbindItem, unequipItem,
  unlockShoulder, variantMap, weaponVisual,
} from './equipment';
import type { GameConfig, SaveData, SlotId } from './types';
import ThreeScene from './ThreeScene';

const TABS = ['基地總覽', '機庫展示', '裝備系統', '背包', '機器人清單', '玩家資料', '基地升級', '編隊管理'] as const;
const PENDING = ['戰鬥', '多人副本', '巨型機甲', '巨型機甲副本', '正式儲值', '正式鑽石交易', '正式雲端存檔'];

export default function App() {
  const [cfg, setCfg] = useState<GameConfig | null>(null);
  const [warnings, setWarnings] = useState<string[]>([]);
  const [data, setData] = useState<SaveData | null>(null);
  const [tab, setTab] = useState<(typeof TABS)[number]>('機庫展示');
  const [msg, setMsg] = useState('');
  const adapterRef = useRef<LocalStorageAdapter | null>(null);

  useEffect(() => {
    loadConfig().then(({ config, warnings: w }) => {
      setCfg(config); setWarnings(w);
      const adapter = new LocalStorageAdapter(config.saveStorageKey);
      adapterRef.current = adapter;
      const existing = adapter.load();
      // v1 存檔已在 load() 遷移為 v2，存回以持久化遷移結果
      setData(adapter.save(existing ?? createInitialSave(config)));
    });
  }, []);

  const apply = (fn: (d: SaveData) => SaveData, okMsg = '已存檔') => {
    if (!data || !adapterRef.current) return;
    try { setData(adapterRef.current.save(fn(data))); setMsg(okMsg); }
    catch (e) { setMsg((e as Error).message); }
  };

  const selected = useMemo(() => data?.robots.find((r) => r.robotId === data.selectedRobotId), [data]);
  if (!cfg || !data || !selected) return <main className="wrap"><p>載入中…</p></main>;
  const capacity = capacityOf(cfg, data.base.level);
  const next = nextLevel(cfg, data.base.level);
  const summary = loadoutSummary(cfg, data, selected);
  const variants = variantMap(data, selected);
  const bag = backpackItems(data);
  const itemLabel = (instanceId: string) => {
    const item = findItem(data, instanceId)!;
    const def = defOf(item.defId);
    return `${def.name}（${RARITY_LABEL[def.rarity]} Lv.${item.level}）`;
  };

  return (
    <main className="wrap">
      <header>
        <h1>我的機器人 My Robot</h1>
        <p className="sub">M2 裝備系統 · {data.player.playerName} · 基地 Lv.{data.base.level} · 測試資源（LOCAL／MOCK）{data.base.testResource}</p>
        {warnings.map((w) => <p key={w} className="warn">⚠ {w}</p>)}
      </header>
      <nav className="tabs">
        {TABS.map((t) => <button key={t} className={t === tab ? 'on' : ''} onClick={() => setTab(t)}>{t}</button>)}
      </nav>
      {msg && <p className="msg" role="status">{msg}</p>}

      {tab === '基地總覽' && (
        <section className="card">
          <h2>基地總覽</h2>
          <p>基地等級 Lv.{data.base.level}／上限 Lv.{cfg.baseLevels[cfg.baseLevels.length - 1].level}</p>
          <p>機庫容量 {data.robots.length}／{capacity} 台 · 編隊 {data.team.length}／{cfg.teamMax} 台</p>
          <p>背包 {backpackUsed(data)}／{cfg.equipment.backpackCapacity}（暫存區 {data.overflow.length}）</p>
          <p>測試資源（LOCAL／MOCK，非正式鑽石）：{data.base.testResource}</p>
        </section>
      )}

      {tab === '機庫展示' && (
        <section className="card">
          <h2>機庫展示 — {selected.robotName}</h2>
          <ThreeScene
            cameraDistance={cfg.cameraDistance} cameraHeight={cfg.cameraHeight}
            variants={variants}
            weaponR={weaponVisual(data, selected, 'weaponR')}
            shoulder={weaponVisual(data, selected, 'shoulderWeapon')}
          />
          <p className="sub">
            七部位外觀同步：頭{variants.head} 軀{variants.torso} 左臂{variants.armL} 右臂{variants.armR}
            {' '}左腿{variants.legL} 右腿{variants.legR} 背包{variants.backpack}
            （C 型為 Tripo 免費非商用測試模型）· 單指/拖曳旋轉 · 雙指/滾輪縮放
          </p>
          <p>攻 {summary.stats.atk} · 防 {summary.stats.def} · HP {summary.stats.hp} · 速 {summary.stats.spd}
            {' '}· 重量 {summary.weight}／{cfg.equipment.maxWeight}
            {' '}· 能量 {summary.energyUse}／{summary.energySupply}</p>
          <div className="row">
            {data.robots.map((r) => (
              <button key={r.robotId} className={r.robotId === selected.robotId ? 'on' : ''}
                onClick={() => apply((d) => ({ ...d, selectedRobotId: r.robotId }))}>{r.robotName}</button>
            ))}
          </div>
        </section>
      )}

      {tab === '裝備系統' && (
        <section className="card">
          <h2>裝備系統 — {selected.robotName}（16+1 槽）</h2>
          <p className="sub">攻 {summary.stats.atk} · 防 {summary.stats.def} · HP {summary.stats.hp} · 速 {summary.stats.spd}
            {' '}· 重量 {summary.weight}／{cfg.equipment.maxWeight} · 能量 {summary.energyUse}／{summary.energySupply}</p>
          {!selected.shoulderUnlocked && (
            <div className="row">
              <span>第17肩掛槽未解鎖</span>
              <button className="primary" onClick={() => apply((d) => unlockShoulder(cfg, d, selected.robotId), '肩掛槽已解鎖（LOCAL/MOCK）')}>
                解鎖肩掛槽（測試資源 {cfg.equipment.shoulderUnlockCost}）
              </button>
            </div>
          )}
          {SLOT_DEFS.map(({ id, label }) => {
            const equippedId = selected.equipment[id];
            const candidates = bag.filter((i) => defOf(i.defId).slot === id);
            return (
              <div key={id} className="slotrow">
                <strong>{label}</strong>
                <span>{equippedId ? itemLabel(equippedId) : '（空）'}</span>
                {equippedId && findItem(data, equippedId)!.ammo !== null && (
                  <span className="sub">彈藥 {findItem(data, equippedId)!.ammo}／{defOf(findItem(data, equippedId)!.defId).ammoMax}</span>
                )}
                {equippedId && (
                  <button onClick={() => apply((d) => unequipItem(cfg, d, selected.robotId, id as SlotId), '已卸下回背包')}>卸下</button>
                )}
                {candidates.map((item) => {
                  const err = checkCompatibility(cfg, data, selected, item);
                  return (
                    <button key={item.instanceId} disabled={!!err} title={err ?? ''}
                      onClick={() => apply((d) => equipItem(cfg, d, selected.robotId, item.instanceId), `已裝備 ${defOf(item.defId).name}`)}>
                      裝備 {defOf(item.defId).name}{err ? `（${err}）` : ''}
                    </button>
                  );
                })}
              </div>
            );
          })}
          <p className="sub">史詩以上首次裝備綁定此機器人；武器/護盾/肩掛有限彈藥，補給在背包操作。</p>
        </section>
      )}

      {tab === '背包' && (
        <section className="card">
          <h2>背包（{backpackUsed(data)}／{cfg.equipment.backpackCapacity}，帳號共用）</h2>
          {data.overflow.length > 0 && <p className="warn">暫存區 {data.overflow.length} 件（背包滿時不遺失，可直接裝備）</p>}
          {[...bag, ...data.overflow].map((item) => {
            const def = defOf(item.defId);
            const bound = item.boundRobotId
              ? data.robots.find((r) => r.robotId === item.boundRobotId)?.robotName ?? '其他機器人'
              : null;
            return (
              <div key={item.instanceId} className="slotrow">
                <strong>{def.name}</strong>
                <span className="sub">{RARITY_LABEL[def.rarity]} · {SLOT_DEFS.find((s) => s.id === def.slot)!.label}
                  {' '}· 攻{def.stats.atk} 防{def.stats.def} HP{def.stats.hp} 速{def.stats.spd} 重{def.weight}
                  {item.ammo !== null ? ` · 彈藥 ${item.ammo}／${def.ammoMax}` : ''}
                  {bound ? ` · 已綁定 ${bound}` : ''}</span>
                <button onClick={() => apply((d) => equipItem(cfg, d, selected.robotId, item.instanceId), `已裝備到 ${selected.robotName}`)}>
                  裝備到{selected.robotName}
                </button>
                {item.boundRobotId && (
                  <button onClick={() => apply((d) => unbindItem(cfg, d, item.instanceId), '已解綁（LOCAL/MOCK）')}>
                    解綁（{cfg.equipment.unbindCost}）
                  </button>
                )}
                {item.ammo !== null && isEpicPlus(def.rarity) && (
                  <>
                    <button onClick={() => apply((d) => consumeAmmo(d, item.instanceId, 1), '測試消耗 1 發（LOCAL）')}>測試消耗1發</button>
                    <button onClick={() => apply((d) => replenishAmmo(cfg, d, item.instanceId, 10), '已補給')}>補給10發</button>
                  </>
                )}
              </div>
            );
          })}
          {bag.length === 0 && data.overflow.length === 0 && <p>背包是空的。</p>}
        </section>
      )}

      {tab === '機器人清單' && (
        <section className="card">
          <h2>機器人清單（{data.robots.length}／{capacity}）</h2>
          {data.robots.map((r) => (
            <div key={r.robotId} className="row">
              <strong>{r.robotName}</strong>
              <button onClick={() => { const n = prompt('機器人新名稱', r.robotName); if (n) apply((d) => renameRobot(d, r.robotId, n)); }}>改名</button>
              <button onClick={() => apply((d) => ({ ...d, selectedRobotId: r.robotId }))}>切換展示</button>
              <button onClick={() => apply((d) => removeRobot(cfg, d, r.robotId), '已刪除，裝備回背包')}>刪除</button>
              <span className="sub">{r.robotId.slice(0, 8)}…{r.shoulderUnlocked ? ' · 肩掛已解鎖' : ''}</span>
            </div>
          ))}
          <button className="primary" onClick={() => apply((d) => addRobot(cfg, d))}>新增機器人</button>
        </section>
      )}

      {tab === '玩家資料' && (
        <section className="card">
          <h2>玩家資料</h2>
          <p>名稱：{data.player.playerName}</p>
          <p className="sub">playerId：{data.player.playerId}</p>
          <p className="sub">saveVersion：{data.player.saveVersion} · schemaVersion：{data.player.schemaVersion}</p>
          <div className="row">
            <button onClick={() => { const n = prompt('玩家新名稱', data.player.playerName); if (n) apply((d) => renamePlayer(d, n)); }}>修改名稱</button>
            <button onClick={() => {
              const blob = new Blob([adapterRef.current!.exportBackup(data)], { type: 'application/json' });
              const a = document.createElement('a'); a.href = URL.createObjectURL(blob);
              a.download = 'my-robot-m2-backup.json'; a.click(); URL.revokeObjectURL(a.href);
            }}>匯出備份</button>
            <label className="btn">匯入備份
              <input type="file" accept="application/json" hidden onChange={async (e) => {
                const f = e.target.files?.[0]; if (!f) return;
                try { setData(adapterRef.current!.importBackup(await f.text())); setMsg('匯入成功（v1 自動遷移 v2）'); }
                catch (err) { setMsg((err as Error).message); }
              }} />
            </label>
            <button onClick={() => { if (confirm('重置本機資料？')) { adapterRef.current!.reset(); setData(adapterRef.current!.save(createInitialSave(cfg))); setMsg('已重置'); } }}>重置本機資料</button>
          </div>
        </section>
      )}

      {tab === '基地升級' && (
        <section className="card">
          <h2>基地升級（LOCAL／MOCK）</h2>
          <p>目前 Lv.{data.base.level}，機庫容量 {capacity} 台；測試資源 {data.base.testResource}</p>
          {next
            ? <p>升級至 Lv.{next.level}：容量 {next.hangarCapacity} 台，消耗測試資源 {next.upgradeCost}</p>
            : <p>已達設定檔上限。</p>}
          <button className="primary" disabled={!next} onClick={() => apply((d) => upgradeBase(cfg, d))}>升級基地</button>
          <ul>{cfg.baseLevels.map((l) => <li key={l.level}>Lv.{l.level}：容量 {l.hangarCapacity} 台{l.upgradeCost ? `（升級消耗 ${l.upgradeCost}）` : ''}</li>)}</ul>
        </section>
      )}

      {tab === '編隊管理' && (
        <section className="card">
          <h2>編隊管理（{data.team.length}／{cfg.teamMax}）</h2>
          {data.robots.map((r) => (
            <div key={r.robotId} className="row">
              <strong>{r.robotName}</strong>
              <button className={data.team.includes(r.robotId) ? 'on' : ''} onClick={() => apply((d) => toggleTeam(cfg, d, r.robotId))}>
                {data.team.includes(r.robotId) ? '已編入（點選移出）' : '編入編隊'}
              </button>
            </div>
          ))}
        </section>
      )}

      <section className="card">
        <h2>後續功能</h2>
        <div className="row">
          {PENDING.map((p) => <button key={p} disabled>{p} [PENDING — M3~M7 開放]</button>)}
        </div>
      </section>
    </main>
  );
}
