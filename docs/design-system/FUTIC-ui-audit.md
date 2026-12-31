# FUTIC — Auditoria de UI (evidências)

Status: **PROPOSTA — documento de evidência que embasa a spec e a rationale.**
Método: leitura completa dos arquivos-chave + grep quantitativo em `client/**/*.gd`
(font sizes, separations, paddings, margens, raios, bordas, `Color()` literais, `modulate`, emoji/glyphs)
+ **duas auditorias paralelas com referências de linha**: §8 (lobbies/pause/sandbox) e §9 (settings/logo/board).

## 0. O problema estrutural em uma frase

A UI foi construída tela por tela, sem tokens compartilhados além de `FuticBrand.get_theme()` — e o resultado é um sistema com **11 tamanhos de fonte, 14 valores de espaçamento, 5 raios, 5 alphas de painel distintos, 128 hacks de estado via `modulate` e ícones emoji**, enquanto a marca oficial (Archivo, 4/8pt, zero sombras, ícones stroke-4) existe no repositório mas **não é aplicada**.

---

## 1. Tipografia

### 1.1 O que existe hoje (levantamento quantitativo)

| Tamanho | Ocorrências |
|---|---|
| 11px | 6 |
| 12px | 32 |
| 13px | 14 |
| 14px | 11 |
| 15px | 2 |
| 16px | 4 |
| 17px | 3 |
| 18px | 5 |
| 19px | 3 |
| 20px | 1 |
| 22px | 1 |

**11 tamanhos distintos**, sem pesos/line-height/tracking definidos em lugar nenhum.

### 1.2 A fonte da marca nunca foi aplicada

- Zero arquivos `.ttf`/`.otf` no repositório.
- Zero referências a `Archivo` em qualquer código.
- `project.godot` não define `gui/theme` nem fonte padrão.
- **Conclusão:** toda a UI renderiza com a fonte padrão do Godot. A identidade tipográfica da marca (Archivo 400–700, stretch até 125%) existe apenas em `.dc.html` de design e não chega ao jogo. Este é o gap mais caro de todos: 90% do "looks off" vem daqui.

### 1.3 Consequências de legibilidade

- 11px (6 ocorrências) fica abaixo do piso legível para UI de jogo em 720p/CanvasItems expand.
- Texto 13px e 12px misturados sem hierarquia (rótulos e corpo competem).
- Placar/relógio/custos sem numerais tabulares → largura oscila, quebra alinhamento em listas.
- **Fonte fallback crua fora do theme**: formation_board_2d.gd:330,350 desenha tags com `ThemeDB.fallback_font` size 11 — o único texto do app desenhado fora do Theme (e, portanto, fora do Archivo que virá).

---

## 2. Espaçamento e layout

### 2.1 Separations (levantamento)

Valores encontrados: **0,1,2,3,4,5,6,8,9,10,12,14,16** — 13 valores distintos + 0.
Distribuição: 8×52, 10×24, 6×18, 4×12, 12×14, 16×4, 14×3, 2×1, 3×4, 5×2, 9×1.

Fora da escala 4/8: **1, 2, 3, 5, 6, 9, 10, 14** — 8 valores arbitrários.
Paddings literais: 6, 8, 10, 12, 14, 16, 18, 20 (só 8/12/16 estão na escala).
Margens de barra/tabs: **18** (não é múltiplo de 8; o padrão do brand é 16/24).
Paddings de cards: **(22,16)** e **(22,18)** — nenhum dos dois está na escala.
Painéis de settings (auditoria paralela): larguras de label/controle **46 (audio L195) / 52 (system L596) / 190 (system L570, gameplay L289)**; drift de row **dentro de um único arquivo** — option row sep 10 (system L565) vs slider row sep 3 (system L584). `PADDING 14.0` em formation_board_2d.gd:26.

### 2.2 O próprio `futic_brand.gd` viola a escala

`client/visuals/futic_brand.gd` (a fonte "oficial" de estilo) contém:
- raio **3** e **2** (dois raios diferentes em tokens diferentes);
- pads (10,8), (8,4), (4,4), (6,3), (0,3);
- `make_panel_style` default pad_x **14** (fora da escala).
Ou seja: o sistema "central" já está fora do padrão que ele deveria impor. Isso explica por que cada tela inventou os próprios valores.

### 2.3 Alturas de botão arbitrárias

main_menu.gd: nav 126×**34**, quit **78×34**, reconnect h=**36**, multiplayer h=**42**, JOGAR h=**44** font 17, tutorial h=**34**, sandbox/customize h=**36**.
A spec da marca pede CTA = **48**. Nada em 48 hoje. Alturas 34/36/42/44 são todas fora de qualquer escala.

### 2.4 Alphas de painel inconsistentes por tela

Superfícies semi-transparentes com alphas diferentes por arquivo: **0.94 / 0.95 / 0.96 / 0.97** (match_hud, multiplayer_lobby, pause_menu, customization_menu). Cada modal "flutua" de um jeito diferente. Backdrop do main_menu: 0.42 vs 0.84 em dois momentos (two treatments of the same overlay).

**Backdrop drift confirmado (auditoria paralela):** três valores diferentes de backdrop para a mesma classe de modal — multiplayer_lobby α **0.88** (L105), team_lobby_ui α **0.86** (L103), pause_menu α **0.76** (L63). Um token único resolveria.

---

## 3. Cores

### 3.1 Paleta base OK, uso não OK

Os 12 tokens de `futic_brand.gd` são corretos e suficientes. O problema é o uso fora deles:

| Archivo | Ocorrências de `Color()` literal |
|---|---|
| customization_menu.gd | **130** |
| greybox_match.gd | **71** |
| tactical_overlays.gd | **47** |
| match_hud.gd | 17 |
| multiplayer_lobby.gd | 13 |
| team_lobby_ui.gd | 4 |
| pause_menu.gd | 1 |

**283 literais de cor fora da paleta** (contagens de multiplayer/team/pause grep-verified pela auditoria paralela) **+6 da segunda auditoria paralela** (main_menu_scene 2, club_badge_preview 2, futic_logo_control 2 — casos abaixo). Casos concretos:
- main_menu_scene.gd:169-170: cores de time do backdrop crus `Color(0.88,0.24,0.22)` / `Color(0.96,0.80,0.20)` — fora da paleta.
- club_badge_preview.gd:9-10: defaults crus `Color(0.15,0.45,0.90)` / `Color(0.95,0.95,0.95)` — fora da paleta até `configure()` sobrescrever (risco real se configure nunca for chamado).
- futic_logo_control.gd:27,32: `@export` defaults são literais iguais a CHALK/GOLD mas **bypassam as constantes FuticBrand**, enquanto `_init` usa as constantes (L45-46) — sourcing inconsistente dentro do mesmo arquivo.
- multiplayer_lobby: L161 (0.80,0.88,0.96), L232 (0.84,0.90,0.98), L285 (0.96,0.80,0.34), L291/404 (0.85,0.92,1.0), L511 (0.42,0.78,1.0), L519/836 (1.0,0.48,0.42), L535 (0.82,0.90,0.96), L697/832 (0.55,1.0,0.65), L701 (1.0,0.80,0.38), L722 (par dupla) — **o maior ofensor do grupo**.
- Cores de time: `Color(0.35,0.78,1.0)` / `Color(1.0,0.45,0.40)` crus em team_lobby_ui.gd:369-370; par erro/info L593 duplicado inline de mp L722.
- pause_menu: vermelho cru `Color(1.0,0.42,0.36)` L332 no confirm de saída — não é o token ALERT da paleta.
- Pills de HUD: `Color(0.10,0.26,0.18)`, `Color(0.10,0.22,0.32)` em greybox_match.gd:3601/3614.
- `#ABC123` (texto de URL placeholder) em multiplayer_lobby.gd:413.
- `#38BDF8` fallback em pitch_view.gd:788.

### 3.2 Hover com `lightened()`

`futic_brand.gd:167` usa `border.lightened(0.14)` para hover. Isso cria um hover que **não é um token** — em telas que não usam essa helper (a maioria), o hover é outro hack (modulate). Dois mecanismos de hover diferentes no mesmo app.

### 3.3 Disabled

`Color(bg, 0.48)` espalhado (futic_brand.gd:170 e replicado à mão nas telas) — sem token `disabled`, cada tela escolheu o alpha.

---

## 4. Estados de interação

### 4.1 O hack `modulate`

**128 ocorrências de `modulate`** em 12 arquivos:

| Arquivo | Ocorrências |
|---|---|
| customization_menu.gd | 37 |
| greybox_match.gd | 20 |
| multiplayer_lobby.gd | 19 |
| main_menu.gd | 15 |
| system_settings.gd | 9 |
| match_hud.gd | 7 |
| pause_menu.gd | 6 |
| team_lobby_ui.gd | 5 |
| audio/settings/gameplay | 3+3+3 |
| tactical_overlays.gd | 1 |

`modulate` tinta o widget inteiro (texto + ícone + forma) de uma vez. Resultado:
- hover/pressed são **indistinguíveis por intensidade arbitrária** (0.8? 0.9? variação por tela);
- desabilitado vira "fantasma translúcido", não estado;
- **não existe foco visível** em botão nenhum (só LineEdit tem, futic_brand.gd:79-80).

### 4.2 Consequência de usabilidade (Norman)

Sem estados consistentes, o usuário não consegue:
- **afordância:** saber o que é clicável;
- **feedback:** saber se o clique registrou;
- **constraints:** saber o que está desabilitado e por quê.

---

## 5. Ícones: emoji vs. marca

### 5.1 Os ícones de marca existem e estão corretos

`client/assets/brand/`: `icon_pass.svg`, `icon_shoot.svg`, `icon_mark.svg`, `icon_end_turn.svg` — todos 48 viewBox, stroke-width 4, sem fill, conformes à spec da marca. `futic_icon.svg` (280) e `futic_logo_symbol.svg` também.

### 5.2 Mas 3 dos 4 nunca foram usados

Apenas `icon_end_turn.svg` aparece no código (greybox_match.gd:56, 891). `icon_pass`, `icon_shoot`, `icon_mark` — ícones de skills, o coração do gameplay — **dorment no disco** enquanto a UI usa texto puro.

### 5.3 A UI supplementa com emoji/glyphs (~45 pontos, incluindo setas/bullets decorativos)

| Glyph | Local |
|---|---|
| `▶` | main_menu.gd:177, customization_menu.gd:694, pause_menu.gd:152 |
| `🌐` | main_menu.gd:267 |
| `↻` | main_menu.gd:257,754; main_menu_scene.gd:180; greybox_match.gd:1510; pause_menu.gd:180 |
| `⚙` | greybox_match.gd:526; pause_menu.gd:162 |
| `⚔️` | multiplayer_lobby.gd:259 |
| `👥` | multiplayer_lobby.gd:268 |
| `⇄` | team_lobby_ui.gd:379 |
| `⌂` | pause_menu.gd:189,341 |
| `⚠` | pause_menu.gd:331 |
| `←` | multiplayer_lobby.gd:149,196; pause_menu.gd:212,233; team_lobby_ui.gd:144 |
| `✓ ★ ✕` | greybox_match.gd:2822,3601,3614; customization_menu.gd:1693; team_lobby_ui.gd:550,572,583,693; multiplayer_lobby.gd:655,661,696,831 |
| `→ •` | multiplayer_lobby.gd:376,584,656,659,662,668,831,850; team_lobby_ui.gd:270,369,370,529,689 |

`🌐`, `⚔️` e `👥` são emoji **coloridos**: violam a regra "uma cor por vez" da marca, quebram em WebGL/Compatibility, e não escalam. O resto são glyphs monoespaçados sem peso de ícone. `→` e `•` em listas são decorativos — a maioria deve ser **deletada**, não iconificada.

---

## 6. Lógica de estilo duplicada e divergente

Cada tela reimplementa: botão, card, tab, estado hover/pressed, pill. Exemplos de divergência entre reimplementações do mesmo componente:

- raio: 3 (brand), 6/8/12 (tactical/main_menu), **12 (team_lobby_ui.gd:116-118, card construído à mão)** — 5+ valores;
- borda: 1 (brand default), 2 (main_menu.gd:596), **2 GOLD (team_lobby_ui.gd:116) vs 2 BRONZE (mp L118, pause L76)**, 0 (CTA) — inconsistente;
- altura de botão: 24/34/36/38/42/44 — **6 valores** (38 em mp L546,555 e pause L163-190);
- padding de card: (14,12) brand, (22,16) mp L118, (20,16) pause L76, (22,18), **(20,20/14,14) team L119-122 à mão** — 4+ valores;
- separação entre seções: 3/4/6/8/9/10/12/14/16 — **9 valores**;
- **O mesmo card é construído de 3 maneiras** (evidência direta): mp L118 (BRONZE w2 r3, pad 22/16), pause L76 (BRONZE w2 r3, pad 20/16), team L114-123 (GOLD w2 r12, margins 20/20/14/14, **bypassa `make_panel_style`**).
- **CTA pads divergem até entre telas do mesmo grupo:** mp 15/10 (L262,271) vs 16/6 (L389,448,548); team 14/6 (L288,324,412); pause 18/6 (L156) e 14/6 (L193);
- raio de painel: **3 (brand L40, gameplay L40) vs 8 (system_settings_panel shortcuts L366-368)** — mesma classe "panel", dois raios;
- **helpers duplicados com constantes divergentes:** `_make_slider_row` (system L575-609, val width 52) vs `_add_slider_row` (audio L180-209, val width 46); option row sep 10 (system L565) vs 12 (gameplay L284);
- min-height: **32** (padrão) vs **34** (gameplay L100 nickname) vs **36** (gameplay L190 reset) — três alturas no mesmo arquivo.

Isso é o oposto de um design system: o custo de mudar qualquer regra é editar N arquivos com N valores.

---

## 7. Hierarquia e ruído (inventário para o "delete aggressively")

Levantamento preliminar de candidatos a remoção (detalhado na rationale):

1. **Emoji como prefixo de botão** (`▶ Jogar`, `🌐 Multiplayer`): o texto já diz tudo; o emoji é ruído decorativo.
2. **Bullets de 12+ itens no How-to-Play** (card 720×520): lista exaustiva = Krug "don't make me think" violado; o tutorial deve ser contextual, não enciclopédico.
3. **Rótulos redundantes**: botões que dizem o óbvio ("Voltar" em 5 telas com `←` + texto quando o contexto já é claro; labels duplos em tabs+subtabs).
4. **Navegação redundante em duas telas**: no menu, nav tabs + sub-tabs + links de settings/howto (três caminhos para a mesma coisa); no pause_menu, tab row (L90-115) + botões in-tab (L160-176) + botões back (L211-216/232-237) — **três caminhos para os mesmos dois tabs**.
5. **Lockup hero 240×112 + scarf + backdrop** competindo com o CTA: hierarquia invertida — o maior elemento visual não é a ação.
6. **Pills de cooldown com 2 cores fora da paleta** quando uma só bastaria.
7. **Texto de URL placeholder visível** (multiplayer_lobby.gd:413).
8. **`★` e `✓` como status** sem cor de estado: o usuário precisa decodificar o símbolo.

---

## 8. Achados por arquivo (auditoria paralela — lobbies, pause, sandbox)

Relatório grep-verified de multiplayer_lobby, team_lobby_ui, local_host_manager, pause_menu e sandbox_mode. Rankings de usabilidade incluídos.

### 8.1 multiplayer_lobby.gd (850 L)
- Backdrop α 0.88 (L105); card min-w 650, BRONZE w2 r3, pad 22/16 (L117-119).
- 13 cores literais (detalhes em §3.1) — maior ofensor do grupo.
- Sep off-scale: 10 (L123,189,539), 6 (L306,343,408,431,461), 9 (L457). A waiting room lê mais densa que os painéis de create/join.
- **Usabilidade (ranqueada):**
  1. Status/validade transmitidos **só por cor + modulate** (L511,519,697,701,722,832,836) — inacessível para daltonismo; cores fora da paleta.
  2. **Dois canais de status competindo**: label global (L232/set_status L717-722) vs label cloudflared (L689-703) — uma falha de túnel pode passar despercebida (violação de *feedback*, Norman).
  3. Slot "Offline" (L655,661) **conflui conexão vs estado de lock** (violação de *mapping*).
  4. Ritmo off-scale quebra a hierarquia visual entre painéis.

### 8.2 team_lobby_ui.gd (700 L)
- Card **construído à mão** com GOLD w2 **r12**, margins 20/20/14/14 (L114-123) — bypassa `make_panel_style`; o r12 é o pior caso da escala de raios.
- Tabs **sem estado ativo** (L193-207) — identidade de painel ambígua (mapping); cf. mp L600-601 e pause L299-306, que pelo menos têm modulate.
- **Hierarquia divergente para o mesmo par de ações:** aqui Join = field button (L324) e Create = CTA primário (L288); no mp os dois são primários (L389,448). Dois lobbies quase idênticos, dois vocabulários.
- **Leave button sem estilo** (L418-421) — ação destrutiva parece inofensiva (constraints); no mp é alert-styled (L557), no pause também (L193).
- Validade de preset só em texto (L693, sem cor; cf. mp L832/836); status de connection sem mudança de cor (L580-588).
- Sep off-scale: 3 (L441), 14 (L366), 10 (L375), 6 (L211,293).

### 8.3 pause_menu.gd (342 L)
- Backdrop α 0.76 (L63) — terceiro valor de backdrop diferente; card 720×520 fixo, BRONZE w2 r3, pad 20/16 (L75-76).
- **Navegação redundante ×3** (tab row + botões in-tab + botões back) — ver §7.4.
- Só resume (L156) e return (L193) são brand-styled; settings/gameplay/restart (L160-185) **sem estilo** — hierarquia plana, sem prioridade.
- Restart silenciosamente oculto online (L262-263), sem explicação ao usuário; confirm de saída fica "armed" indefinidamente (reset só via troca de tab L285-286 ou close L274) e usa vermelho cru L332 em vez do token ALERT.
- **Sem scroll container** para o conteúdo de settings/gameplay dentro do card de 520px fixo (L205-230) — risco real de clipping em viewports menores.

### 8.4 sandbox_mode.gd (419 L)
- **Zero integração de marca** — o único arquivo sem FuticBrand theme/cores/bordas (grep-verified vazio; comment "greybox" L343). Quebra total de consistência com os outros 4 arquivos.
- Toolbar em posição fixa (14,42) (L353) — offset off-scale, risco de overlap com elementos do HUD, sem anchoring/scaling.
- 7 botões font 12 (L359-398) sem theme; **sem feedback de ação** (save/reset/corner emitem `state_changed` mas não confirmam visualmente); estado só em texto ("ON/OFF" L414); switch-team disabled sem explicação (L418).

### 8.5 local_host_manager.gd (221 L)
- Sem UI — orquestração pura de host (WsServer L74-93, port scan L78-88, tunnel L98-105, VPN/LAN L158-221). Textos de erro L70,91,101,110 surfacados via `host_failed`; o display é responsabilidade dos lobbies (que hoje os exibem sem canal unificado — ver §8.1.2).

### 8.6 Duplicação entre lobbies (evidência forte para o design system)
As waiting rooms (mp L453-559 vs team L331-421) são builders quase duplicados que divergem em: sep 9 vs 8 (L457/L334), leave alert (L557) vs sem estilo (L418), validade de preset colorida (L832/836) vs texto (L693), tag OK/INVÁLIDO (L584) vs nada (L473). O par de cores de status erro/info está duplicado inline (mp L722 = team L593) em vez de ser constante de marca. É exatamente o custo que um design system elimina.

---

## 9. Achados por arquivo (auditoria paralela — settings, logo, board)

Relatório de segunda leva: system_settings_panel, gameplay_settings_panel, audio_settings_panel, futic_logo_control, main_menu_scene, club_badge_preview, formation_board_2d.

### 9.1 system_settings_panel.gd (609 L)
- Estrutura: root VBox sep 8 (L75); tab row sep **6** (L80) ✗; 3 sub-tab Buttons min-h 32 (L87/96/105); close min-h 32 (L116-123).
- Spacing: sep 8 ×5 ✓; sep 6 (L80), 10 (L565), 3 (L377, L584) ✗; widths 190.0 (L570) e 52.0 (L596) ✗.
- Type: fs 17 ×2 (L144, L317) — títulos de duas tabs.
- Color: **todos brand-derived** ✓ (GOLD L145, L318, L382, L462, L598; CHALK L387; PARCHMENT L463; NIGHT_TURF_CARD α0.96 L365). Zero hex cru — o único arquivo limpo do lote.
- Border: shortcuts PanelContainer BRONZE 1px + **raio 8** (L366-368) vs raio 3 do brand (L40) — inconsistente.
- **Usabilidade (ranqueada):**
  1. Sub-tabs são Button + modulate + visibility toggle (L80-108, L447-469), **não TabContainer** — apesar de o brand estilizar tabs (brand L118-125); estado ativo só por cor (L462-469), affordance fraca.
  2. **Nenhuma confirmação de save/apply**: `settings_applied` (L542, L549) não produz toast visível; reset (L271-283, L397-408) resync silencioso — sem feedback "restaurado".
  3. Drift de row dentro do próprio arquivo: option row sep 10 (L565) vs slider row sep 3 (L584); val width 52 (L596) vs 46 do audio.
- Positivo: sliders com feedback % ao vivo (L334-338, L356-360).

### 9.2 gameplay_settings_panel.gd (291 L)
- Root sep **10** (L63) ✗; scroll sep **14** (L75) ✗; 3 section cards via `_make_section_card` (L38-53: raio 3 ✓, sep interno 10 ✗, heading fs 14 GOLD L50-51).
- min-h: 32 ×7 ✓; mas nickname LineEdit min-h **34** (L100) ✗ e reset min-h **36** (L190) ✗.
- Color: brand only ✓. Type: fs 18 (L81), fs 14 (L50).
- **Usabilidade:**
  1. Lock in-match desabilita controles (L230-240) **sem mensagem explicativa** — constraint sem rationale (Norman).
  2. Campo nickname (L96-109, max_len 24) sem validação nem feedback.
  3. Option row sep 12 (L284) vs 10 do system (L565) — inconsistência cross-panel; mudanças emitem signals apenas, sem feedback de save.

### 9.3 audio_settings_panel.gd (257 L)
- Root sep **10** (L40) ✗; slider row sep **3** (L182) ✗; test row sep **6** (L96) ✗; close min-h 32 ✓; val width **46.0** (L195) ✗.
- Color: brand only ✓. Type: fs 18 ×1 (L46).
- **Usabilidade:**
  1. Mute CheckBox (L50-55) **não desabilita visualmente os 4 sliders** — estado não refletido nos controles (constraint).
  2. Texto inicial "85%" (L194) contradiz o default sfx 0.90 (L166) — valor errado transitório antes do sync.
  3. "Restaurar Padrão" (L123-129, L244-247) sem confirmação.
  4. Val width 46 (L195) vs 52 do system (L596) — drift de layout entre dois painéis que ambos têm sliders.
- Positivo: labels % ao vivo (L226-229) e previews de áudio (L250-252) — o melhor feedback do lote.

### 9.4 futic_logo_control.gd (214 L) — brand-rule check
- Zero shadows: **PASS** (apenas draw_colored_polygon/draw_polyline/draw_line/draw_arc, L121-128, L167-198).
- **"Uma cor por vez": VIOLATION** — SYMBOL e ambos os modos LOCKUP renderam duas cores simultâneas (arc ribbons em primary_color + diamond em diamond_color; passados em L71, L89, L101; desenhados em L121-125). WORDMARK (L76) e TURN_PATTERN_BG (L204) são monocromáticos.
- **Paleta hardcoded: VIOLATION** — defaults `@export` são literais (L27, L32) que equalam CHALK/GOLD mas bypassam as constantes FuticBrand; `_init` usa as constantes (L45-46).
- Tamanhos mínimos: **WEAK** — sem mínimo imposto; só guard `maxf(1.0)` (L64-65); symbol escala para qualquer tamanho (L68).
- Strokes: polilinha AA em `maxf(0.8, 0.9)` px (L128, L168) **abaixo da regra 1–2px da marca**; stroke do wordmark `maxf(1.5, 18×sc)` (L175) OK.

### 9.5 main_menu_scene.gd (250 L)
- Não constrói widgets (delega a `MainMenuScript.build_ui()`, L83-88) — mas contém cores crus fora da paleta (L169-170, ver §3.1) e o emoji `↻` no banner de reconexão (L180).
- Atalho fullscreen (L117-130) consistente com a lista de atalhos documentada (system L393) — OK.

### 9.6 club_badge_preview.gd (130 L)
- Defaults crus fora da paleta até `configure()` sobrescrever (L9-10 → L19-29).
- Panel bg NIGHT_TURF α0.95 (L34) + borda BRONZE **1.5px** (L35) vs 1px dos painéis (system L367, gameplay L40) — stroke inconsistente.
- Strokes da arte 2.5/3.0/4.0 (L80, L83-94, L118-124) excedem a regra 1–2px da UI, mas são arte de badge (razoavelmente isentos).

### 9.7 formation_board_2d.gd (350 L)
- `PADDING 14.0` (L26) ✗ off-scale.
- **Fonte fallback crua size 11** (L330, L350) — fora do theme e fora da escala.
- Color: todos brand-derived ✓.
- **Usabilidade:**
  1. Rejeição de placement é apenas signal/estado (L32-33, emitted L120/L142) — **nenhuma mensagem on-board ao usuário**.
  2. Células proibidas sombreadas (L276-280) sem legenda nem explicação.

### 9.8 Cross-cutting (lote settings/logo)
- **Nenhuma confirmação de save/apply nos três painéis de settings** — o único feedback de mudança é o label % ao vivo (system L334-338, audio L226-229) e os previews de áudio (audio L250-252). Violação de *feedback* (Norman) em todo o fluxo de settings.
- Violations de escala pervasivas: sep 3/6/10/14 e widths 46/52/190; só 8/12/32 estão na escala.
- Type drift: fs 14 (gameplay L50), 17 (system L144/L317), 18 (audio L46, gameplay L81), raw 11 (formation L350).
- Radius drift: 3 (gameplay L40, brand L40) vs 8 (system L368).
- Off-palette: main_menu_scene L169-170; club_badge_preview L9-10; logo literals L27/L32.
- Emoji: apenas `↻` (main_menu_scene L180) neste lote.

---

## 10. Veredito

O game tem uma marca forte e coerente **no papel**, e uma UI que **não a conhece**. A correção não é redesenhar do zero: é **aplicar o sistema que já existe** (tokens, espaçamento, tipografia, ícones) com disciplina, e **deletar tudo que não serve** a essa aplicação. A spec `FUTIC-design-system-spec.md` formaliza isso; a rationale `FUTIC-redesign-rationale.md` aplica.