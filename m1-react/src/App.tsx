import { useEffect, useMemo, useRef, useState } from 'react';
import { loadConfig } from './config';
import { LocalStorageAdapter } from './storage';
import { addRobot, capacityOf, createInitialSave, nextLevel, removeRobot, renamePlayer, renameRobot, toggleTeam, upgradeBase } from './domain';
import type { GameConfig, SaveData } from './types';
import ThreeScene from './ThreeScene';

const TABS = ['基地總覽', '機庫展示', '機器人清單', '玩家資料', '基地升級', '編隊管理'] as const;
const PENDING = ['16 槽裝備系統', '戰鬥', '多人副本', '巨型機甲', '巨型機甲副本', '正式儲值', '正式鑽石交易', '正式雲端存檔'];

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
      setData(existing ?? adapter.save(createInitialSave(config)));
    });
  }, []);

  const apply = (fn: (d: SaveData) => SaveData) => {
    if (!data || !adapterRef.current) return;
    try { setData(adapterRef.current.save(fn(data))); setMsg('已存檔'); }
    catch (e) { setMsg((e as Error).message); }
  };

  const selected = useMemo(() => data?.robots.find((r) => r.robotId === data.selectedRobotId), [data]);
  if (!cfg || !data || !selected) return <main className="wrap"><p>載入中…</p></main>;
  const capacity = capacityOf(cfg, data.base.level);
  const next = nextLevel(cfg, data.base.level);

  return (
    <main className="wrap">
      <header>
        <h1>我的機器人 My Robot</h1>
        <p className="sub">M1 基地與機庫 · {data.player.playerName} · 基地 Lv.{data.base.level} · 測試資源（LOCAL／MOCK）{data.base.testResource}</p>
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
          <p>機庫容量 {data.robots.length}／{capacity} 台</p>
          <p>編隊 {data.team.length}／{cfg.teamMax} 台</p>
          <p>測試資源（LOCAL／MOCK，非正式鑽石）：{data.base.testResource}</p>
        </section>
      )}

      {tab === '機庫展示' && (
        <section className="card">
          <h2>機庫展示 — {selected.robotName}</h2>
          <ThreeScene cameraDistance={cfg.cameraDistance} cameraHeight={cfg.cameraHeight} />
          <p className="sub">七部位白模（頭部／軀幹／左臂／右臂／左腿／右腿／背包）· 單指/拖曳旋轉 · 雙指/滾輪縮放</p>
          <div className="row">
            {data.robots.map((r) => (
              <button key={r.robotId} className={r.robotId === selected.robotId ? 'on' : ''}
                onClick={() => apply((d) => ({ ...d, selectedRobotId: r.robotId }))}>{r.robotName}</button>
            ))}
          </div>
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
              <button onClick={() => apply((d) => removeRobot(d, r.robotId))}>刪除</button>
              <span className="sub">{r.robotId.slice(0, 8)}…</span>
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
              a.download = 'my-robot-m1-backup.json'; a.click(); URL.revokeObjectURL(a.href);
            }}>匯出備份</button>
            <label className="btn">匯入備份
              <input type="file" accept="application/json" hidden onChange={async (e) => {
                const f = e.target.files?.[0]; if (!f) return;
                try { setData(adapterRef.current!.importBackup(await f.text())); setMsg('匯入成功'); }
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
          {PENDING.map((p) => <button key={p} disabled>{p} [PENDING — M2~M7 開放]</button>)}
        </div>
      </section>
    </main>
  );
}
