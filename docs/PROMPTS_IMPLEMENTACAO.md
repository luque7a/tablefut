# Prompts de Implementação — Projeto Tabletop Soccer (GDD v1.7)

> **Referências Obrigatórias:** `AGENTS.md` e `gdd_v1_7_projeto_tabletop_soccer.md`  
> **Guia de Uso:** Execute **1 prompt por vez** (preferencialmente em sessões limpas) e só avance para o próximo quando a suíte `godot --headless -s tests/run_tests.gd` passar 100%.

---

## Fase 0 — Setup do Projeto & Infra de Testes

### Prompt 1 — Bootstrap Godot 4 (`Compatibility`) + Runner *Headless*
```text
Leia `AGENTS.md` e `gdd_v1_7_projeto_tabletop_soccer.md`.
Crie a estrutura inicial do projeto Godot 4 neste repositório:
1. `project.godot` configurado com renderer `gl_compatibility` (Compatibility / WebGL), nome "Projeto Tabletop Soccer" e estrutura de pastas: `core_sim/`, `server/`, `client/`, `tests/`, `docs/` (copie ou referencie o GDD v1.7 sem alterar as regras).
2. Um runner de testes executável via CLI em modo headless (`godot --headless -s tests/run_tests.gd`) com funções simples de assert (`assert_true`, `assert_eq`, `assert_approx` usando `EPSILON = 1e-4`) e código de saída `0` em sucesso / `1` em falha.
3. Um teste smoke inicial provando que o runner executa e passa.
Escopo estrito: NÃO implemente simulação, skills, rede ou UI ainda. Entregue código 100% tipado (GDScript static typing) e execute o runner headless para provar que passa.
```

---

## Fase 1 — Núcleo Simulado *Sem Skills* (`core_sim/` Puro)

### Prompt 2 — Constantes, Dados do Grid `23×13` & Validador de Salary Cap (`310 pts`)
```text
Leia `AGENTS.md` e as Seções 3, 6.1–6.4 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente em `core_sim/` (GDScript puro com `RefCounted`/`Resource`, static typing, zero nós 3D):
1. `sim_constants.gd`: `EPSILON = 1e-4`, `FIXED_DT = 1.0 / 60.0`, limites do campo `[-0.5, 22.5] × [-0.5, 12.5]`, gol `y ∈ [3.5, 8.5]`, Grande Área, Pequena Área, marcas do pênalti `(3.0, 6.0)` / `(19.0, 6.0)`, kickoff `(11, 6)`, velocidades (`2.0 / 1.7 / 4.0 / 6.0`), *wind-ups* (`0.28 / 0.35 / 0.50`), pausa de domínio (`0.20s`), janela `FIS` (`0.20s`).
2. Modelos de dados (`MatchState`, `PlayerState`, `BallState`, `TeamPreset`, `TurnOrders`, `PhaseOrder`) + fórmulas explícitas `0–20 → campo` para os 7 atributos de linha (`MOV, PAS, POT, FIN, DRI, DEF, FIS`) e os 6 de goleiro (`MOV, ALC, FIR, PAS, POT, FIS`, incluindo `DEF_GK` e `DRI_GK`).
3. `preset_validator.gd`: valida Salary Cap global `310 pts`, curva progressiva `1/2/3/5`, teto `95 pts`/atleta, máx. `2` lendários (`18–20`), máx. `2` cópias da mesma skill no time, separação estrita de slots GK vs linha, formação inicial na própria metade e validação do preset de Escanteio Defensivo contra a zona de exclusão `≤ 2,5` casas.
Escreva testes headless em `tests/test_validator.gd` cobrindo casos válidos e todos os exploits bloqueados, e rode a suíte.
```

### Prompt 3 — Geometria Contínua (*Swept Intersection*) & Snap de Fim de Turno
```text
Leia `AGENTS.md` e as Seções 3 e 5.3 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente em `core_sim/sim_geometry.gd` (puro `Vector2`, `EPSILON = 1e-4`):
1. Interseção contínua de segmento (`P_{t-1} → P_t`) contra:
   - círculo (Zona de Interceptação, raio de recepção `≤ 0,35`, contato de *wind-up* `≤ 0,20`, passe alto do GK `1,5`);
   - segmento orientado (Zona de Defesa do GK perpendicular ao vetor do chute e recortada à Grande Área);
   - faixa orientada (Sombra de Bloqueio de `0,6` casa dentro de `2,5` casas do finalizador);
   - bordas do campo (`[-0.5, 22.5] × [-0.5, 12.5]`) distinguindo Gol (`y ∈ [3.5, 8.5]`), Linha de Fundo e Lateral.
2. Funções puras para Cone Cego Traseiro (`90°`, `±45°`), vetor espelhado de rebote/bloqueio e **Snap de Fim de Turno** (arredondamento `.5` em direção ao campo defensivo do atleta / `(11, 6)` para a bola + resolução de ocupação recuando apenas o 2º a chegar, com bola acompanhando o portador e fallback em cascata).
Escreva testes headless em `tests/test_geometry.gd` cobrindo tangências em `EPSILON`, *tunneling* a `12 casas/s`, gol vs linha de fundo e todos os empates de Snap. Rode a suíte.
```

### Prompt 4 — Loop de Turno (`1/60s`), `LMB` (2 Segmentos), Regra Pura do `RMB`, *Wind-up* & Carrinho
```text
Leia `AGENTS.md` e as Seções 4, 5.1, 5.3 e 5.4 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente o núcleo do tick `1/60s` em `core_sim/core_sim.gd` (ainda SEM skills):
1. Planejamento e validação de `LMB` (até 2 segmentos contínuos + ação terminal opcional) e `RMB` compartilhando o orçamento euclidiano de `MOV`.
2. Regra Pura do `RMB`: disparo condicionado ao fim da Fase 1 + gatilho do 1º movimento da bola (ou `t_roubo` se interrompido no *wind-up*), com pausa de domínio (`0,20s`) isolada no receptor, cancelamento limpo da Fase 2 sem gastar cooldown e suporte a turnos que começam com bola solta.
3. *Wind-ups* (`0,28s / 0,35s / 0,50s`) com roubo por contato `≤ 0,20` casa (corrida normal = posse limpa automática; carrinho = desvio fixo de `3,5` casas a `6,0 casas/s` na direção do carrinho), respeitando a diferença ortogonal (`1,0`) vs diagonal (`1,414`).
4. Duelo 1v1 determinístico (`DEF ≥ DRI`, Cone Cego `90°`, Marcação Dobrada máx. 2 defensores fora do cone cego, Fadiga de Drible `-3/-2/-1` conforme `FIS`), Zonas de Interceptação ignorando aliados, janela de `0,20s` de `FIS` em divididas e Carrinho built-in (`cd = 2` na semântica `N + cd`, sem upgrades).
Escreva testes headless em `tests/test_timeline.gd` provando cada janela de *wind-up* (ortogonal e diagonal), divididas de `0,20s`, Marcação Dobrada e Carrinho. Rode a suíte.
```

### Prompt 5 — Passes (`PAS`/`POT`), Finalização (`FIN` vs `FIR`), Impedimento, Bolas Paradas & Desempates
```text
Leia `AGENTS.md` e as Seções 4, 5.2, 5.3, 5.5 e 5.6 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Complete as regras de jogo (sem skills) em `core_sim/`:
1. Passes Rasteiro vs Alto: alcance confortável rasteiro por `PAS` (`min(10, 4 + 0,3×PAS)`), velocidade por `POT`, dispersão determinística via `turn_seed` nas 3 faixas (`≤4`, `4–10`, `>10`), distribuição de anéis (`1` casa uniforme; `2` casas `65%/35%`) e pouso parado.
2. Finalização & Goleiro: teste `FIN%` por distância euclidiana $d$ (erro segue trajetória desviada fora da meta), Sombra de Bloqueio (`2,5` casas espelhadas, prevalecendo GK na pequena área), Zona do GK (`2,8` casas, também defendendo desvios involuntários rumo à própria meta), decaimento de `FIN_efetivo`, Fura-Luva (`FIN_ef ≥ FIR + 10`), rebote determinístico (`2,0–4,0` casas a `6,0 casas/s`), encaixe limpo e goleiro-linha (`DEF_GK`/`DRI_GK`, carrinho desativando `ALC` até fim do bote).
3. Impedimento avaliado no início do turno (restrito a passes para frente e rebotes aliados; reset por passe/carrinho/interceptação limpa do defensor).
4. Bolas Paradas (Kickoff, Linha de Fundo → Tiro de Meta / Escanteio no canto mais próximo, Lateral em `y=0/12`, remoção de invasores da área no Tiro de Meta, zona de exclusão `≤ 2,5` casas, cobrança mínima automática em timeout, acréscimo único de Escanteio no fim do tempo).
5. Modos de desempate: Gol de Ouro (`3` turnos), **Pênaltis Táticos Geométricos** (`3,5` casas, `FIN%` + largura `0,85 × (1,0 + 0,08×ALC)`, timeout em `y = 6,0`) e Pênaltis Automáticos (salas personalizadas).
Escreva testes headless em `tests/test_match_rules.gd` cobrindo todas essas regras e rode a suíte completa.
```

### Prompt 6 — Amostragem `20 Hz` (`int16 ×1000`), Eventos Sub-Tick & *Hooks* de Skills
```text
Leia `AGENTS.md` e as Seções 7.2 e 8.1 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente em `core_sim/`:
1. `turn_recorder.gd` e `packet_codec.gd`: durante a simulação a `60 Hz`, registra amostras a `20 Hz` (a cada 3 ticks) com posições quantizadas em `int16` usando fator fixo **`×1000`** (`0,001` casa) + lista de eventos discretos contendo `tick`/`timestamp` sub-tick exato (`1/60s`), tipo de evento e posição exata (`int16 ×1000`).
2. `skill_hooks.gd`: interfaces/hooks limpos no `CoreSim` para futura extensão na Fase 3 (modificadores de trajetória curva Bézier, modificadores de atributo/raio por turno, gatilhos reativos de passe/perseguição e exceção de liberação de `RMB`) — **SEM implementar nenhuma das 21 skills ainda**.
3. Testes headless em `tests/test_serialization.gd` provando *roundtrip* `int16 ×1000` dentro de `0,001` casa, ordenação sub-tick de eventos e integridade de uma partida completa de 30 turnos + Gol de Ouro + Pênaltis Táticos rodando 100% headless. Rode toda a suíte.
```

---

## Fase 2 — Servidor `WSS`, Cliente *Greybox* (`Compatibility`) & *Sandbox* Offline

### Prompt 7 — Servidor Autoritativo `WSS` Multi-Sala + Modo Offline Local em Memória
```text
Leia `AGENTS.md` e as Seções 1, 7 e 8.2 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente em `server/` usando exclusivamente `WebSocket` (preparado para `WSS`/TLS, NUNCA `ENet`):
1. `match_room.gd` e `ws_server.gd`: servidor headless Godot 4 multi-sala que gerencia instâncias isoladas de `CoreSim`, trava presets pré-matchmaking, valida integralmente ordens server-side (`MOV` euclidiano, cooldowns `N + cd`, filtro *Voleio*, mira `y ∈ [3,5; 8,5]`, zona de exclusão `≤ 2,5`, metade inicial), mantém sigilo até ambos confirmarem ou o relógio zerar (`25s + 60s` banco), sorteia `turn_seed` criptográfica pós-lock e transmite o pacote `20 Hz` + eventos.
2. Resiliência: token de sessão para reconexão (`60s`), `1` pausa técnica automática de até `45s` por jogador por partida em queda de conexão, cobrança mínima em timeout de bola parada, regra de AFK (`2` avisos / `3` W.O.) e *snapshot* de reconexão contendo o histórico de pacotes `20 Hz` + eventos para replays.
3. `local_match_host.gd`: adaptador local em memória usando a mesma interface de mensagens do servidor, exclusivo para o Modo Treino Offline (*Sandbox* e Bots).
4. Testes headless de protocolo (simulação de 2 clientes virtuais contra `match_room.gd` testando sigilo, rejeição de cheat de `MOV`/`310 pts`, pausa de `45s` e reconexão). Rode toda a suíte.
```

### Prompt 8 — *Greybox* 3D (`Compatibility` WebGL), Player `20 Hz` & Controles Web-Safe
```text
Leia `AGENTS.md` e as Seções 2, 3 e 8.2 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente o cliente *greybox* em `client/` (renderer `Compatibility`, assets geométricos simples, ZERO assets 3D finais ainda):
1. `pitch_view.gd`: renderiza o campo `23×13` (`[-0,5; 22,5] × [-0,5; 12,5]`), marcações de Grande Área, Pequena Área, Gol de `5` casas e 12 peças + bola. Valide iluminação e sombras no renderer `Compatibility`.
2. `camera_rig.gd`: Câmera Tática 3D inclinada + alternância instantânea para Vista *Top-Down* (`V`).
3. `playback_controller.gd`: consome pacotes `20 Hz` (`int16 ×1000`) + eventos sub-tick com interpolação suave (Hermite/Catmull-Rom) e suporte a velocidade normal / *slow-motion*, sem rodar física local.
4. `input_controller.gd`: controles Web-safe — `LMB` (seleção + até 2 segmentos em L + ação terminal Fase 1), `RMB` / `Shift+LMB` (Fase 2, suprimindo menu de contexto no Web), `F` (toggle Rasteiro/Alto), `R` (Carrinho), `Ctrl+Z`/`Backspace`, `Esc`/`X`/clique fora e `Enter` (confirmar turno).
Garanta que o projeto abre sem erros em modo headless/editor e que todos os testes anteriores continuam passando.
```

### Prompt 9 — Overlays Hierarquizados (*Z-Order*), *Ghost Preview* & Modo *Sandbox*
```text
Leia `AGENTS.md` e as Seções 1, 2 e 8.2 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Adicione ao cliente *greybox* (`client/`):
1. `tactical_overlays.gd`: respeitando o *Z-Order* do GDD — setas de 2 fases (opacidade `35%` inativos / `100%` selecionado e alvos), Zona do GK, Zona de Exclusão (`≤ 2,5`), Zona de Interceptação + Sombra de Bloqueio sutis (`~15%`), indicador `DEF vs DRI`, Círculo de Dispersão + %, indicador de **`FIN%` + desfecho projetado contra o GK (`Encaixe / Rebote / Fura-Luva`)**, vetor do Carrinho (`3,5` casas), bandeira local de impedimento e tecla `Espaço` (espiar linha de impedimento + expandir cooldowns).
2. `ghost_preview.gd` (`G`, toggle): executa `CoreSim` localmente apenas com as ordens do próprio time em trajetória nominal (`100%` no alvo), com rótulo visual explícito **"Ghost Preview (sem adversário)"** e alertas de adjacência diagonal.
3. `sandbox_mode.gd`: Modo Treino *Sandbox* rodando sobre `local_match_host.gd` (sem relógio, arrastar/posicionar atletas e bola livremente, alternar controle de ambos os times ou bonecos estáticos, botão de reset instantâneo de lance/escanteio).
Rode a suíte de testes headless para garantir zero regressões.
```

---

## Fase 3 — Customizador (`310 pts`), 21 Skills em 5 Ondas & Bots Roteirizados

### Prompt 10 — Menu de Customização (`310 pts`), 3 Presets & Trava Pré-Matchmaking
```text
Leia `AGENTS.md` e as Seções 6.1–6.4 e 7.1 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente a tela de customização pré-partida e persistência local/remota básica:
1. Editor de Clube (nome, cores/uniforme, escudo simples) e nomes livres dos 6 atletas.
2. Distribuidor de `310 pts` usando `preset_validator.gd` (mostrando em tempo real o efeito convertido de cada ponto em `MOV`, `PAS`, `POT`, `FIN`, `DRI`, `DEF`, `FIS`, `ALC`, `FIR`, teto `95 pts`/atleta e limite de `2` lendários).
3. Editor visual de formação inicial (própria metade) + presets de **Escanteio Ofensivo** e **Escanteio Defensivo** (bloqueando posicionamento dentro de `≤ 2,5` casas).
4. Até `3` presets salvos em JSON + duplicação + código de importação/exportação compartilhável, e trava de preset antes de entrar na fila PvP (revelação total apenas no kickoff).
Inclua testes headless de serialização/import/export e validação de presets.
```

### Prompt 11 — Skills Onda 1: Ataque & Finalização (5 Skills) + Simulação Bot vs Bot
```text
Leia `AGENTS.md` e a Seção 6.5 (Ataque & Finalização) do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente nos hooks de `core_sim/` e integre à HUD (`Q/W/E`) apenas a **Onda 1 (5 skills)**:
1. `Voleio / Chute de Primeira` (`14 pts`, `cd = 4`)
2. `Chute Colocado (Curva)` (`18 pts`, `cd = 4`, Bézier `flecha = min(1,6, 0,20×d)`, GK orientado pela corda `origem → mira`)
3. `Cavadinha` (`15 pts`, `cd = 4`, `65%` velocidade, ignora Sombra de Bloqueio, interceptável apenas dentro da Pequena Área respeitando `FIN_ef vs FIR`)
4. `Bombeta` (`12 pts`, `cd = 4`, parado, *wind-up* `0,50s`, `+4 FIN` até teto `22` + `+20%` velocidade)
5. `Corte Seco / Finta` (`15 pts`, `cd = 4`, `+8 DRI` + esquiva carrinhos inclusive durante *wind-up*)
Escreva testes unitários headless para cada skill e um script headless de simulação `tests/sim_balance_wave1.gd` rodando 50 turnos/jogos bot vs bot comparando taxa de gols com e sem Onda 1. Rode tudo e reporte os números.
```

### Prompt 12 — Skills Onda 2: Mobilidade & Armação (5 Skills) + Validação
```text
Leia `AGENTS.md` e a Seção 6.5 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente a **Onda 2 (5 skills)** nos hooks de `core_sim/` e UI de mira:
1. `Arrancada` (`12 pts`, `cd = 3`, `+2 MOV`, não acumula com Carrinho)
2. `Lançamento Cirúrgico` (`15 pts`, `cd = 4`, `+15%` com teto rígido `50%` acima de `10` casas, círculo `2 → 1` casa)
3. `Passe de Trivela` (`15 pts`, `cd = 4`, Bézier `flecha = min(1,5, 0,25×d)`, lateral em `y < -0,5` ou `y > 12,5`)
4. `Passe em Profundidade` (`12 pts`, `cd = 4`, `+30%` velocidade em passe rasteiro)
5. `Toca e Passa` (`14 pts`, `cd = 4`, exceção documentada à Regra Pura do `RMB`: libera imediatamente após *wind-up* com `+2` casas)
Escreva testes headless para todas as 5 skills (incluindo o teto de `50%` acima de `10` casas e lateral da *Trivela*) e rode o comparativo bot vs bot.
```

### Prompt 13 — Skills Onda 3: Controle & Defesa Reativa (4 Skills) + Validação
```text
Leia `AGENTS.md` e a Seção 6.5 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente a **Onda 3 (4 skills)** em `core_sim/` e fluxo de mira na HUD:
1. `Domínio Orientado` (`12 pts`, `cd = 3`, elimina pausa de domínio `0,20s`)
2. `Parede / Pivô` (`10 pts`, `cd = 3`, `+6 FIS` + proteção lateral/traseira inclusive durante *wind-up*, vulnerável só ao cone frontal `90°`)
3. `Antecipação` (`15 pts`, `cd = 4`, `3` no não-disparo; segmento `3 × 1,0`, disparo a `4,0 casas/s` em pé se alcançável, armada em Fase 1 e 2)
4. `Marcação Cerrada` (`12 pts`, `cd = 4`, `3` no não-disparo; `≤ 2` casas na saída, `+1` casa de dispersão, `75%` em rasteiros precisos, sem bola parada e sem acumular)
Escreva testes headless provando o cooldown reduzido (`N + 3`) em não-disparo, proteção de *Parede / Pivô* no *wind-up* e *Antecipação* inalcançável. Rode toda a suíte.
```

### Prompt 14 — Skills Onda 4: Defesa Física (3 Skills) + Validação
```text
Leia `AGENTS.md` e a Seção 6.5 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente a **Onda 4 (3 skills)** em `core_sim/` e UI:
1. `Espelhamento` (`15 pts`, `cd = 4`, *homing* em alvo `≤ 4` casas com *lead*, deslocamento lateral `0,35` casa, ignora cone cego em fuga reta a `≤ 0,5` casa, para no ponto do passe se soltar a bola)
2. `Jogo de Corpo` (`12 pts`, `cd = 3`, empurrão perpendicular `1,0` casa com `FIS ≥` rival, clampado ao campo `[-0,5; 22,5] × [-0,5; 12,5]`, retomando trajeto restante; empate em choque duplo anula)
3. `Bote Limpo` (`12 pts`, `cd = 4`, `+4 DEF` e `+0,35` casa no raio da Zona de Interceptação no turno)
Escreva testes headless cobrindo *Espelhamento* com mudança de direção e saída em passe, *Jogo de Corpo* na borda do campo e *Bote Limpo*. Rode toda a suíte.
```

### Prompt 15 — Skills Onda 5: Goleiro (4 Skills) + Simulação Completa de Balanceamento
```text
Leia `AGENTS.md` e a Seção 6.5 (Skills de Goleiro) do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente a **Onda 5 (4 skills exclusivas de goleiro)** em `core_sim/` e UI:
1. `Ponte / Defesa Elástica` (`18 pts`, `cd = 4`, `+30%` na largura da Zona do GK com teto absoluto `3,4` casas)
2. `Reposição Relâmpago` (`12 pts`, `cd = 3`, Fase 1 → Fase 2 apenas em recuo ou encaixe limpo, sem suprimir rebote; remove `0,20s`, `-50%` *wind-up*, `+25%` velocidade)
3. `Saída de Líbero` (`12 pts`, `cd = 4`, `+2 MOV` e `+5 DEF_GK` fora da área)
4. `Lançamento Teleguiado` (`12 pts`, `cd = 4`, `+15%` com teto `50%` acima de `10` casas e círculo `2 → 1` casa)
Escreva testes headless para todas as 4 skills (incluindo interação *Chute Colocado* `1,6` vs *Ponte* `1,7` e proibição de skills de linha no GK) e rode uma bateria headless de 100 jogos bot vs bot com todas as 21 skills habilitadas, emitindo relatório de taxa de uso e vitórias.
```

### Prompt 16 — Bots Roteirizados, Tutorial Interativo & Matchmaking MMR
```text
Leia `AGENTS.md` e as Seções 1, 7.1 e 8.3 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Implemente:
1. `bots/`: 3 perfis de **bots roteirizados** (Defensivo/Contra-ataque, Posse/Tiki-Taka e Pressão/Goleiro-Linha) que geram `TurnOrders` válidas para o Modo Treino offline (`local_match_host.gd`).
2. `tutorial/`: 3 lições interativas jogáveis sobre o *Sandbox* (Lição 1: `LMB` em 2 segmentos + `RMB`; Lição 2: Duelo `DEF vs DRI` + Carrinho + *Wind-up*; Lição 3: Impedimento + Dispersão + `FIN%` vs `FIR`).
3. `server/matchmaking.gd` e persistência simples (SQLite/JSON no servidor): fila ranqueada por MMR com trava de preset pré-fila e criação de salas privadas por código com regras configuráveis.
Rode testes headless validando que os 3 bots sempre geram ordens legais (passando 100% na validação server-side) e que o matchmaking pareia sem vazar presets antes do kickoff.
```

---

## Fase 4 — Vertical Slice Diorama 3D, Replays & Polimento

### Prompt 17 — Visual Diorama 3D (`Compatibility`), Animações & Replays Cinematográficos
```text
Leia `AGENTS.md` e as Seções 2 e 8.4 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Eleve o *greybox* em `client/` para o **Vertical Slice Diorama 3D** mantendo compatibilidade total com o renderer `Compatibility` (WebGL) e sem tocar em `core_sim/`:
1. Cenário diorama 3D estilizado (estádio/mesa miniatura, gramado com shader de faixas/corte, arquibancadas leves, iluminação direcional + sombras otimizadas para WebGL).
2. Miniaturas 3D estilizadas dos atletas com cores/uniforme do clube e máquina de animação sincronizada com os eventos sub-tick (`idle`, `run`, `dribble`, `windup`, `pass`, `shoot`, `receive_pause_020s`, `slide_tackle`, `gk_dive`).
3. Sistema de **Replays Cinematográficos** reproduzindo diretamente o histórico de pacotes `20 Hz` + eventos em *slow-motion* com câmera dinâmica em gols, defesas difíceis e carrinhos salvadores.
Valide performance no renderer `Compatibility` e confirme que todos os testes headless do `core_sim/` continuam passando.
```

### Prompt 18 — Áudio/SFX Tático, Polimento de UX & Validação de Export Desktop + Web
```text
Leia `AGENTS.md` e as Seções 2, 7.3 e 8.4 do `gdd_v1_7_projeto_tabletop_soccer.md`.
Finalize o polimento e a entrega multiplataforma:
1. Sistema de Áudio/SFX tático vinculado aos eventos sub-tick (apito, toque na bola, *wind-up*, carrinho, trave, defesa/rebote, comemoração de gol, ticks finais do relógio `25s`, aviso de pausa técnica de `45s`).
2. Polimento da HUD (transição suave de fases, feedback claro de reconexão/pausa, telas de fim de partida e estatísticas).
3. Configuração dos presets de exportação Godot 4 para **Desktop (Windows/Linux)** e **Web (WebAssembly + `Compatibility` + `WSS`)**, verificando supressão de menu de contexto no `RMB`, atalhos `F`/`X`/`Espaço`/`V` no navegador e execução completa da suíte de testes headless.
```
