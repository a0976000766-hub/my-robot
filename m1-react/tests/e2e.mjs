import { chromium } from 'playwright-core';
import { spawn } from 'node:child_process';

const server = spawn('npx', ['vite', 'preview', '--port', '4173', '--strictPort'], { stdio: 'pipe' });
await new Promise((r) => setTimeout(r, 2500));
const browser = await chromium.launch({
  executablePath: process.env.HOME + '/.cache/ms-playwright/chromium_headless_shell-1259/chrome-headless-shell-linux64/chrome-headless-shell',
  args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'],
});
const page = await browser.newPage({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
const errors = [];
page.on('pageerror', (e) => errors.push(String(e)));
await page.goto('http://localhost:4173/', { waitUntil: 'networkidle' });
await page.waitForSelector('[data-testid="hangar-3d"] canvas');
await page.waitForTimeout(1200);
const parts = await page.evaluate(() => window.__m1Parts);
console.log('PARTS', JSON.stringify(parts));
await page.screenshot({ path: '../docs/m1_react_hangar.png' });

// 升級 -> 新增第二台 -> 編隊
await page.getByRole('button', { name: '基地升級' }).click();
await page.getByRole('button', { name: '升級基地' }).click();
await page.getByRole('button', { name: '機器人清單' }).click();
await page.getByRole('button', { name: '新增機器人' }).click();
const listText = await page.locator('section.card').first().innerText();
console.log('LIST', listText.replace(/\n/g, ' | '));
await page.getByRole('button', { name: '編隊管理' }).click();
await page.getByRole('button', { name: '編入編隊' }).click();
const teamText = await page.locator('section.card').first().innerText();
console.log('TEAM', teamText.replace(/\n/g, ' | '));
// 重整恢復
await page.reload({ waitUntil: 'networkidle' });
await page.waitForSelector('[data-testid="hangar-3d"] canvas');
const header = await page.locator('header').innerText();
console.log('AFTER_RELOAD', header.replace(/\n/g, ' | '));
const pending = await page.locator('button:disabled').allInnerTexts();
console.log('PENDING', JSON.stringify(pending));
console.log('PAGEERRORS', JSON.stringify(errors));
await page.screenshot({ path: '../docs/m1_react_after_reload.png' });
await browser.close();
server.kill();
