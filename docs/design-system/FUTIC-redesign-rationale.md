# FUTIC — Rationale de redesign + proposta (before/after)

Status: **PROPOSTA para aprovação.** Nenhum código de jogo foi alterado.
Embalagem: esta rationale + `FUTIC-ui-audit.md` (evidências) + `FUTIC-design-system-spec.md` (tokens/normas).

---

## 1. A tese: "inevitable, not designed"

Uma UI inevitável não parece desenhada porque **cada decisão já foi tomada em outro lugar**: a cor vem da marca, o espaço vem da escala 4/8, a fonte vem da escala tipográfica, o ícone vem do set de marca. O usuário nunca precisa decodificar nada (Krug) e o sistema nunca oferece uma affordance ambígua (Norman).

Hoje o FUTIC parece "desenhado" porque cada tela tomou suas próprias decisões. A correção é eliminar decisões, não adicionar elementos: **menos regras locais, mais um sistema global.**

---

## 2. Before/after das mudanças maiores

### 2.1 Tipografia — de 11 tamanhos improvisados para 9 papéis Archivo

| Antes | Depois |
|---|---|
| Fonte padrão do Godot (Archivo nunca carregada) | Archivo 400/600/700 carregada e cacheada via `FuticBrand` |
| 11 tamanhos (11–22px) setados widget a widget | 9 papéis (Hero 40 / Section 24 / Subtitle 18 / Body 16 / Body-Em 16 / Button 14 / CTA 18 / Caption 12 / Score 24) |
| 11px legível com esforço em 720p | piso de 12px; 11px extinto |
| numerais proporcionais (largura oscila) | numerais tabulares no Score (placar, relógio, custos) |

**Por que (Norman/Krug):** hierarquia tipográfica é o principal sinal de "onde olhar primeiro". Hoje todos os textos quase competem (12/13/14 px misturados). Com papéis nomeados, o olho sabe instantaneamente o que é título, o que é ação, o que é dado. E a marca deixa de ser uma promessa no `.dc.html` e vira o que o usuário vê.

**Custo/beneficio:** é o change de maior impacto visual e menor risco (é aditivo: trocar fonte + papéis, não mexer em lógica).

### 2.2 Espaçamento — de 13 valores para a escala 4/8/12/16/24/32/48

| Antes | Depois |
|---|---|
| separations 1,2,3,5,6,9,10,14 espalhados | só 4/8/12/16/24/32/48 |
| paddings de card (22,16) e (22,18) | (24,24) padrão, (16,16) compacto |
| margens de barra 18 | 16 (ou 24) |
| alturas de botão 34/36/42/44 | 24 (HUD) / 32 (padrão) / 48 (CTA) |
| `make_panel_style` default pad_x 14 | 16 |

**Por que:** a escala 4/8 dá ritmo. O usuário não percebe a grade, mas percebe a diferença entre "apertado" e "respirado" quando é inconsistente. Também torna o redesign *mecânico*: qualquer valor novo tem um destino certo na tabela, o que elimina a discussão "por que 10 e não 12?".

**Regra de ouro adotada:** valores 4 só para ícone↔texto; todo o resto múltiplo de 8 (baseline).

### 2.3 Estados — de 128 `modulate` hacks para uma matriz de tokens

| Antes | Depois |
|---|---|
| `modulate` em 128 pontos (tinta o widget inteiro) | tokens por classe: normal/hover/pressed/disabled/focus |
| hover = `lightened(0.14)` em um lugar, modulate em outro | hover = troca de token (`surface-hover`, Bronze→Gold) |
| disabled = `Color(bg,0.48` à mão) | token `surface-disabled` + `text-disabled` (40%) |
| **zero foco visível** em botões | focus ring Gold 2px em todo interativo |
| transições instantâneas | Tween 100ms de cor (micro-feedback) |

**Por que (Norman):** os três princípios de affordance — *affordance* (o que é clicável?), *feedback* (o clique registrou?), *constraints* (o que está bloqueado?) — exigem estados distintos e legíveis. `modulate` não oferece nenhum deles com nitidez. Focus ring também é acessibilidade básica (teclado/controle).

**Bonus de sistema:** com estados em tokens, uma mudança de hover vale para o app inteiro em um commit.

### 2.4 Ícones — de emoji para o set de marca (stroke-4)

| Antes | Depois |
|---|---|
| `▶ 🌐 ↻ ⚙ ⚔️ ← ✓ ★ ✕` em ~30 pontos | 14 ícones vetor 48 viewBox, stroke-4, cor única |
| 3 dos 4 ícones de marca (pass/shoot/mark) **não usados** | todos os 14 do inventário usados; skills ganham ícone |
| emoji coloridos (quebram em WebGL, fora da regra "uma cor") | ícones monocromáticos da paleta |

**Por que (Krug):** emoji obrigam o cérebro a *decodificar* um símbolo genérico; um ícone de marca com a mesma linguagem dos 4 existentes é reconhecido no contexto. E `icon_shoot`/`icon_pass`/`icon_mark` são literally os ícones das skills do jogo — usá-los elimina uma camada inteira de texto explicativo nos tooltips/HUD.

### 2.5 Cor — de 278 literais para a paleta + um único backdrop

| Antes | Depois |
|---|---|
| 278 `Color()` literais (customization 130, greybox 71, overlays 47…) | tokens da paleta; literais só no core_sim/render |
| alphas de painel 0.94/0.95/0.96/0.97 por tela | superfícies **opacas**; alpha 84% só no backdrop de modal |
| cores de time/pills fora da paleta | tokens `team-blue`/`team-red`/`overlay-pill-*` derivados |
| `#ABC123` e `#38BDF8` residuais | extintos |

**Por que:** superfícies translúcidas com alphas diferentes fazem cada modal "flutuar" de um jeito — ruído visual que o usuário decodeia sem saber. Superfícies opacas + um único backdrop = profundidade limpa e coerente.

### 2.6 Forma — de 5 raios para 0/2, zero sombras

| Antes | Depois |
|---|---|
| raios 0/3/6/8/12 convivendo | raio **0** padrão, **2** só em modal grande |
| sombras implícitas via alpha/translucidez | nenhuma sombra; hierarquia por cor de superfície + borda |
| borda 1 vs 2 sem regra | 1 Bronze (padrão), 2 Gold (ênfase/ativo), 0 no CTA |

**Por que:** a marca é editorial/tática e angular. Cantos vivos são identidade. Cantos arredondados diluem. Zero sombras é regra explícita do brand — e a translucidez atual era uma sombra disfuncional.

---

## 3. Redesign por tela (o que muda, o que sai)

### 3.1 Main Menu — de "vitrine com três navegações" para "um CTA e nada mais"

**Antes:** top bar 54px + nav tabs 126×34 + quit 78×34 + lockup hero 240×112 + scarf + sub-tabs 220×30/200×30 + card de play 560 + JOGAR h44 font17 + reconectar h36 + multiplayer h42 + tutorial h34 + sandbox/customize h36 + emoji em tudo. Três caminhos para configurações (nav tab, sub-tab, card de play).

**Depois:**
- Uma top bar 56px: logo (lockup) à esquerda; à direita só `⚙ Config` e `Sair` (botões padrão 32).
- Centro: lockup + tagline "Cada jogada é uma decisão." + **um único CTA JOGAR 48px** (ouro, Archivo 700/18).
- Uma linha secundária sob o CTA: `Multiplayer Online` e `Reconectar` como **botões padrão 32** (sem emoji, com ícones de marca globe/refresh).
- Sandbox, Customize, Tutorial entram como **tabs de modo** dentro de um único card de "Escolher modo", ou como itens do menu principal — decisão única, não três sistemas.
- Como-to-play vira **modal de 3 passos** (não card de 12 bullets): 1. Passe, 2. Chute, 3. Marque — com os ícones de marca que já existem. O resto do tutorial vive no jogo (contextual), não na menu.

**Norman/Krug:** um ponto de ação por tela; nada para "decodificar"; affordance óbvia (o botão maior e dourado é o caminho).

### 3.2 Match HUD — de pills decorativas para leitura em 1 segundo

**Antes:** 47 `Color()` literais em tactical_overlays + 17 em match_hud; pills de cooldown com 2 cores fora da paleta; `★ ✓ ✕` sem cor de estado; 20 modulates; relógio sem numerais tabulares.

**Depois:**
- Topo: placar central em **Score 24 tabular** + relógio; times com tokens `team-blue`/`team-red`.
- Base: skill bar com os **4 ícones de marca** (pass/shoot/mark/end-turn) a 48px, cooldown = fill dourado sobre trilho escuro (ProgressBar 8px), "PRONTO" = pill FIELD com ícone check (não texto+emoji).
- Overlays táticos (setas, zonas): uma única cor de acento (Gold) + uma de alerta (Alert), nunca mais que duas por overlay.
- Zonas seguras: 56px topo, 64px base.

**Krug:** o jogador não pode Caçar informação no meio da partida. Placar, relógio e skills em posições fixas, sempre iguais.

### 3.3 Lobbies (multiplayer + team) — de formulários para "entrar e jogar"

**Antes:** multiplayer_lobby com 10 literais de cor, `⚔️` emoji, `#ABC123` placeholder visível, 19 modulates, botão Voltar com `←` + texto; team_lobby com 5 literais e status `✓ ★ ✕`.

**Depois:**
- Um card central (720) com: nome da sala/código (input 32), lista de players com status por **token de cor** (pronto = FIELD, aguardando = PARCHMENT 70%), botão `Entrar` (CTA 48) e `Sair` (padrão 32).
- Branch 1v1 vs Equipes como **tabs** (não como botão com emoji).
- Status de player: cor + texto curto ("PRONTO"), sem `★`.

### 3.4 Customization menu — o maior ofensor (130 literais, 37 modulates)

**Antes:** 114KB de tela com cores à mão, `✓` como status, tabs/subtabs próprias.

**Depois:** aplicar a matriz de estados e a paleta; unificar tabs com o padrão do app; status de seleção = borda Gold 2px (não `✓` flutuante). Redução esperada de ~40% do código de estilo por remoção de hacks locais.

### 3.5 Pause / Settings — de painéis sobrepuestos para um modal coerente

**Antes:** pause_menu com 6 modulates, `⚙ ↻ ← ▶` emoji, alphas próprios; system_settings com 9 modulates; audio/gameplay settings replicando padding/tamanhos.

**Depois:** um único componente `Modal` (backdrop 84% + card opaco + borda Gold 2px) reusado por pause/settings/confirm. Controles com a mesma escala de input/slider do resto do app. `Reiniciar` com ícone refresh de marca.

---

## 4. Lista agressiva de deleção (o "editing" pedido)

Cortar, na ordem de impacto:

1. **Todos os emoji** (`▶ 🌐 ↻ ⚙ ⚔️ ← ✓ ★ ✕`) → substituídos por ícones de marca ou removidos. (~30 pontos)
2. **Card How-to-Play de 12+ bullets** → modal de 3 passos com ícones; tutorial detalhado vive no jogo.
3. **Três sistemas de navegação do menu** → uma top bar + um card de modo.
4. **Larguras fixas de botão** (126, 78, 96…) → auto-size com padding.
5. **Alphas de painel por tela** (0.94–0.97) → superfícies opacas + um backdrop.
6. **Raios 3/6/8/12** → 0/2.
7. **`★` como status** → cor de token.
8. **Texto de URL placeholder** (multiplayer_lobby.gd:413).
9. **Rótulos redundantes** de botões que o contexto já diz (revisar caso a caso; ex.: "Voltar" em pausa dentro de modal já óbvio vira ícone `←` com tooltip).
10. **Pills de cooldown com duas cores** → uma.
11. **`modulate` como estado** (128 pontos) → tokens.
12. **11px** (6 pontos) → 12px mínimo.

**Nada funcional é deletado** — só decorações, redundâncias e hacks. Cada item acima tem um substituto na spec.

---

## 5. Plano de implementação (após aprovação)

Ordem proposta (cada passo testável em headless, sem tocar core_sim):

1. **Fontes + tema:** adicionar Archivo, `FuticBrand.get_font()`, papéis tipográficos no `Theme`. *(maior impacto, menor risco)*
2. **Tokens de estado + focus ring** em `futic_brand.gd` (remover `lightened`, adicionar focus, matriz de estados).
3. **Refatorar `make_panel_style`** para a escala (pad 16, raio 0/2, borda token).
4. **Set de ícones:** gerar os 14 SVGs stroke-4 + helper `FuticBrand.get_icon(name, size, color)`; trocar emoji.
5. **Telas, uma por vez** (menu → HUD → lobbies → customization → pause/settings), aplicando spec + deleting list.
6. **Rebuild** `TabletopSoccer.exe` via preset Windows Desktop (regra AGENTS.md) e smoke test headless.

**Riscos e mitigação:**
- Archivo como arquivo binário no repo → confirmar licença (OFL) antes do commit.
- Troca de fonte pode estourar layouts fixos → por isso a escala de alturas/paddings entra junto, não depois.
- `modulate` removido em telas com transições → manter modulate **apenas** para fades de entrada/saída.

---

## 6. Perguntas em aberto (preciso de decisão sua antes de codar)

1. **Archivo:** posso adicionar os `.ttf` ao repo (licença OFL permite) ou a fonte deve vir de outro lugar?
2. **Cantos:** raio **0** em tudo (mais angular/fiel à marca) ou **2** nos cards grandes? Recomendo 0 para botões/inputs e 2 para cards/modal.
3. **Navegação do menu:** prefere o card "Escolher modo" único ou os modos como tabs da top bar? (Recomendo o card único — um ponto de ação.)
4. **Tutorial:** de acordo com reduzir o How-to-Play a 3 passos e mover o resto para o jogo?
5. **Escopo desta rodada:** aprova a spec como está, ou quer ajustar algum token antes de eu começar o passo 1?

---

*Documento gerado como entrega de auditoria/design-system. Nenhum código de jogo alterado — aguardando aprovação conforme regra de escopo do AGENTS.md.*