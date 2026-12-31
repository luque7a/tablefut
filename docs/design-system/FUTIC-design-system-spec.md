# FUTIC — Design System Specification (v1 proposal)

Status: **PROPOSTA — aguarda aprovação antes de qualquer commit de código.**
Base canônica: `Futic — sistema de logo-project/` (Cores, Regras, Aplicacoes, Grafismos) + `client/visuals/futic_brand.gd`.
Escopo: todos os widgets de UI construídos programaticamente em GDScript (sem .tscn de tela).

---

## 0. Princípios (herdados da marca, nunca negociáveis)

1. **Zero sombras.** Hierarquia por cor de superfície e bordas, nunca por elevação.
2. **Bordas nítidas de 1–2px** em Bronze/Ouro. Preenchimentos chapados de alto contraste.
3. **Uma família tipográfica** (Archivo): pesos 400/600/700, stretch 100% (corpo) e 125% (títulos apenas).
4. **Uma cor por vez** em ícones e selos; sem emoji colorido.
5. **Menos, mais forte:** cada tela tem um único ponto de ação primário (Krug: "don't make me think").

---

## 1. Tokens de cor

### 1.1 Superfícies e texto (existente, formalizado)

| Token | Hex | Uso |
|---|---|---|
| `surface-base` | `#0E2A22` NIGHT_TURF | Fundo de tela (L0) |
| `surface-card` | `#13352B` NIGHT_TURF_CARD | Cards, painéis, botões secundários (L1) |
| `surface-hover` | `#1B493B` NIGHT_TURF_HOVER | Hover de superfícies escuras |
| `surface-pressed` | `#0B201A` NIGHT_TURF_PRESSED | Pressed, trilhos de slider, inputs |
| `text-primary` | `#F2EFE6` CHALK | Títulos, corpo, valores |
| `text-secondary` | `#E6E1D3` PARCHMENT | Legendas, texto inativo de abas |

### 1.2 Acento e semântica (existente, formalizado)

| Token | Hex | Uso |
|---|---|---|
| `accent` | `#C9A45C` GOLD | CTA, foco, estados ativos, ícones |
| `accent-hover` | `#D8B872` | Hover de botões ouro |
| `accent-pressed` | `#AF8A47` | Pressed de botões ouro |
| `border` | `#98743A` BRONZE | Bordas 1px padrão |
| `positive` / `positive-hover` | `#2F6B52` / `#3A7E62` FIELD | Ações jogáveis, sucesso, "pronto" |
| `danger` / `danger-hover` | `#A5462F` / `#BA563C` ALERT | Risco, adversário, destrutivo |

### 1.3 Tokens novos (necessários — hoje inexistentes)

| Token | Valor | Substitui o hack atual |
|---|---|---|
| `text-disabled` | CHALK @ 40% alpha | textos empoeirados hardcoded |
| `surface-disabled` | surface-card @ 48% alpha | `Color(bg, 0.48)` espalhado (futic_brand.gd:170) |
| `backdrop` | NIGHT_TURF @ **84%** alpha (valor único) | alphas 0.94/0.95/0.96/0.97 por tela (match_hud, lobby, pause, customization) → **superfícies internas ficam opacas; alpha só no backdrop de modal** |
| `focus-ring` | GOLD, 2px outline | hoje só LineEdit tem foco (futic_brand.gd:79-80) |
| `team-blue` / `team-red` | definir 2 tokens (hoje `Color(0.35,0.7,...)` / `Color(1.0,...)` crus em team_lobby_ui.gd:369-370) | cores de time fora da paleta |
| `overlay-pill-ok` / `overlay-pill-info` | derivar de FIELD/night turf (hoje `Color(0.10,0.26,0.18)` e `Color(0.10,0.22,0.32)` crus em greybox_match.gd:3601/3614) | pills de cooldown fora da paleta |

**Regra de hover:** nunca mais `border.lightened(0.14)` (futic_brand.gd:167). Hover de borda = Bronze→Gold (troca de token, já é o padrão dos botões ouro); hover de fundo = `surface-hover`.

---

## 2. Sistema de espaçamento — escala 4/8 estrita

**Escala oficial: 4 · 8 · 12 · 16 · 24 · 32 · 48.** Nada entre valores. Nada fora.

| Token | px | Uso canônico |
|---|---|---|
| `s-1` | 4 | ícone↔texto, pares inline apertados |
| `s-2` | 8 | gap padrão entre irmãos; padding vertical de botão |
| `s-3` | 12 | padding interno de card compacto; rótulo→controle |
| `s-4` | 16 | padding interno padrão de card; gap entre grupos |
| `s-5` | 24 | separação de seções; padding generoso de card; margem horizontal de tela |
| `s-6` | 32 | separação de blocos; margem vertical de tela |
| `s-7` | 48 | separação hero; padding horizontal do CTA (spec da marca) |

### Mapeamento obrigatório dos valores atuais (evidência)

Levantamento em todo `client/`: **14 valores distintos de `separation`** — 0,1,2,3,4,5,6,8,9,10,12,14,16 (contagens: 8×52, 10×24, 6×18, 4×12…). Padding literal: 6,8,10,12,14,16,18,20. Margens de barra: 18. Paddings de card: (22,16) e (22,18).

| Atual | Vai para | Exemplos atuais |
|---|---|---|
| 1, 2, 3 | 0 ou 4 | futic_brand.gd:98-100 (pad y 3) |
| 5, 6 | 4 ou 8 | pop_hover pad 6/3 (futic_brand.gd:91) |
| 9, 10 | 8 ou 12 | brand label min-width 96 → 96 ok (8×12); separações 10 |
| 14 | 12 ou 16 | `make_panel_style` default pad_x **14** → 16 (futic_brand.gd:136) |
| 18 | 16 | margens 18 da top bar e sub-tabs (main_menu.gd:147-150, 414-417) |
| 22 | 24 | paddings (22,16)/(22,18) dos cards de settings/howto |

**Regra de arredondamento:** todo valor novo deve ser múltiplo de 4; valores 4 só paraAdjacência ícone-texto. Layout vertical usa múltiplos de 8 (baseline).

---

## 3. Tipografia — escala Archivo refinada

**Situação atual (evidência):** o repositório **não contém nenhum arquivo de fonte e nenhum código de carregamento de fonte** (verificado: zero referências a `Archivo`, `.ttf`, `.otf` em todo o repo). A UI inteira renderiza com a fonte padrão do Godot. Além disso há **11 tamanhos ad-hoc**: 11,12,13,14,15,16,17,18,19,20,22 px (contagens: 12px×32, 13px×14, 14px×11, 11px×6…).

### 3.1 Carregamento (pré-requisito)

1. Adicionar `assets/fonts/Archivo[Regular,Medium,SemiBold,Bold].ttf` (ou variable font) ao repo.
2. Criar `FuticBrand.get_font(weight, width)` com cache; `Theme.set_default_font()` + `set_theme_variable_default("font_size", ...)` por papel.
3. **Nenhum widget pode mais setar `font_size` direto** — todo texto usa um papel tipográfico via tema.

### 3.2 Escala oficial (7 papéis)

| Papel | Size | Weight | Width | Line-height | Extras | Uso |
|---|---|---|---|---|---|---|
| **Hero** | 40 | 700 | 125% | 1.1 | — | Título de tela, lockup do logo |
| **Section** | 24 | 700 | 100% | 1.2 | — | Cabeçalho de seção dentro de cards |
| **Subtitle** | 18 | 600 | 100% | 1.3 | — | Título de card/painel (papel "subtitle" da marca) |
| **Body** | 16 | 400 | 100% | 1.5 | — | Corpo padrão, how-to-play |
| **Body Em** | 16 | 600 | 100% | 1.5 | — | Ênfase dentro do corpo |
| **Button** | 14 | 700 | 100% | 1.2 | uppercase, tracking +0.06em | Botões padrão/ secundários |
| **CTA** | 18 | 700 | 100% | 1.2 | uppercase, tracking +0.04em | Único botão primário da tela (spec Aplicacoes: 700/18px) |
| **Caption** | 12 | 600 | 100% | 1.3 | uppercase, tracking +0.08em | Abas, meta, tooltips, rótulos de status |
| **Score** | 24 | 700 | 100% | 1.0 | numerais tabulares, tracking +0.1em | Placar, relógio, contagem de pontos (exemplo da marca: "45:00") |

Pesos permitidos: **400, 600, 700** apenas. Stretch: **100%** por padrão, **125% só no papel Hero**.

### 3.3 Mapeamento dos 11 tamanhos atuais

| Atual | Novo papel | Observação |
|---|---|---|
| 11 | **eliminar** | abaixo do piso de legibilidade; mínimo absoluto = Caption 12 |
| 12 | Caption | já era caption de facto |
| 13 | Caption ou Body(14→Body 16) | decidir por contexto; não existe 13 na escala |
| 14 | Button | botões padrão |
| 15 | Body(16) ou Body Em | como heading de help (main_menu.gd) → Subtitle 18 |
| 16 | Body | mantém |
| 17 | CTA(18) | JOGAR hoje é 17 → sobe para 18 (spec da marca) |
| 18 | Body/Subtitle/CTA | mantém conforme papel |
| 19 | Subtitle(18) | brand label 19 → 18 |
| 20 | Section(24) | título howto 20 → 24 |
| 22 | Section(24) | — |

### 3.4 Numerais

Placar, relógio, custo de pontos, contadores usam **numerais tabulares** (feature `tnum` do Archivo via `FontVariation` no Godot 4) + tracking. Justifica a coluna de valores que hoje oscila de largura (custos "310 pts", turnos "1/15", cooldowns "CD 2t").

---

## 4. Forma: raio, bordas, elevação

### 4.1 Raio — escala 0/2 (marca é angular)

Situação atual: raios **2, 3, 6, 8, 12** convivendo (futic_brand.gd usa 2 e 3; main_menu/tactical usam 6/8/12 em pontos). A linguagem da marca (editorial, desporto tático, bordas nítidas) pede:

| Token | px | Uso |
|---|---|---|
| `radius-sharp` | **0** | padrão: botões, inputs, pills, tabs, cards |
| `radius-soft` | **2** | opcional, só em painéis grandes sobrepostos (modal de pause, cards de lobby) |

**Eliminar 3/6/8/12.** Cantos vivos = identidade. (Se o time quiser suavizar, o teto é 2 — nunca 3.)

### 4.2 Bordas

| Token | px | Cor | Uso |
|---|---|---|---|
| `border-1` | 1 | Bronze | padrão de cards, botões secundários, inputs |
| `border-2` | 2 | Gold | CTA, aba ativa, modal, estado selecionado |
| `border-0` | 0 | — | preenchimentos chapados (CTA ouro não tem borda — spec Aplicacoes) |

Inconsistência atual a corrigir: `main_menu.gd:596` chama `make_panel_style(..., 2, 3, ...)` (borda 2) onde o padrão do brand é 1; hover usa `lightened(0.14)` em vez de troca de token.

### 4.3 Elevação — política

**Nenhuma sombra, nunca.** Hierarquia de profundidade somente por:
- L0 `surface-base` → L1 `surface-card` (card sobe um nível de cor);
- borda 1px Bronze (sutil) vs 2px Gold (ênfase);
- backdrop 84% para modal (único uso de alpha na tela inteira).

---

## 5. Estados de interação — matriz oficial

Hoje os estados são feitos com **128 ocorrências de `modulate`** espalhadas por 12 arquivos (customization_menu 37, multiplayer_lobby 19, greybox_match 20, main_menu 15…). Isso tinta o widget inteiro (texto+ícone+forma juntos), gera estados impossíveis de descrever e não dá feedback de foco. Substituir por **tokens de estado por classe de componente**:

| Estado | Botão secundário | Botão CTA (ouro) | Botão FIELD/ALERT | Tab | Input |
|---|---|---|---|---|---|
| normal | card+Bronze 1 | Gold sem borda | cor+sem borda | base+Bronze, texto PARCHMENT | pressed+Bronze 1 |
| hover | surface-hover+Gold 1 | accent-hover | cor-hover | surface-hover+texto CHALK | borda Gold |
| pressed | surface-pressed+Gold 1 | accent-pressed | cor darker | surface-pressed | borda Gold |
| disabled | surface-disabled+Bronze 42%, texto 40% | idem | idem | — (tab desabilitada não existe) | texto 40%, sem foco |
| **focus (nova)** | outline Gold 2px em **todos** os interativos | idem | idem | idem | borda Gold 2px |
| active/selected | — | — | — | Gold 2px bottom + texto CHALK | — |

Regras:
- `modulate` como estado: **proibido** a partir desta spec. `modulate` permanece apenas para fades de entrada/saída (transições), nunca como cor de estado.
- Foco visível é obrigatório (norma de affordance: o usuário precisa saber onde o teclado está). Hoje só LineEdit tem foco.
- Duração de transição de cor: 100ms (Tween) — micro-feedback, sem bounce.

---

## 6. Sistema de ícones

### 6.1 Situação atual (evidência)

- existem 4 ícones de marca corretos em `client/assets/brand/` (pass, shoot, mark, end-turn — 48 viewBox, stroke 4, Ouro; end-turn em Night Turf para uso sobre botão ouro);
- **apenas 1 é usado no código** (`icon_end_turn` em greybox_match.gd:891);
- a UI inteira supplementa com **emoji/glyphs**: `▶` `↻` `🌐` `⚔️` `⚙` `←` `✓` `★` `✕` `•` em ~30 pontos (main_menu.gd:177,257,267; pause_menu.gd:152,162,180; multiplayer_lobby.gd:149,259; customization_menu.gd:694,1693…).
- `🌐` e `⚔️` são emoji **coloridos** — violam a regra "uma cor por vez" e a estética flat da marca.

### 6.2 Especificação canônica

- Grade: **48×48 viewBox**, stroke-width **4**, `fill="none"`, uma cor só (Ouro `#C9A45C` em superfície escura; Night Turf `#0E2A22` sobre botão ouro; Chalk sobre FIELD/ALERT).
- Tamanhos de render no UI: **20px** (inline com texto de Button 14), **24px** (tabs, botões padrão), **48px** (empty-states, feature).
- Cantos: manter o estilo dos 4 existentes (traço reto, sem linecap arredondado) — consistência com a linguagem tática.

### 6.3 Inventário necessário (14 ícones, todos stroke-4)

| Ícone | Substitui hoje | Onde |
|---|---|---|
| play (▶ vetor) | emoji `▶` | nav Jogar, pause "Continuar", sandbox |
| globe | `🌐` | Multiplayer Online |
| refresh | `↻` | Reconectar, Reiniciar Partida |
| settings (gear) | `⚙` | Config, Configurações |
| back (←) | `←` | Voltar / Trocar Modo |
| swords (1v1) | `⚔️` | branch 1v1 do lobby |
| check | `✓` | PRONTO ✓, Válido ✓, Carrinho ✓ |
| close (×) | `✕` | fechar, cancelar |
| trophy | (novo) | Ranked, vitória |
| clock | (novo) | relógio de partida, "Sem relógio" |
| users | (novo) | modo Equipes |
| lock | (novo) | Time Travado, sala privada |
| pass / shoot / mark | já existem | skills, tutorial |
| end-turn | já existe | confirmar turno |

**Bullets `•` em listas de texto permanecem** (são pontuação tipográfica, não ícones) — mas listas de 12+ bullets do How-to-Play serão cortadas/reestruturadas (ver proposal).

---

## 7. Classes de componente — medidas oficiais

### 7.1 Botões

| Classe | Altura | Padding H | Papel tipográfico | Borda | Nota |
|---|---|---|---|---|---|
| **CTA** (um por tela) | **48** | **48** (spec marca) | CTA 18/700 | 0 | ouro; texto Night Turf |
| Padrão | **32** | 16 | Button 14/700 | Bronze 1 | secundários, voltar, cancelar |
| Compacto (só HUD) | **24** | 8 | Button 14/700 | Bronze 1 | botões de habilidade/cooldown dentro do match |

Alturas atuais a eliminar: 34, 36, 42, 44 (main_menu.gd:257,267,300…) → 32 ou 48.
Largura: **nunca fixa** — auto-size com padding H. Exceção: nav tabs em largura igual (container centrado, máx 560).

### 7.2 Tabs

- Barra de tabs: altura **48**, gap **8**, padding H interno **16**.
- Tab: Caption 12/600 uppercase; inativa = texto PARCHMENT 70%, sem sublinhado; ativa = texto CHALK + **borda inferior Gold 2px**.
- Sub-tabs (Customize/Settings): mesmo padrão, altura 40, dentro de card.

### 7.3 Cards / painéis

- Padding: **24** padrão, **16** compacto. Borda Bronze 1, raio 0 (ou 2 em modal).
- Card de settings atual 740×560 → **720** de largura (múltiplo de 8), altura automática com máx 560, padding (24,24).
- Howto card 720×520 padding (22,18) → padding (24,24).

### 7.4 Inputs / LineEdit / OptionButton

- Altura **32**, padding H **12**, fundo `surface-pressed`, borda Bronze 1 / Gold no focus.
- Placeholder em texto-secondary (nunca cinza fora da paleta).

### 7.5 Slider / ProgressBar

- Trilho: altura **4**, `surface-pressed`, raio 0.
- Preenchimento: Gold, raio 0. Thumb: **16×16** quadrado Gold (linguagem angular) ou círculo 16 — decidir na implementação; recomendação: quadrado 16.
- ProgressBar de cooldown: altura **8**, Gold sobre `surface-pressed`.

### 7.6 Pills / badges de status (HUD)

- Altura **24**, padding H **8**, raio 0, Caption 12/600.
- Cooldown pills hoje com cores crus (greybox_match.gd:3601/3614) → tokens `overlay-pill-ok`/`overlay-pill-info` derivados da paleta.
- Estado "PRONTO ✓" → pill FIELD com ícone check (não texto+emoji).

### 7.7 Top bar global

- Altura **56** (hoje 54), margens de conteúdo **16** (hoje 18), borda inferior Bronze 1.
- Logo: lockup horizontal via `futic_logo_control.gd`, símbolo mínimo 16px (regra da marca) — hoje 40×28 ok como anchor.
- Scarf bar: `height_each` **4** em todo o app (hoje 3.0 no main_menu vs default 4.0 no brand — inconsistência).

---

## 8. Layout / grid

- Baseline vertical de 8px; margins de tela: horizontal **24**, vertical **32** (1280×720).
- Gap padrão entre seções de um card: **24**; entre grupos dentro de seção: **16**; entre irmãos: **8**.
- Alinhamento: tudo âncora à esquerda em uma coluna de conteúdo máx **720** (leitura) ou **560** (formulários/lobby). Nada centralizado exceto CTA e lockup.
- Zonas seguras do HUD: reservar 56px no topo (top bar) e 64px na base (skill bar) — nenhum elemento entra nessas faixas.

---

## 9. Acessibilidade e legibilidade (piso mínimo)

1. Tamanho mínimo de texto: **12px** (Caption). Nada em 11px.
2. Contraste: CHALK sobre NIGHT_TURF ✓ (≥10:1); GOLD sobre NIGHT_TURF ≈ 5.7:1 → **ouro só para texto ≥14px/600 ou elementos gráficos**; texto pequeno sempre CHALK/PARCHMENT.
3. Alvo mínimo de toque/clique: 24px (compacto) / 32px (padrão) / 48px (CTA).
4. Focus ring obrigatório em todos os interativos.
5. Emoji colorido: proibido (quebra de cor única + inconsistência entre plataformas WebGL).

---

## 10. Resumo das regras "nunca mais"

- ❌ `font_size` direto em widget (só papéis via tema)
- ❌ `separation`/margins/paddings fora de 4/8/12/16/24/32/48
- ❌ raios 3/6/8/12 (teto = 2)
- ❌ `modulate` como estado (só transições)
- ❌ emoji como ícone
- ❌ sombras/elevação
- ❌ alpha de superfície ≠ backdrop (superfícies são opacas)
- ❌ `Color.lightened()` para hover (troca de token)
- ❌ mais de um CTA por tela
- ❌ botão com largura fixa