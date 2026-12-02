// Prints do lado do celular/navegador para o tutorial: aprovar o Kindle em /dispositivo (tela de
// celular) e a seção "Do Kindle" no tópico. Playwright global (npm i -g playwright), contra o
// Arborr web local.
// Uso: WEB=http://localhost:5273 EMAIL=... PASSWORD=... CODE=BCDF-GHJK TOPIC=/r/<id>?node=<id> \
//      node tools/simulador-kindle/prints-web.mjs docs/prints
//      ONLY=navegador TRAIL=/r/<id> ... (só o print da trilha depois do roteiro do navegador)
import { execSync } from 'node:child_process';
import { createRequire } from 'node:module';

const req = createRequire(`${execSync('npm root -g').toString().trim()}/`);
const { chromium } = req('playwright');
const { WEB = 'http://localhost:5273', EMAIL, PASSWORD, CODE, TOPIC } = process.env;
const OUT = process.argv[2] ?? 'docs/prints';

const browser = await chromium.launch();
const { ONLY, TRAIL } = process.env;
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

// Navegador do Kindle (`ONLY=navegador TRAIL=/r/<id>`): a trilha no web depois das ações feitas no
// Kindle (checklist, status, tópico excluído) — refletidas ao abrir/focar a aba, sem F5.
if (ONLY === 'navegador') {
  const desk = await browser.newContext({ viewport: { width: 1366, height: 900 }, deviceScaleFactor: 1, reducedMotion: 'reduce' });
  const d = await login(desk);
  await d.goto(`${WEB}${TRAIL}`);
  await d.getByText('Formação de Acordes e Tríades').first().waitFor();
  await d.waitForTimeout(1500);
  await d.screenshot({ path: `${OUT}/43-web-reflete-kindle.png` });
  await browser.close();
  console.log('✓ print web do navegador em', OUT);
  process.exit(0);
}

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

// Tela Kindle (computador): aparelhos, Progress sync, Kindle sem desbloqueio e livros.
const k = d;
await k.goto(`${WEB}/kindle`);
await k.getByRole('heading', { name: 'Livros' }).waitFor();
await k.waitForTimeout(800);
await k.screenshot({ path: `${OUT}/24-web-kindle.png`, fullPage: true });

// Credencial do Progress sync (mostrada uma vez).
await k.getByRole('button', { name: 'Gerar credencial' }).click();
const cred = k.getByRole('dialog');
await cred.getByText('Senha', { exact: true }).waitFor();
await k.waitForTimeout(400);
await cred.screenshot({ path: `${OUT}/25-web-progress-sync.png` });
await k.getByRole('button', { name: 'Já anotei' }).click();

// Import do My Clippings.txt (Kindle sem desbloqueio): prévia antes de importar.
const clip = (t, a, meta, body) => `${t} (${a})\n${meta}\n\n${body}\n==========\n`;
const clippings =
  clip('Memórias Póstumas de Brás Cubas', 'Machado de Assis', '- Seu destaque na página 12 | posição 170-172 | Adicionado: segunda-feira', 'Não tive filhos, não transmiti a nenhuma criatura o legado da nossa miséria.') +
  clip('Memórias Póstumas de Brás Cubas', 'Machado de Assis', '- Sua nota na página 12 | posição 172 | Adicionado: segunda-feira', 'Final famoso: reler junto com Dom Casmurro.') +
  clip('O Alienista', 'Machado de Assis', '- Seu destaque na página 3 | posição 40-41 | Adicionado: terça-feira', 'A ciência é o meu emprego único; Itaguaí é o meu universo.');
await k.locator('#clippings').setInputFiles({ name: 'My Clippings.txt', mimeType: 'text/plain', buffer: Buffer.from(clippings) });
const semDesbloqueio = k.locator('section', { has: k.getByRole('heading', { name: 'Kindle sem desbloqueio' }) });
await semDesbloqueio.getByText('livro(s)').waitFor();
await semDesbloqueio.screenshot({ path: `${OUT}/26-web-my-clippings.png` });
await semDesbloqueio.getByRole('button', { name: 'Importar', exact: true }).click();
await semDesbloqueio.getByText('importados').waitFor();

// Vincular um livro a um tópico.
await k.getByRole('button', { name: 'Vincular' }).first().click();
const link = k.getByRole('dialog');
await link.getByText('Escolher na trilha').waitFor();
await k.waitForTimeout(800);
await link.screenshot({ path: `${OUT}/27-web-vincular.png` });
await k.keyboard.press('Escape');

// Menu da trilha (Baixar EPUB / Enviar ao Kindle) e o diálogo do envio.
await k.goto(`${WEB}/`);
const card = k.locator('div.surface', { hasText: 'Literatura Brasileira' }).filter({ has: k.getByRole('button', { name: 'Ações' }) }).first();
await card.getByRole('button', { name: 'Ações' }).click();
await k.getByRole('menuitem', { name: 'Enviar ao Kindle' }).waitFor();
await k.waitForTimeout(300);
await k.screenshot({ path: `${OUT}/28-web-menu-trilha.png` });
await k.getByRole('menuitem', { name: 'Enviar ao Kindle' }).click();
const send = k.getByRole('dialog');
await send.getByText('kindle.com').waitFor();
await k.waitForTimeout(400);
await send.screenshot({ path: `${OUT}/29-web-enviar-kindle.png` });

await browser.close();
console.log('✓ prints web em', OUT);
