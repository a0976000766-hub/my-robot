import { chromium } from 'playwright-core';
import { spawn } from 'node:child_process';

const server = spawn('npx', ['vite', 'preview', '--port', '4174', '--strictPort'], { stdio: 'pipe' });
await new Promise((r) => setTimeout(r, 2500));
const browser = await chromium.launch({
  executablePath: process.env.HOME + '/.cache/ms-playwright/chromium_headless_shell-1259/chrome-headless-shell-linux64/chrome-headless-shell',
  args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'],
});
const page = await browser.newPage({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
const errors = [];
page.on('pageerror', (e) => errors.push(String(e)));
await page.goto('http://localhost:4174/', { waitUntil: 'networkidle' });
await page.waitForSelector('[data-testid="hangar-3d"] canvas');
await page.waitForFunction(() => (window.__m2Parts || []).length === 7, null, { timeout: 30000 });
console.log('MODELS', JSON.stringify(await page.evaluate(() => window.__m2Models)));
console.log('PARTS_A', JSON.stringify(await page.evaluate(() => window.__m2Parts)));
await page.waitForTimeout(1500);
await page.screenshot({ path: '../docs/m2_react_hangar_a.png' });

// 裝備系統：換 B 型頭、C 型背包、光束步槍、解鎖肩掛+飛彈莢艙
await page.getByRole('button', { name: '裝備系統', exact: true }).click();
await page.getByRole('button', { name: /裝備 B型・重裝突擊頭部/ }).click();
await page.getByRole('button', { name: /裝備 C型・高速背包/ }).click();
await page.getByRole('button', { name: /裝備 光束步槍/ }).click();
await page.getByRole('button', { name: /解鎖肩掛槽/ }).click();
await page.getByRole('button', { name: /裝備 肩掛飛彈莢艙/ }).click();
const equipText = await page.locator('section.card').first().innerText();
console.log('EQUIP', equipText.replace(/\n/g, ' | ').slice(0, 600));
await page.screenshot({ path: '../docs/m2_react_equipment.png' });

// 回機庫看混搭外觀
await page.getByRole('button', { name: '機庫展示', exact: true }).click();
await page.waitForFunction(() => (window.__m2Parts || []).join(',').includes('head:B'), null, { timeout: 30000 });
console.log('PARTS_MIX', JSON.stringify(await page.evaluate(() => window.__m2Parts)));
await page.waitForTimeout(1500);
await page.screenshot({ path: '../docs/m2_react_hangar_mix.png' });

// 背包：彈藥消耗/補給（步槍已裝備，測肩掛在背包外；用能量護盾）
await page.getByRole('button', { name: '背包', exact: true }).click();
const bagText = await page.locator('section.card').first().innerText();
console.log('BAG', bagText.replace(/\n/g, ' | ').slice(0, 400));

// 重整恢復裝備
await page.reload({ waitUntil: 'networkidle' });
await page.waitForSelector('[data-testid="hangar-3d"] canvas');
await page.waitForFunction(() => (window.__m2Parts || []).join(',').includes('head:B'), null, { timeout: 30000 });
console.log('PARTS_AFTER_RELOAD', JSON.stringify(await page.evaluate(() => window.__m2Parts)));
const pending = await page.locator('button:disabled').allInnerTexts();
console.log('PENDING', JSON.stringify(pending));
console.log('PAGEERRORS', JSON.stringify(errors));
await browser.close();
server.kill();
