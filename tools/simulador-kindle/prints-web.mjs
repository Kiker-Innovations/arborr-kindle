// Prints do lado do celular/navegador para o tutorial: aprovar o Kindle em /dispositivo (tela de
// celular) e a seção "Do Kindle" no tópico. Playwright global (npm i -g playwright), contra o
// Arborr web local.
// Uso: WEB=http://localhost:5273 EMAIL=... PASSWORD=... CODE=BCDF-GHJK TOPIC=/r/<id>?node=<id> \
//      node tools/simulador-kindle/prints-web.mjs docs/prints
import { execSync } from 'node:child_process';
import { createRequire } from 'node:module';

const req = createRequire(`${execSync('npm root -g').toString().trim()}/`);
const { chromium } = req('playwright');
const { WEB = 'http://localhost:5273', EMAIL, PASSWORD, CODE, TOPIC } = process.env;
const OUT = process.argv[2] ?? 'docs/prints';

const browser = await chromium.launch();
const login = async (ctx) => {
  const page = await ctx.newPage();
  await page.goto(`${WEB}/login`);
  await page.getByLabel('E-mail').fill(EMAIL);
  await page.getByLabel('Senha', { exact: true }).fill(PASSWORD);
  await page.getByRole('button', { name: 'Entrar' }).click();
  await page.waitForURL((u) => !u.pathname.startsWith('/login'));
  // A página inicial termina de montar a sessão (cookie de refresh) antes de navegar de novo.
  await page.waitForLoadState('networkidle');
  return page;
};

// Celular (tamanho de um iPhone comum), como quem escaneia o QR do Kindle.
const phone = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, reducedMotion: 'reduce' });
const p = await login(phone);
await p.goto(`${WEB}/dispositivo?code=${CODE}`);
await p.getByText('Kindle Paperwhite (KOReader)').waitFor().catch(async (e) => {
  console.error((await p.locator('body').innerText()).slice(0, 600));
  throw e;
});
await p.waitForTimeout(1500); // a página termina de entrar (fade) antes do print
await p.screenshot({ path: `${OUT}/14-celular-aprovar.png` });
await p.getByRole('button', { name: 'Aprovar' }).click();
await p.getByText('Kindle conectado.').waitFor();
await p.screenshot({ path: `${OUT}/15-celular-aprovado.png` });

// Computador: o tópico com a seção "Do Kindle".
const desk = await browser.newContext({ viewport: { width: 1366, height: 900 }, deviceScaleFactor: 1, reducedMotion: 'reduce' });
const d = await login(desk);
await d.goto(`${WEB}${TOPIC}`);
const kindle = d.locator('section', { has: d.getByRole('heading', { name: 'Do Kindle' }) }).last();
await kindle.getByText('lido').first().waitFor().catch(async (e) => {
  console.error((await d.locator('body').innerText()).slice(1400, 3200));
  throw e;
});
await kindle.scrollIntoViewIfNeeded();
await d.screenshot({ path: `${OUT}/16-web-do-kindle.png` });

await browser.close();
console.log('✓ prints web em', OUT);
