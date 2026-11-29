#!/usr/bin/env bun
// Trava as invariantes de arquitetura das skills (.claude/skills/).
// A regra e o porquê de cada uma: seção "Quando dividir uma skill em `references/`"
// do CLAUDE.md do arborr-contexts. Mesmo script nos 3 repos (cada um checa as suas). Sem isso nada quebra quando uma SKILL.md volta a crescer.

import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = new URL('../.claude/skills/', import.meta.url).pathname;
const MAX_SKILL_LINES = 500;
const SUMMARY_LINES = 100;
const SUMMARY_HEADINGS = ['## Conteúdo', '## Contents'];
// Terceira pessoa + "quando usar" — a description é o que decide o disparo.
const TRIGGER = /consulte|use ao|use when|use this skill|abra |acione|molde do qual/i;

// Sondas do roteador do grafo: cada termo tem de casar com UMA linha da tabela,
// e com a certa. É o teste de fumaça do §5 da Task 6, feito determinístico.
const ROUTER_PROBES = {
  'arborr-knowledge-graph': {
    realce: 'modo-local.md',
    'orçamento de tokens': 'geracao-ia.md',
    'tabela de decisão': 'update-protocol.md',
    'selo de ponte': 'trilha-e-grafo.md',
    'leitor de tela': 'acessibilidade-canvas.md',
    'overlay do usuário': 'overlay-e-curadoria.md',
    'o que estudar agora': 'next-up.md',
    testes: 'testes.md',
  },
};

const fail = [];
const lines = (s) => s.split('\n').length;
const skills = readdirSync(ROOT).filter((d) => statSync(join(ROOT, d)).isDirectory());

for (const skill of skills) {
  const skillPath = join(ROOT, skill, 'SKILL.md');
  let body;
  try {
    body = readFileSync(skillPath, 'utf8');
  } catch {
    fail.push(`${skill}: sem SKILL.md`);
    continue;
  }

  if (lines(body) > MAX_SKILL_LINES)
    fail.push(
      `${skill}/SKILL.md: ${lines(body)} linhas (teto ${MAX_SKILL_LINES}) — divida em references/ por domínio`,
    );

  const fm = body.split('---')[1] ?? '';
  if (!TRIGGER.test(fm))
    fail.push(`${skill}/SKILL.md: description/when_to_use não diz QUANDO usar a skill`);

  let refs = [];
  try {
    refs = readdirSync(join(ROOT, skill, 'references')).filter((f) => f.endsWith('.md'));
  } catch {
    continue;
  }

  for (const ref of refs) {
    const p = join(ROOT, skill, 'references', ref);
    const text = readFileSync(p, 'utf8');
    const n = lines(text);
    const hasSummary = SUMMARY_HEADINGS.some((h) => text.includes(`\n${h}\n`));

    if (text.includes('references/'))
      fail.push(
        `${skill}/references/${ref}: linka outro references/ — um nível de profundidade só; a ponte é o SKILL.md`,
      );
    if (!body.includes(ref))
      fail.push(`${skill}/references/${ref}: órfão — não é alcançável a partir do SKILL.md`);
    if (n > SUMMARY_LINES && !hasSummary)
      fail.push(
        `${skill}/references/${ref}: ${n} linhas sem sumário no topo (${SUMMARY_HEADINGS.join(' ou ')})`,
      );
    if (n <= SUMMARY_LINES && hasSummary)
      fail.push(
        `${skill}/references/${ref}: ${n} linhas com sumário — só acima de ${SUMMARY_LINES}`,
      );
  }

  for (const [term, expected] of Object.entries(ROUTER_PROBES[skill] ?? {})) {
    const hits = body
      .split('\n')
      .filter(
        (l) =>
          l.startsWith('|') &&
          l.includes('references/') &&
          l.toLowerCase().includes(term.toLowerCase()),
      );
    if (hits.length !== 1)
      fail.push(
        `${skill}: "${term}" casa com ${hits.length} linhas do roteador — tem de casar com 1`,
      );
    else if (!hits[0].includes(expected))
      fail.push(`${skill}: "${term}" roteia para outro arquivo, esperado ${expected}`);
  }
}

if (fail.length) {
  console.error(`Skills fora do padrão:\n${fail.map((f) => `  ✗ ${f}`).join('\n')}`);
  process.exit(1);
}
console.log(`skills ok — ${skills.length} skills, invariantes de arquitetura verificadas`);
