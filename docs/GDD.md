# Game Design Document (GDD) — Projeto Tabletop Soccer (Título Provisório)

> **Versão:** 1.7 (Regras de Borda Fechadas, Calibração FIN/PAS, Pênaltis Geométricos & Protocolo 20 Hz)  
> **Status:** Especificação Base para Protótipo  
> **Engine / Plataforma Alvo:** Godot 4 (Desktop / Steam, com exportação Web opcional)  
> **Gênero:** Futebol Tático 6v6 em Turnos Simultâneos (*WeGo*) sobre Grid

---

## Resumo de Alterações (v1.6 → v1.7)

* **Linha de Fundo, Bolas Paradas & Snap:** Especificada saída pela Linha de Fundo ($x < -0{,}5$ ou $x > 22{,}5$ fora do gol) com último toque e canto mais próximo; cobrança mínima automática em timeout de bola parada; posicionamento exato do cobrador de Lateral (`y = 0` ou `12`), remoção de invasores da Grande Área no Tiro de Meta e validação de *Escanteio Defensivo* contra a zona $\le 2{,}5$ casas; desempate de `.5` no Snap e acompanhamento da bola pelo portador recuado.
* **Impedimento, *Voleio* & Timeline:** Restaurada restrição a **passes para frente** no impedimento + critério objetivo de "toque intencional defensivo" (passe/carrinho/interceptação limpa); unificada distância $d$ como distância euclidiana ao ponto de mira; exigido *Voleio* mesmo com condução na Fase 2 após passe direto; pausa de `0,20s` isolada no receptor; pré-agendamento condicional em turno com bola solta; raio de recepção (`≤ 0,35` casa) e defesa do goleiro contra desvios involuntários rumo à própria meta.
* **Balanceamento (`FIN`/`PAS`/`POT`), Pênaltis & Skills:** Fura-Luva calibrado para **`FIN_ef ≥ FIR + 10`** e *Bombeta* para **`+4 FIN` (teto `22`, `cd = 4`)**; **Pênaltis Táticos** migrados para a **geometria contínua real** (`3,5` casas, `FIN%` + largura contínua de `ALC`, sem degrau em `ALC 16`); alcance confortável rasteiro ($\min(10,\; 4 + 0{,}3 \times \text{PAS})$) movido para **`PAS`**; proibição explícita de goleiro equipar skills de linha; calibradas *Chute Colocado* (`flecha min(1,6, 0,20×d)`), *Reposição Relâmpago* (só em recuo/encaixe limpo), não-disparo de *Antecipação*/*Marcação Cerrada* (`cd = 3`), *Toca e Passa* (`14 pts / cd = 4`) e *Arrancada* (`12 pts / cd = 3`).
* **UX, Rede `20 Hz` & Roadmap:** Relógio Ranqueado ajustado para **`25s` fixos + `60s` de banco** + **`1` pausa técnica automática de até `45s`** na desconexão; controles Web-safe (`F` no passe alto, `X`/clique fora além do `Esc`, fluxo de mira de skills e *Ghost Preview* nominal); quantização `int16` fixada (`×1000`), **timestamp/sub-tick + posição exata nos eventos**, interpolação Hermite/Catmull-Rom em *slow-motion*, validação server-side completa + `WSS` + token, exceção documentada de servidor local em memória para *Sandbox*/Bots offline, e adição de matchmaking por MMR, persistência de presets, *hooks* limpos e runner de testes *headless* ao Roadmap.

---

## 1. Visão Geral & Pilares de Design

Um jogo de futebol tático PvP fortemente inspirado em *Tabletop Soccer*, no qual dois jogadores controlam suas equipes simultaneamente em turnos sobre um grid, evoluindo a fórmula original com **gráficos 3D diorama modernos**, **goleiro totalmente controlável**, **planejamento em duas fases (`LMB` / `RMB`)**, **skills com cooldown em turnos** (em vez de cargas finitas), **fim do meta de lançamento longo + chute de primeira garantido** e **regras transparentes ("no bullshit")**.

### Pilares de Design

1. **Clareza Total ("No Bullshit"):** Posicionamento e duelos determinísticos, com aleatoriedade sempre exibida antes de confirmar e restrita a passes de risco e precisão de finalização.
2. **Simultaneidade Dinâmica em 2 Fases (*WeGo*):** Ambos os jogadores planejam suas jogadas em segredo dentro do relógio configurado usando comandos 100% manuais (sem piloto automático) e assistem à resolução contínua e sincronizada ganhar vida sem cortes abruptos.
3. **Expressão Tática & Liberdade de Elenco:** Goleiro controlável (inclusive como goleiro-linha), formações livres salvas em presets (incluindo escanteios ofensivos e defensivos) e **Salary Cap global de 310 pontos** com escala `0–20`, custo progressivo e travas anti-exploit.
4. **Habilidades Táticas sem Desperdício:** Skills equipáveis funcionam por **cooldown individual em turnos**, premiando o timing e a leitura do adversário sem punir o jogador com habilidades que "acabam" na partida.
5. **Visual Tátil de Miniatura Moderna:** Saltar de um visual *barebones* para um **diorama 3D estilizado** com iluminação rica, gramado tátil, bonecos expressivos e replays cinematográficos, sem poluição visual excessiva sobre o campo.

### Público e Modos de Jogo

* **Modo Principal — PvP Online ao Vivo:** Partidas com planejamento simultâneo em segredo.
  * **Preset Oficial Ranqueado (Fixo):** `2 tempos × 15 turnos` (`30` turnos totais), relógio de **`25s` fixos por turno + `60s` de banco de reserva por tempo**, matchmaking por MMR e critério de desempate único: **`1` bloco de Gol de Ouro (`3` turnos) → se seguir empatado, Pênaltis Táticos no Grid (`10s` por cobrança)**.
  * **Salas Personalizadas:** Duração, relógio e desempate configuráveis (**Empate**, **Gol de Ouro**, **Pênaltis Táticos no Grid** ou **Pênaltis Automáticos**, podendo encadear **Gol de Ouro → Pênaltis**).
  * **Anti Counter-Pick & Visibilidade:** Na fila ranqueada, o **preset é travado antes de entrar no matchmaking** (em salas privadas, escolha simultânea às cegas antes de iniciar), com **revelação total de atributos e skills de ambos os times no kickoff**.
* **Modo Secundário — Treino Offline (*Sandbox* + Bots):**
  * Executa uma instância **local em memória** do servidor `CoreSim` no cliente (exceção explícita à regra de autoridade PvP).
  * **Modo *Sandbox*:** Sem relógio, com posicionamento livre da bola e dos atletas, opção de controlar ambos os times ou fixar bonecos estáticos de marcação, e botão de **reset instantâneo de lance/escanteio** para testar ângulos, dispersão e *wind-ups*.
  * **Treino contra Bots / IA:** Começando com **bots roteirizados** por comportamento tático (progredindo para IA completa) para validar presets, formações e gestão de cooldowns antes de entrar no PvP.

---

## 2. Direção Visual, Câmera, Controles & UX Tática

### Direção de Arte (3D Diorama / Miniatura Moderna)

* **Estética:** Campo apresentado como um estádio/mesa diorama 3D estilizado de alta fidelidade — gramado com textura e cortes visíveis, iluminação marcante, sombras suaves e atletas estilizados como miniaturas expressivas com animações fluidas de corrida, passe, domínio, carrinho e defesa.
* **Câmera Principal (Tática 3D):** Câmera elevada e levemente inclinada que oferece leitura limpa das **23×13 casas** do grid, ângulos de passe e profundidade.
* **Câmera Superior (*Top-Down* / Vista por Cima):** Alternância livre com 1 tecla (`V`) durante o planejamento para leitura geométrica exata de linhas, distâncias e alinhamento de impedimento sem distorção de perspectiva.
* **Câmera de Replay Cinematográfico:** Ativada automaticamente em gols e grandes lances (defesas difíceis, carrinhos salvadores), destacando o visual 3D do jogo.

### Mapeamento Explícito de Controles (Desktop & Web)

* **`LMB` (Botão Esquerdo):**
  * Clique simples sobre um atleta aliado = seleciona o atleta.
  * Clique/arraste sobre o campo com atleta selecionado = define o 1º segmento de movimento e/ou ação terminal da **Fase 1**.
  * Segundo clique em outro ponto dentro do `MOV` restante = cria a dobra em L (`2º` segmento contínuo da Fase 1).
* **`RMB` (Botão Direito) ou `Shift + LMB`:** Define ação da **Fase 2** do atleta selecionado *(o canvas Web suprime o menu de contexto padrão do navegador)*.
* **Seletor Contextual de Ação:** Cursor sobre espaço vazio = Corrida/Condução; sobre companheiro/espaço com modificador de altura (**`F`** ou botão de toggle Rasteiro/Alto na HUD) = Passe; sobre o **vão contínuo do gol ($y \in [3{,}5,\; 8{,}5]$)** = Chute.
* **`Q` / `W` / `E` (Fluxo de Mira de Skills):** Preparam respectivamente a Skill 1, 2 ou 3 do atleta selecionado:
  * *Skills imediatas* (*Arrancada*, *Corte Seco*, *Ponte*, etc.): ativam no turno atual ao pressionar.
  * *Skills vetoriais* (*Antecipação*): solicitam `2` pontos de clique no grid para traçar o segmento.
  * *Skills de curva* (*Chute Colocado*, *Passe de Trivela*): alternam o lado da curva com `F` ou posição lateral do cursor ao mirar.
  * *Skills de alvo* (*Marcação Cerrada*, *Espelhamento*): solicitam clique sobre o oponente alvo.
* **`R`:** Prepara o **Carrinho** built-in para a fase atual.
* **`V`:** Alterna entre Câmera Tática 3D e Vista *Top-Down*.
* **`Espaço` (Segurar):** Espia a **Linha de Impedimento** no gramado e expande temporariamente os detalhes de **cooldowns** dos 12 atletas *(compatível com Web)*.
* **`G` (Toggle / HUD):** Ativa/desativa o ***Ghost Preview* da Timeline (sem ações do adversário)** — simulação fantasma local com **trajetória nominal (`100%` no ponto mirado)** mostrando exclusivamente os movimentos do próprio time, o tempo estimado do gatilho da Fase 2, alertas de adjacência diagonal e exibição visual do círculo de dispersão / `FIN%` no destino, rotulada explicitamente como projeção sem oponente.
* **`Ctrl + Z` / `Backspace`:** Desfaz a última ordem (remove a Fase 2 antes da Fase 1 do atleta selecionado).
* **`Esc` / `X` / Clique em espaço vazio (sem mira ativa):** Limpa seleção atual *(duplo `Esc`/`X` limpa todas as ordens do atleta selecionado; `X` e clique fora garantem compatibilidade total em Web fullscreen onde `Esc` sai da tela cheia)*.
* **`Enter`:** Confirma e trava o turno.

### Overlays Táticos & Hierarquia Visual (*Z-Order* e *Desclutter*)

1. **Setas de Movimento em 2 Cores (Opacidade Dinâmica):**
   * **Fase 1 (`LMB`):** Seta sólida (com até 1 dobra em L) na cor primária do time (execução imediata em $t = 0{,}0\text{s}$).
   * **Fase 2 (`RMB`):** Seta em cor contrastante/tracejada (execução após o gatilho da Fase 2).
   * Atletas não selecionados exibem setas em **opacidade reduzida (`~35%`)**, acendendo em **`100%`** apenas o atleta selecionado e os envolvidos diretamente na linha de passe dele.
2. **Hierarquia na Área (*Z-Order* de Sobreposição):**
   * *Camada 1 (Base):* **Zona de Defesa do Goleiro** (projeção sutil no gramado escalada pela distância do chute mirado).
   * *Camada 2:* **Zona de Exclusão ($\le 2{,}5$ casas)** em bolas paradas (apenas durante cobrança).
   * *Camada 3:* **Zona de Interceptação** e **Sombra de Bloqueio** — sutis por padrão (`~15%` de opacidade), destacando-se com nitidez apenas ao selecionar o atleta ou cruzar uma trajetória de passe/chute perto do defensor.
   * *Camada 4 (Topo):* **Indicador de Vantagem 1v1 (`DEF vs DRI`)**, **Círculo de Dispersão & % de Conexão**, **% de Precisão de Finalização (`FIN`) + desfecho projetado contra o goleiro (`Encaixe / Rebote / Fura-Luva`)** ao mirar no gol, **Vetor de Desvio do Carrinho (`3,5` casas)** e **Ghost Preview (sem adversário)**.
3. **Impedimento Implícito com Auxílio Local:** A linha de impedimento não fica desenhada permanentemente. O jogo exibe uma pequena bandeira junto ao pé do atacante irregular apenas ao selecioná-lo/mirá-lo, podendo ser inspecionada a qualquer momento segurando `Espaço` ou alternando para *Top-Down* (`V`).
4. **Cooldowns Compactos:** Exibem pontos/barras coloridas discretas na base do atleta; passar o mouse ou segurar `Espaço` revela ícones e turnos restantes.

---

## 3. Campo, Grid 23×13 & Métrica Espacial

### Coordenadas e Dimensões Exatas do Grid

Cada casa possui largura e altura iguais a **`1,0` unidade**, com centros nos números inteiros e bordas em `±0,5`:
* **Limites do Campo:** **`x ∈ [-0,5; 22,5]`** (`23` colunas) e **`y ∈ [-0,5; 12,5]`** (`13` linhas).
* **Eixos de Referência:** Linha de meio-campo em **`x = 11,0`**; eixo longitudinal central em **`y = 6,0`**; ponto central de *Kickoff* em **`(11, 6)`**.
* **Linhas Laterais:** A bola sai em Lateral se ultrapassar **`y < -0,5` ou `y > 12,5`**.
* **Linhas de Fundo:** A bola sai pela Linha de Fundo se ultrapassar **`x < -0,5` ou `x > 22,5`** fora do vão do gol ($y \notin [3{,}5,\; 8{,}5]$):
  * **Último toque do ataque** → **Tiro de Meta** para a defesa.
  * **Último toque da defesa ou goleiro** → **Escanteio** para o ataque no canto mais próximo (`(0, 0)` / `(0, 12)` ou `(22, 0)` / `(22, 12)` conforme $y_{\text{saída}} \le 6{,}0$ vs $y_{\text{saída}} > 6{,}0$).

| Elemento do Campo | Coordenadas / Medidas | Observação |
| :--- | :--- | :--- |
| **Grid Total** | `23 × 13` casas (`x ∈ [-0,5; 22,5]`, `y ∈ [-0,5; 12,5]`) | Centros inteiros `x: 0..22`, `y: 0..12`; simetria exata nos dois eixos. |
| **Linha de Gol (Esq. / Dir.)** | **Borda externa em $x = -0{,}5$ e $x = 22{,}5$**; vão contínuo de **`5,0` casas em $y \in [3{,}5,\; 8{,}5]$** | 100% alinhado à Pequena Área; mira contínua ao longo das `5,0` casas. |
| **Grande Área** | **`4 × 9` casas** (`x ∈ [-0,5; 3,5]` e `[18,5; 22,5]`; `y ∈ [1,5; 10,5]`, centros `x: 0..3` / `19..22`, `y: 2..10`) | Espaço amplo para posicionamento do goleiro, Sombra de Bloqueio e recuos. |
| **Pequena Área** | **`2 × 5` casas** (`x ∈ [-0,5; 1,5]` e `[20,5; 22,5]`; `y ∈ [3,5; 8,5]`, centros `x: 0..1` / `21..22`, `y: 4..8`) | Alinhada exatamente às `5` casas do gol; referência visual para *Cavadinha*. |
| **Marca do Pênalti** | **`(3,0; 6,0)`** (esq.) e **`(19,0; 6,0)`** (dir.) | Exatas **`3,5` casas** da linha de gol ($x = -0{,}5$ / $22{,}5$). |
| **Kickoff (Saída de Bola)** | Cobrador em **`(11, 6)`**; aliados na própria metade; adversários na própria metade a raio $\ge 2{,}0$ casas de `(11, 6)` | **Início e Gol de Ouro:** sorteio via `turn_seed`. **Pós-gol:** time que sofreu o gol. **2º tempo:** time que não deu o kickoff inicial. |

### Métrica Contínua, Snap de Fim de Turno & Velocidades Base

* **Planejamento no Grid, Execução Euclidiana Contínua:** Os destinos de movimento dos atletas encaixam (*snap*) nos centros inteiros; a mira de finalização desliza continuamente em $y \in [3{,}5,\; 8{,}5]$. A simulação executa trajetórias em coordenadas contínuas (`Vector2`) usando distância euclidiana ($\sqrt{\Delta x^2 + \Delta y^2}$).
* **Regra Única de Snap no Fim do Turno:** Ao concluir a resolução de qualquer turno (sem evento de pausa que reposicione o jogo), **todos os atletas e a bola encaixam suavemente ao centro da casa inteira mais próxima** dentro do grid válido (`x: 0..22`, `y: 0..12`). Em coordenadas exatamente em `.5`, o arredondamento empurra deterministicamente em direção ao próprio campo defensivo do atleta (para a bola: em direção ao centro `(11, 6)`). Em seguida, aplica-se a regra determinística de desempate de ocupação (Seção 5.3).
* **Velocidades & Pausa de Domínio:**
  * **Corrida sem bola:** **`2,0 casas/s`** (`100%` da velocidade de referência).
  * **Condução com bola:** **`1,7 casas/s`** (`85%` da velocidade sem bola).
  * **Carrinho:** **`4,0 casas/s`** (`200%` da velocidade sem bola).
  * **Bola Espalmada / Rebatida:** **`6,0 casas/s`** (padrão fixo para rebotes do goleiro e desvios de carrinho).
  * **Pausa de Domínio:** Ao receber um passe (sem ação de primeira na Fase 2), **apenas o receptor** sofre pausa natural de **`0,20s`** antes de iniciar condução (eliminada por ***Domínio Orientado***).

### Formações e Elenco

* **Tamanho do Elenco:** **6v6 (5 jogadores de linha + 1 goleiro)**.
* **Posicionamento Inicial:** Livre na própria metade do campo (`x: 0..10` ou `12..22`, salvo o cobrador do Kickoff em `(11, 6)`), salvo em cada preset, além de formações dedicadas de **Escanteio (Ataque e Defesa)**.
* **Ritmo de Transição:** `~2–3` turnos para cruzar o campo em posse organizada.

---

## 4. Fluxo da Partida, Sistema de 2 Fases & Resolução

### Estrutura da Partida (Configurável)

* **Duração:** Configurável na criação da partida (`10`, `12`, `15` ou `20` turnos por tempo — **padrão ranqueado: `2 × 15` turnos**).
* **Relógio de Planejamento:** Configurável entre **tempo fixo por turno** (`25–30s`) ou **banco de tempo** (**padrão ranqueado: `25s` fixos + `60s` de reserva por tempo**).
* **Controle 100% Manual:** Sem piloto automático; atletas sem comando permanecem parados na casa atual *(em bolas paradas, timeout aciona cobrança mínima automática — ver Seção 5.6)*.
* **Semântica Exata de Cooldowns:** Regra única **"usada/aplicada no turno `N` → disponível novamente no turno `N + cd`"**. Exemplos: `cd = 2` bloqueia o turno `N + 1` e libera em `N + 2`; `cd = 3` bloqueia `N + 1` e `N + 2`, liberando em `N + 3`; `cd = 4` bloqueia `N + 1`, `N + 2` e `N + 3`, liberando em `N + 4`.
* **Intervalo & Último Turno:**
  * **Intervalo:** Entre o 1º e o 2º tempo, todos os cooldowns de skills e carrinhos são **zerados**, com retorno à formação inicial e kickoff do time que não deu a saída inicial.
  * **Fim de Tempo:** Gol, Impedimento, Lateral ou Tiro de Meta no último turno encerram o tempo imediatamente ao fim da jogada. **Exceção:** **Escanteio** na última jogada concede **no máximo `1` turno extra de acréscimo** para a cobrança (que decrementa cooldowns normalmente `N + 1`; se esse acréscimo gerar outro escanteio ou saída, o tempo encerra).

### Planejamento em Duas Fases (`LMB` / `RMB`)

Cada atleta compartilha um **único orçamento de `MOV`** para todo o turno e pode planejar até **2 fases**:
* **Composição da Fase 1 (`LMB`):** Executada imediatamente a partir de $t = 0{,}0\text{s}$. Comporta até **`2` segmentos contínuos** de corrida/condução (curva em L sem aguardar gatilho de bola) + **`1` ação terminal de bola opcional** (passe ou chute).
* **Composição da Fase 2 (`RMB` / `Shift+LMB`):** Ação encadeada após o gatilho (até `1` segmento de movimento + `1` ação terminal opcional).
* **Orçamento Compartilhado de `MOV`:** A soma da distância euclidiana percorrida na Fase 1 (1 ou 2 segmentos) e na Fase 2 nunca ultrapassa o `MOV` do atleta naquele turno (salvo bônus explícitos de skill como *Arrancada* ou *Toca e Passa*).
* **Regra do Chute na Fase 2 (Filtro de *Voleio*):**
  * Qualquer atleta pode usar a Fase 2 para correr, conduzir ou dar um **passe de primeira**.
  * **Qualquer finalização ao gol na Fase 2 por um atleta que recebeu um passe direto no mesmo turno** (com ou sem condução prévia na Fase 2) exige obrigatoriamente ***Voleio / Chute de Primeira*** (opção bloqueada na UI caso não a possua).
  * Se o atleta **já começou o turno com a posse** na Fase 1 e apenas conduziu para chutar na Fase 2, pode finalizar normalmente sem *Voleio*.
  * **Rebotes Soltos:** Chutes em bolas soltas oriundas de **rebote do goleiro ou desvio de bloqueio** dentro da área **não** exigem *Voleio*.

### Ciclo de Resolução na Timeline (Regra Pura do `RMB` & Duração Livre)

1. **Início do Turno:** Calcula a Linha de Impedimento fixa (e a elegibilidade inicial de cada atacante) e libera cooldowns que atingiram `N + cd`.
2. **Planejamento Simultâneo:** Jogadores enviam ordens em segredo até confirmar ou esgotar o relógio.
3. **Execução em Timeline Sincronizada (Sem Teto Artificial):**
   * A animação **dura o tempo necessário** para concluir fisicamente a Fase 1 e a Fase 2 (não existe Fase 3).
   * **Gatilho do 1º Movimento da Bola:** Considera apenas **bola livre em passe ou chute da Fase 1** (nunca condução). O gatilho dispara no **primeiro evento** concluído entre: *(a)* recepção ou interceptação limpa, *(b)* desvio/rebote de goleiro, carrinho ou bloqueio, ou *(c)* a bola pousar parada no ponto sorteado da dispersão.
   * **Regra Pura do `RMB`:**
     * *Quando ocorre passe ou chute na Fase 1:* **todo** atleta com comando de Fase 2 (`RMB`) inicia sua Fase 2 assim que **ambas** as condições estiverem satisfeitas — ele **concluiu a própria Fase 1** **E** o **gatilho do 1º movimento da bola foi resolvido**. *(A pausa de domínio de `0,20s` atrasa apenas o início de condução do receptor, não os demais 11 atletas. Exceção única documentada: **Toca e Passa** libera o `RMB` do passador imediatamente ao fim do wind-up.)*
     * *Quando um passe/chute da Fase 1 é roubado durante o wind-up:* no instante exato $t_{\text{roubo}}$ em que o *wind-up* é interrompido, o gatilho libera os comandos de `RMB` (nunca retroativamente em $t = 0{,}0\text{s}$).
     * *Quando não ocorre passe nem chute na Fase 1:* cada atleta inicia sua Fase 2 **individualmente**, imediatamente após concluir a própria Fase 1.
   * **Turnos que Começam com Bola Solta:** Quando a bola inicia o turno parada e sem dono em campo, atletas podem pré-agendar **coleta + ação terminal condicional** (passe ou chute) na Fase 1 ou Fase 2; a ação de bola executa apenas se o atleta vencer a chegada/dividida (`0,20s` `FIS`), cancelando sem gastar cooldown se perder.
   * **Resolução com Janela de `0,20s` em Divididas:** Se um atleta tocar uma bola solta em $t_0$ e houver outro atleta adversário capaz de alcançá-la dentro de $[t_0,\; t_0 + 0{,}20\text{s}]$, o gatilho de posse aguarda o fim da janela para resolver a disputa de **`FIS`** antes de liberar o vencedor para sua Fase 2.
   * **Pré-Agendamento & Proteção de Cooldown:** Se o portador perder a bola na Fase 1, ou se um passe for interceptado/desviado pela dispersão, **qualquer ação de bola ou skill da Fase 2 é cancelada automaticamente** sem gastar cooldown; se havia um movimento puro planejado na Fase 2, o atleta executa o deslocamento sem bola normalmente.
4. **Encerramento & Snap:** Gol, Impedimento ou Saída de Bola encerram imediatamente a resolução restante e reposicionam as equipes para o turno seguinte. Caso o turno termine normalmente com a bola em campo, aplica-se o **Snap ao centro da casa inteira mais próxima** para todos os atletas e a bola.

### Modos de Desempate (Ranqueado Fixo & Salas Personalizadas)

| Modo de Desempate | Regras de Funcionamento | Papel dos Atributos / Ordem |
| :--- | :--- | :--- |
| **1. Gol de Ouro** | Prorrogação em blocos de **`3` turnos** (`1` bloco no Ranqueado; configurável em salas). Cooldowns **zeram** no início e há novo Kickoff em `(11, 6)`. O primeiro gol encerra a partida na hora. | Jogo tático completo normal. |
| **2. Pênaltis Táticos no Grid** | Série de `5` cobranças (depois alternadas), timer secreto de **`10s` por cobrança**, bola na marca do pênalti a **`3,5` casas** (`(3,0; 6,0)` / `(19,0; 6,0)`). O batedor mira continuamente em $y \in [3{,}5,\; 8{,}5]$; o goleiro posiciona o centro $y$ de sua Zona de Defesa na linha do gol. *(Timeout: ambos no centro $y = 6{,}0$.)* | Usa a **geometria real** de `FIN%` (`85%–100%`) e `FIN` vs `FIR` (incluindo Fura-Luva $\ge \text{FIR} + 10$). Largura da Zona do GK no pênalti = **$0{,}85 \times (1{,}0 + 0{,}08 \times \text{ALC})$ casas** (`0,85` a `2,21` casas = `17%`–`44%` do gol, sem degraus). |
| **3. Pênaltis Automáticos** *(apenas salas personalizadas)* | Resolução rápida usando a `turn_seed` pós-lock do servidor, simulando `5` cobranças (e alternadas) com resumo animado. | Chance de gol = $\text{clamp}\!\left(75\% + 1{,}5\% \times (\text{FIN}_{\text{batedor}} - \text{ALC}_{\text{goleiro}}),\; 50\%,\; 92\%\right)$. |

* **Ordem de Batedores em Pênaltis:** Os **`5` jogadores de linha** batem primeiro (em ordem escolhida pelo jogador ou padrão); nas cobranças alternadas a partir da 6ª, o **goleiro cobra a 6ª** e depois o ciclo reinicia.
* **Padrão Ranqueado (Fixo):** `1` bloco de **Gol de Ouro (`3` turnos)** → se permanecer empatado, **Pênaltis Táticos no Grid**.

---

## 5. Mecânicas de Jogo & Regras Detalhadas

### 5.1 Tempo de Preparo (*Wind-up*) de Passes e Chutes

Calibrado para corrida = `2,0 casas/s` e carrinho = `4,0 casas/s`. O roubo **durante o *wind-up*** exige contato próximo com a bola (**distância $\le 0{,}20$ casa**, isto é, `0,80` casa a percorrer partindo de `1` casa ortogonal ao lado):

| Ação com a Bola | *Wind-up* | Janela de Pressão Antes da Bola Sair | Observação |
| :--- | :---: | :--- | :--- |
| **Passe Curto / Rasteiro** | **`0,28s`** | **Carrinho ortogonal ao lado** (`0,20s`) intercepta/espalma antes da saída. | Corrida (`0,40s`) e carrinho diagonal (`0,304s`) não chegam. |
| **Chute Normal / Colocado / Cavadinha** | **`0,35s`** | **Carrinho ortogonal ao lado** (`0,20s`) ou **diagonal** (`0,304s`) intercepta/espalma antes da saída. | Corrida ao lado (`0,40s`) não chega; sujeitos a *Sombra de Bloqueio* (exceto *Cavadinha*) e defesa do goleiro. |
| **Passe Alto / *Bombeta*** | **`0,50s`** | **Corrida ortogonal ao lado** (`0,40s`) rouba limpo **OU Carrinho a `2` casas** (`0,45s`) espalma antes do disparo. | Corrida diagonal (`0,607s`) e carrinho a `3` casas (`0,70s`) não chegam. |

* **Regra de Roubo no *Wind-up* & Precedência:**
  * Um defensor que inicia o turno ao lado do portador só rouba durante o *wind-up* se receber ordem ativa de avançar ou dar carrinho sobre a bola.
  * **Corrida Normal** que alcance $\le 0{,}20$ casa durante o *wind-up* **rouba automaticamente com posse limpa** (sem checar `DEF vs DRI` nem cone cego). **Precedência:** Habilidades ativas de proteção corporal (***Parede / Pivô***) mantêm a proteção traseira/lateral mesmo durante o *wind-up*.
  * **Carrinho** que alcance $\le 0{,}20$ casa durante o *wind-up* **espalma a bola exatas `3,5` casas a `6,0 casas/s`** na direção do carrinho (sem posse limpa imediata), salvo contra ***Corte Seco / Finta*** (que esquiva carrinhos inclusive durante o *wind-up*).
  * **Nota de Adjacência Diagonal:** Partindo da diagonal (`1,414` casas), a distância até `0,20` é `1,214` casa (`0,304s` no carrinho; `0,607s` na corrida) — sinalizada no *Ghost Preview*.

### 5.2 Goleiro Controlável, Zona Dinâmica, `FIN` vs `FIR` & Goleiro-Linha

* **Controle Completo & Recuo:** O goleiro recebe ordens em todos os turnos, podendo receber recuos livremente para construção e superioridade numérica. *(Sem Gegenpressing.)*
* **`MOV 0` Intencional:** O goleiro usa a mesma fórmula $2{,}0 + 0{,}20 \times \text{MOV}$ da linha (`MOV 0 = 2,0` casas cobre de centro a trave na linha do gol, reservando investimento em `MOV` para goleiro-linha, saídas de área e disputa de rebotes).
* **Dentro da Grande Área:**
  * **Zona de Defesa Visual (`ALC`):** Segmento centrado no goleiro, orientado **perpendicularmente ao vetor do chute** (ou à **corda `origem → ponto de mira`** no caso do *Chute Colocado*) e recortado aos limites da Grande Área, que intercepta qualquer chute adversário (e também **desvios involuntários de zagueiros ou passes recuados perigosos rumo ao próprio gol**) que o atravesse:
    $$\text{Largura}_{\text{efetiva}} = \min\!\left(2{,}8,\; \left(1{,}0 + 0{,}08 \times \text{ALC}\right) \times \text{clamp}\!\left(\frac{d}{8{,}0},\; 0{,}45,\; 1{,}10\right)\right)$$
    *(Onde $d$ é a distância euclidiana entre o ponto de disparo e o ponto de mira na linha de gol. Com **Ponte / Defesa Elástica**, a largura recebe `+30%` respeitando o **teto absoluto de `3,4` casas** — cobrindo `56%` / `68%` do gol de `5,0` casas.)*
  * **Decaimento de `FIN` por Distância & Resolução contra `FIR` (Fura-Luva / Rebote / Encaixe):**
    $$\text{FIN}_{\text{efetivo}} = \max\!\left(0,\; \text{FIN}_{\text{base ou Bombeta}} - \left\lfloor \frac{\max(0,\; d - 6{,}0)}{2{,}0} \right\rfloor\right)$$
    * Se $\text{FIN}_{\text{efetivo}} \ge \text{FIR} + 10$: **Fura a defesa** — a finalização vence a mão do goleiro e atravessa a Zona de Defesa (**Gol**). *(Calibrado para punir goleiros que zeraram `FIR`, sem forçar `FIR` lendário obrigatório.)*
    * Se $\text{FIR} + 2 < \text{FIN}_{\text{efetivo}} < \text{FIR} + 10$: **Rebote determinístico** a **`6,0 casas/s`** com distância exata de $\min\!\left(4{,}0,\; 2{,}0 + 0{,}25 \times (\text{FIN}_{\text{efetivo}} - \text{FIR})\right)$ casas, seguindo o ângulo de incidência espelhado (puxado para o lado do movimento do goleiro, se houver).
    * Se $\text{FIR} \ge \text{FIN}_{\text{efetivo}} - 2$: **Encaixe limpo**.
  * **Passes Altos / Cruzamentos:** O goleiro intercepta automaticamente passes altos dentro de um **raio curto de `1,5` casa** (restrito à grande área).
  * **Passes Rasteiros e Carrinho na Área:** Usa `DEF_GK` para interceptar passes rasteiros. Pode executar o Carrinho dentro da própria área, mas **desativa temporariamente sua Zona de Defesa (`ALC`) durante todo o deslocamento do bote** (reativando-a imediatamente ao fim do bote na Fase 1, antes da Fase 2).
* **Fora da Grande Área (Goleiro-Linha):** Perde a Zona de Defesa com as mãos e opera exclusivamente com atributos derivados de linha:
  * $\text{DEF}_{\text{GK}} = \lfloor 0{,}5 \times (\text{ALC} + \text{FIS}) \rfloor$
  * $\text{DRI}_{\text{GK}} = \lfloor 0{,}5 \times (\text{PAS} + \text{MOV}) \rfloor$

### 5.3 Finalizações (`FIN`), Roubo de Bola, Bloqueio & Colisões

* **Precisão de Mira ao Gol (`FIN`):**
  * Todo chute ao gol exibe no planejamento a **% explícita de acerto no alvo** conforme `FIN` e a **distância euclidiana $d$ entre o ponto de disparo e o ponto de mira na linha de gol**, resolvida via `turn_seed` pós-lock (antes de testar bloqueios e a Zona do Goleiro):
    * **Curta distância ($d \le 5{,}0$ casas):** **`85%` (`FIN 0`) a `100%` (`FIN 20`)**.
    * **Média distância ($5{,}0 < d \le 10{,}0$ casas):** **`60%` (`FIN 0`) a `95%` (`FIN 20`)**.
    * **Longa distância ($d > 10{,}0$ casas):** **`25%` (`FIN 0`) a `65%` (`FIN 20`)**.
  * Se falhar no teste de precisão, a bola segue uma **trajetória desviada para fora do gol** (por cima/ao lado da trave; pode ainda ser desviada por defensor ou GK no caminho gerando Escanteio, ou sair pela Linha de Fundo em Tiro de Meta).
* **Zona de Interceptação (Raio Escalado por `DEF`) & Recepção:**
  * Captura automaticamente passes rasteiros **adversários** e **bolas soltas** (incluindo rebotes e desvios de carrinho) que a atravessem.
  * **Zonas de Interceptação sempre ignoram passes e chutes de atletas do próprio time** (tabelas atravessam colegas livremente). O **receptor-alvo** captura um passe destinado a ele ao entrar em raio $\le 0{,}35$ casa da bola.
  * `DEF 0–4`: `0,8` casa | `DEF 5–9`: `1,0` casa | `DEF 10–15`: `1,25` casa | `DEF 16–18`: `1,4` casa | `DEF 19–20`: `1,5` casa *(expansível temporariamente apenas via Bote Limpo)*.
* **Duelo 1v1 Determinístico (`DEF vs DRI`):**
  * Ao entrar na Zona de Interceptação **pela frente ou lateral**, se $\text{DEF} \ge \text{DRI}$ a defesa rouba; se $\text{DRI} > \text{DEF}$ o portador passa.
  * **Cone Cego Traseiro:** Cone exato de **`90°` (`±45°`) atrás do vetor de movimento atual** do portador (ou atrás da orientação frontal voltada ao gol adversário quando parado pós-kickoff/bola parada). Aproximações dentro desse cone não acionam roubo direto (salvo durante *wind-up* a $\le 0{,}20$ casa sem *Parede / Pivô*, ou com *Espelhamento* em contato lateral).
  * **Marcação Dobrada (Teto de 2 Defensores):** Em zonas sobrepostas de 2 ou mais defensores, participam apenas os **2 melhores que não estejam no cone cego traseiro** (`DEF_principal` = maior `DEF`, desempate por contato primeiro), somando $\text{DEF}_{\text{principal}} + \lfloor 0{,}5 \times \text{DEF}_{\text{secundário}} \rfloor$. A posse vai para o `DEF_principal`.
  * **Fadiga de Drible no Mesmo Turno:** Cada duelo vencido pelo portador (1 por marcador simples ou 1 por marcação dobrada simultânea) reduz o `DRI` efetivo contra o duelo seguinte no mesmo turno em **`-3`** (`FIS < 10`), **`-2`** ($\text{FIS} \ge 10$) ou **`-1`** (`FIS = 20`).
* **Colisão entre Atletas sem Bola:** Sem faltas nem *bodyblock* passivo; atletas atravessam trajetórias sem bloqueio físico. Caso dois atletas (rivais ou colegas) encerrem na mesma casa após o *snap*, **apenas o segundo a chegar** (desempate por menor `FIS`, depois ID) recua para a **casa inteira livre mais próxima em direção ao próprio campo defensivo** (fallback: casa adjacente livre em `y` → espiral mais próxima no grid). Se o **portador da bola** perder o desempate e recuar, **a bola acompanha o portador**.
* **Sombra de Bloqueio (Chutes):**
  * Defensores que cruzem uma faixa de **`0,6` casa de largura** sobre a linha de trajetória de um chute dentro de **`2,5` casas do finalizador** bloqueiam a bola automaticamente (desvio determinístico de **`2,5` casas** a `50%` da velocidade original, espelhado pela **normal perpendicular ao vetor do chute no ponto de contato**).
  * Dentro da pequena área, se um chute cruzar simultaneamente a Sombra de Bloqueio de um zagueiro e a Zona de Defesa do goleiro, **prevalece a defesa do goleiro**. Aliados **nunca** bloqueiam chutes do próprio time.
* **Bolas Divididas (50/50):** Vence quem chegar primeiro pela timeline. Dentro da **janela de empate de `0,20s`**, vence o maior **`FIS`** (em empate exato de `FIS`, vence quem chegou primeiro no timestamp).

### 5.4 Carrinho Determinístico (Built-in, Sem Upgrades)

* **Habilidade Nativa Universal & Cooldown:** Disponível para todos os atletas com **cooldown fixo de `2` turnos** (usado no turno `N`, disponível novamente em `N + 2`), sem faltas e sem penalidade artificial ao errar.
* **Velocidade, Distância & Regra de `MOV`:**
  * Desloca-se a **`4,0 casas/s`** (`2×` a corrida).
  * Distância máxima fixa: **$\text{MOV}_{\text{base}} - 1$** (`1,0` a `5,0` casas; sem upgrades pagos e não acumula com *Arrancada*).
  * **Consumo de `MOV`:** Na Fase 1, consome o movimento do turno inteiro (Fase 2 fica sem movimento adicional); na Fase 2, percorre no máximo $\min(\text{MOV}_{\text{restante}},\; \text{MOV}_{\text{base}} - 1)$.
* **Trajetória de Desvio Fixa:** Ao acertar a bola (condução, passe rasteiro ou *wind-up*), o Carrinho **sempre espalma a bola exatamente `3,5` casas a `6,0 casas/s` na direção do vetor do carrinho** (exibido no preview; encerra a ação da Fase 1 sem posse limpa para o autor do carrinho).
* **Sem Bola & Counterplay:** Contra atletas sem posse ou contra ***Corte Seco / Finta*** (inclusive durante *wind-up*), o carrinho atravessa sem contato físico.

### 5.5 Passes (Rasteiro vs Alto) & Quebra do Meta de Passe Longo

| Tipo de Passe | Interação com Zona de Interceptação | Velocidade na Timeline | Precisão / Dispersão | Uso Tático Principal |
| :--- | :--- | :--- | :--- | :--- |
| **Rasteiro** | **Interceptável** por qualquer zona adversária no caminho | **$6{,}0 + 0{,}30 \times \text{POT}$ casas/s** | **`100%` preciso** até $\min(10,\; 4 + 0{,}3 \times \text{PAS})$ casas; além desse limite segue a curva de dispersão por faixa (ou `75%` sob *Marcação Cerrada*) | Tiki-taka, tabelas rápidas, infiltrações por corredores abertos |
| **Alto** | **Passa por cima** das zonas intermediárias | **`70%`** da velocidade rasteira + *wind-up* de `0,50s` | Sempre possui **Círculo de Dispersão** no ponto de queda | Viradas de jogo, bolas nas costas da zaga, evitar interceptação direta |

* **Faixas Contínuas de Dispersão (Sem Buracos) & Pouso Parado:**
  * **Curto ($d \le 4$ casas, Passe Alto):** **`75%` (`PAS 0`) a `95%` (`PAS 20`)** de conexão exata — Círculo de **`1` casa**.
  * **Médio ($4 < d \le 10$ casas, Passe Alto ou Rasteiro fora do alcance confortável):** **`45%` (`PAS 0`) a `80%` (`PAS 20`)** de conexão exata — Círculo de **`1` casa**.
  * **Extremo ($d > 10$ casas, Passe Alto ou Rasteiro):** **`10%` (`PAS 0`) a `35%` (`PAS 20`)** de conexão exata — Círculo de **`2` casas** *(teto rígido de `50%` mesmo com Lançamento Cirúrgico ou Teleguiado)*.
  * **Distribuição Determinística ao Desviar:**
    * *Círculo de `1` casa:* sorteio uniforme via `turn_seed` entre as até `8` casas adjacentes válidas dentro do grid.
    * *Círculo de `2` casas:* `65%` de cair em uma casa válida do **anel `1`** e `35%` em uma casa válida do **anel `2`**.
  * **Pouso Parado:** Se cair **exato no pé**, o receptor executa sua Fase 2. Se **desviar**, a bola **aterrissa parada** no centro da casa sorteada (disparando imediatamente o gatilho da Fase 2 sem rolamento incerto) e **tanto o chute com *Voleio* quanto o passe de primeira da Fase 2 são cancelados** sem gastar cooldown.

### 5.6 Impedimento & Bolas Paradas

* **Impedimento (Linha e Atacantes Avaliados no Início do Turno):**
  * Tanto a **linha defensiva** (coluna `x` do penúltimo adversário, **nunca no próprio campo de defesa** nem atrás da posição inicial da bola) quanto a **posição de cada atacante** são avaliadas no **início do turno**. Atacante atrás ou na mesma coluna `x` no início do turno está 100% legal naquele turno; atacante à frente está marcado como irregular para aquele turno.
  * **Regra de Passe para Frente & Reset:** Só marca infração se o atleta irregular participar ativamente de um **passe para frente** (receber passe para frente ou interceptar passe para frente) ou disputar rebote de chute aliado no mesmo turno *(recuar para receber passe para trás de um companheiro é legal)*. **Reset objetivo:** passe intencional, carrinho ou interceptação limpa com posse de um defensor **reseta o impedimento**; Sombra de Bloqueio e rebote do goleiro mantêm o impedimento original.
* **Regras de Cobrança, Timeout Automático & Zonas de Exclusão:**
  * **Cobrança Mínima em Timeout (AFK):** Em qualquer bola parada (**Lateral**, **Escanteio** ou **Tiro de Meta**), se o relógio expirar sem comando do cobrador, o servidor executa automaticamente uma **cobrança mínima padrão** (passe curto rasteiro seguro para o companheiro válido mais próximo), impedindo travamentos.
  * **Lateral:** Cobrador posicionado em **`y = 0` ou `y = 12`** (atleta de linha mais próximo, trocável no planejamento); deve executar passe na Fase 1 (sem condução na Fase 1), podendo correr na Fase 2.
  * **Tiro de Meta:** Posicionado na pequena área com o goleiro (ou zagueiro trocável), podendo cobrar com passe ou sair conduzindo. Todos os adversários que encerraram o turno anterior dentro da Grande Área são automaticamente reposicionados para a casa livre mais próxima **fora da Grande Área**; se o cobrador executar passe, adversários não podem entrar na Grande Área até o término do *wind-up* (se sair conduzindo, o jogo flui a partir de $t = 0{,}0\text{s}$).
  * **Escanteio (Presets Dedicados):** Posiciona automaticamente ambos os times conforme os presets de **Escanteio Ofensivo** e **Escanteio Defensivo** salvos *(o validador de presets impede posicionar defensores dentro da zona de exclusão $\le 2{,}5$ casas do canto cobrado)*.
  * **Zona de Exclusão ($\le 2{,}5$ casas):** Em Laterais e Escanteios, nenhum adversário pode iniciar nem entrar (inclusive via Carrinho) a distância $\le 2{,}5$ casas do centro do cobrador até o término do *wind-up*. ***Marcação Cerrada* não pode ser aplicada sobre cobranças de bola parada.**

---

## 6. Customização Pré-Partida, Salary Cap (310 pts), Fórmulas & Skills

### 6.1 Gestão de Clube e Presets

* **Identidade do Clube & Atletas:** Nome, cores/uniforme, escudo e customização livre do nome de cada um dos 6 atletas.
* **Até 3 Presets Salvos (+ Import/Export):** Armazenam nomes, formação inicial, presets de Escanteio (Ataque/Defesa), atributos (`0–20`) e skills equipadas, com suporte a duplicação e código de compartilhamento.

### 6.2 Economia: Salary Cap Global de 310 Pontos & Travas Anti-Exploit

* **Orçamento Fixo:** **310 pontos globais** (ajustado para comportar o 7º atributo de linha `FIN` sem achatar os especialistas).
* **Travas Competitivas Anti-Exploit:**
  1. **Teto Individual por Atleta:** Máximo de **`95 pontos`** investidos em um único atleta (atributos + skills).
  2. **Limite de Atributos Lendários:** No máximo **`2` atributos na faixa `18–20`** por atleta.
  3. **Limite de Repetição de Skills no Time:** No máximo **`2` atletas** do mesmo time podem equipar a **mesma skill**.
  4. **Separação Estrita de Slots de Skills:** O goleiro só pode equipar skills da tabela de **Skills de Goleiro**; atletas de linha só podem equipar skills da tabela de **Linha**.
* **Piso Funcional no Nível `0`:** Todo atributo varia de **`0` a `20`**, mantendo funcionalidade mínima no nível `0`.
* **Curva de Custo Progressiva (Atributos):**

| Faixa do Atributo | Custo por Nível | Custo Acumulado (saindo de `0`) | Perfil Tático |
| :--- | :---: | :---: | :--- |
| **`1` a `8`** | `1 pt` | `8 pts` | Básico / funcional |
| **`9` a `13`** | `2 pts` | `18 pts` | Especialista sólido |
| **`14` a `17`** | `3 pts` | `30 pts` | Elite |
| **`18` a `20`** | `5 pts` | `45 pts` | Nível lendário (máx. 2 por atleta) |

* **Skills Equipáveis (até 3 por atleta):** Tiers de `10`, `12`, `14`, `15` e `18 pts`. *(Não há upgrades pagos de Carrinho.)*

### 6.3 Fórmulas Explícitas (`0–20` → Campo) — Atributos de Linha (`7` Atributos)

| Atributo | Fórmula / Escala Exata |
| :--- | :--- |
| **`Movimento` (MOV)** | Orçamento por turno = $2{,}0 + 0{,}20 \times \text{MOV}$ casas (`2,0` a `6,0` casas). Distância do Carrinho = $\text{MOV}_{\text{base}} - 1$ (`1,0` a `5,0` casas). |
| **`Passe` (PAS)** | Alcance confortável rasteiro (`100%` preciso) = **$\min(10,\; 4 + 0{,}3 \times \text{PAS})$ casas**. Aumenta a % de conexão exata na dispersão: Curto (`75%–95%`), Médio (`45%–80%`) e Extremo (`10%–35%`). |
| **`Potência` (POT)** | Velocidade da bola em passes e chutes = $6{,}0 + 0{,}30 \times \text{POT}$ casas/s (`6,0` a `12,0` casas/s). |
| **`Finalização` (FIN)** | Precisão de mira ao gol: Curto ($d \le 5$: `85%–100%`), Médio ($5 < d \le 10$: `60%–95%`), Longo ($d > 10$: `25%–65%`). Define $\text{FIN}_{\text{efetivo}}$ contra a `FIR` do goleiro (fura defesa em $\text{FIN}_{\text{efetivo}} \ge \text{FIR} + 10$). |
| **`Drible` (DRI)** | Comparação direta $\text{DRI} > \text{DEF}$ pela frente/lateral (sofre fadiga de `-3`/`-2`/`-1` por duelo no mesmo turno). |
| **`Defesa` (DEF)** | Comparação direta $\text{DEF} \ge \text{DRI}$ pela frente/lateral; raio da Zona de Interceptação em degraus (`0,8` / `1,0` / `1,25` / `1,4` / `1,5` casa). |
| **`Físico` (FIS)** | Desempate em divididas (`0,20s`), ativa *Jogo de Corpo* e reduz fadiga de drible (`-3` se $\text{FIS} < 10$, `-2` se $\text{FIS} \ge 10$, `-1` se $\text{FIS} = 20$). |

### 6.4 Atributos Próprios do Goleiro (`0–20`)

| Atributo do Goleiro | Fórmula / Função Exata nas Regras |
| :--- | :--- |
| **`Movimento` (MOV)** | $2{,}0 + 0{,}20 \times \text{MOV}$ casas dentro ou fora da área; Carrinho = $\text{MOV}_{\text{base}} - 1$. |
| **`Alcance / Reflexo` (ALC)** | Largura base da Zona de Defesa = $1{,}0 + 0{,}08 \times \text{ALC}$ casas (a `8` casas, escalada de `0,45×` a `1,10×`, teto **`2,8` casas** normal / **`3,4` casas** com *Ponte*). No pênalti: $0{,}85 \times (1{,}0 + 0{,}08 \times \text{ALC})$. Compõe `DEF_GK`. |
| **`Firmeza` (FIR)** | Encaixe limpo se $\text{FIR} \ge \text{FIN}_{\text{efetivo}} - 2$; rebote a `6,0 casas/s` se $\text{FIR} + 2 < \text{FIN}_{\text{efetivo}} < \text{FIR} + 10$; furado se $\text{FIN}_{\text{efetivo}} \ge \text{FIR} + 10$. |
| **`Passe` (PAS)** | Alcance confortável rasteiro = **$\min(10,\; 4 + 0{,}3 \times \text{PAS})$ casas** e redução da dispersão. Compõe `DRI_GK`. |
| **`Potência` (POT)** | Velocidade de reposição em passes e lançamentos = $6{,}0 + 0{,}30 \times \text{POT}$ casas/s. |
| **`Físico` (FIS)** | Desempate em divididas na área (`0,20s`), disputas como goleiro-linha e composição de `DEF_GK`. |

### 6.5 Catálogo Consolidado de Skills (Cooldown em Turnos | Economia 310 pts)

#### Skills de Jogadores de Linha — Ataque & Finalização

| Skill | Efeito Tático no Grid / Timeline | Cooldown (`N + cd`) | Custo |
| :--- | :--- | :---: | :---: |
| **Voleio / Chute de Primeira** | **Obrigatória** para finalizar ao gol na Fase 2 após receber um passe direto no mesmo turno (com ou sem condução prévia na Fase 2, se o passe cair exato no pé). | 4 turnos | `14 pts` |
| **Chute Colocado (Curva)** | *Wind-up* `0,35s`. Trajetória em **curva quadrática de Bézier** ($\text{flecha} = \min(1{,}6,\; 0{,}20 \times d)$), contornando Sombra de Bloqueio (salvo se cruzar fisicamente a faixa de `0,6` casa) e a borda da Zona do Goleiro normal (`1,4` casa, orientada pela corda `origem → mira`; ainda alcançável por *Ponte* de `1,7`). | 4 turnos | `18 pts` |
| **Cavadinha** | *Wind-up* `0,35s`. Finalização em arco lenta (`65%` da velocidade) que **ignora a Sombra de Bloqueio** e encobre qualquer atleta fora da Pequena Área; **apenas a Zona de Defesa do goleiro ou a Zona de Interceptação de defensores posicionados dentro da Pequena Área interceptam a bola** *(respeitando `FIN_ef vs FIR` se interceptada pela Zona do GK)*. | 4 turnos | `15 pts` |
| **Bombeta** | *Wind-up* `0,50s`. Exige finalizar parado; concede **`+4` de `FIN` efetivo** (**teto `22`** antes do decaimento por distância) e **`+20%` na velocidade da bola**. | 4 turnos | `12 pts` |
| **Corte Seco / Finta** | Concede **`+8` de `DRI` temporário** nos duelos 1v1 e **esquiva carrinhos** durante o turno (inclusive durante *wind-up*). | 4 turnos | `15 pts` |
| **Arrancada** | Concede **`+2` casas extras de `MOV`** naquele turno *(não acumula com distância de Carrinho)*. | 3 turnos | `12 pts` |

#### Skills de Jogadores de Linha — Armação & Meio-Campo

| Skill | Efeito Tático no Grid / Timeline | Cooldown (`N + cd`) | Custo |
| :--- | :--- | :---: | :---: |
| **Lançamento Cirúrgico** | Soma **`+15%`** na chance de conexão exata em passes altos/longos (**teto rígido absoluto de `50%` acima de `10` casas**) e reduz o círculo de dispersão de `2` para **`1` casa**. *(Não amplia o teto rasteiro de `10` casas.)* | 4 turnos | `15 pts` |
| **Passe de Trivela** | Passe rasteiro em **curva quadrática de Bézier** com $\text{flecha} = \min(1{,}5,\; 0{,}25 \times d)$ para o lado escolhido, testado fisicamente contra Zonas de Interceptação e sem dispersão de passe alto. *(Se o arco cruzar $y < -0{,}5$ ou $y > 12{,}5$, encerra como Lateral.)* | 4 turnos | `15 pts` |
| **Passe em Profundidade** | Aumenta em **`+30%`** a velocidade de um passe rasteiro na timeline, reduzindo a janela dos interceptadores. | 4 turnos | `12 pts` |
| **Toca e Passa** | Exceção explícita à Regra Pura do `RMB`: logo após soltar passe rasteiro na Fase 1 (fim do *wind-up*), arranca **imediatamente durante o voo da bola** com **`+2` casas extras de movimento** na mesma timeline. | 4 turnos | `14 pts` |
| **Domínio Orientado** | Elimina a **pausa de domínio (`0,20s`)** ao receber um passe, saindo imediatamente em condução na Fase 2 em outro ângulo. | 3 turnos | `12 pts` |
| **Parede / Pivô** | Concede **`+6` de `FIS` efetivo** na disputa e protege os flancos: no turno ativo, o portador só pode ser desarmado pelo **cone frontal de `90°`** *(mantém proteção traseira/lateral inclusive durante o wind-up)*. | 3 turnos | `10 pts` |

#### Skills de Jogadores de Linha — Defesa & Físico

| Skill | Efeito Tático no Grid / Timeline | Cooldown (`N + cd`) | Custo |
| :--- | :--- | :---: | :---: |
| **Antecipação** | Armada em Fase 1 e 2: marca um segmento de até **`3` casas × `1,0` de largura** dentro do `MOV`; ao sair um passe rasteiro cruzando o segmento cujo ponto de interseção seja alcançável a `4,0 casas/s`, arranca **em pé** e intercepta com posse limpa. Se nada cruzar (ou for inalcançável), não dispara, libera eventual `RMB` e entra em **cooldown reduzido de `3` turnos** (bloqueia `N+1` e `N+2`, disponível em `N+3`). | 4 turnos *(3 se não disparar)* | `15 pts` |
| **Espelhamento** | Perseguição dinâmica (*homing*) sobre alvo inicial a até **`4` casas** com **mira de interceptação (*lead*)** e deslocamento lateral de **`0,35` casa** para o lado da bola; ao atingir contato lateral ($\le 0{,}5$ casa) em fuga reta, ignora o cone cego traseiro. Se o alvo soltar a bola, encerra a perseguição no ponto do passe. | 4 turnos | `15 pts` |
| **Marcação Cerrada** | Aplicada sobre um alvo; se o alvo tentar passe estando o marcador a $\le 2$ casas na saída *(exceto bolas paradas; não acumula entre 2 marcadores)*, adiciona **`+1` casa de dispersão** ao passe (rasteiros precisos caem para `75%` no alvo). Se o alvo não tentar passe, entra em **cooldown reduzido de `3` turnos** (disponível em `N+3`). | 4 turnos *(3 se não disparar)* | `12 pts` |
| **Jogo de Corpo** | Em contato lateral sem bola com $\text{FIS} \ge$ rival, empurra-o **`1,0` casa perpendicularmente ao vetor de corrida** (clampado a `[-0,5; 22,5] × [-0,5; 12,5]`; o empurrado retoma o trajeto restante a partir da nova posição). Em choque entre dois *Jogo de Corpo*, vence o maior `FIS` (empate anula). | 3 turnos | `12 pts` |
| **Bote Limpo** | Concede **`+4` de `DEF`** e **`+0,35` casa** temporária no raio da Zona de Interceptação durante o turno. | 4 turnos | `12 pts` |

#### Skills de Goleiro

| Skill | Efeito Tático no Grid / Timeline | Cooldown (`N + cd`) | Custo |
| :--- | :--- | :---: | :---: |
| **Ponte / Defesa Elástica** | Expande em **`+30%`** a largura da **Zona de Defesa visual** dentro da área *(respeitando o teto absoluto de **`3,4` casas**)*. | 4 turnos | `18 pts` |
| **Reposição Relâmpago** | Atua exclusivamente em Fase 1 → Fase 2 (sem Fase 3) e **apenas em recuo ou encaixe limpo** ($\text{FIR} \ge \text{FIN}_{\text{efetivo}} - 2$; não suprime rebotes): elimina a pausa de `0,20s` e dispara passe com **`-50%` de *wind-up*** e **`+25%` de velocidade**. | 3 turnos | `12 pts` |
| **Saída de Líbero** | Concede **`+2` casas de `MOV`** e **`+5` de `DEF_GK`** ao sair da área como goleiro-linha para cortar lançamentos. | 4 turnos | `12 pts` |
| **Lançamento Teleguiado** | Soma **`+15%`** na chance de conexão exata (**teto rígido de `50%` acima de `10` casas**) e reduz o círculo de dispersão de **`2` para `1` casa** em reposição longa disparada da grande área. | 4 turnos | `12 pts` |

---

## 7. Arquitetura Técnica & Networking PvP (Godot 4)

1. **Topologia Autoritativa Escalável, Anti Counter-Pick & Validação Server-Side:**
   * Partidas PvP oficiais rodam em **Servidor Autoritativo *Headless*** arquitetado para escalar por múltiplas instâncias/salas isoladas em memória, integrado a um serviço dedicado de **Matchmaking por MMR** e **persistência de perfis/presets**.
   * **Trava de Preset:** No Ranqueado, o cliente trava o preset antes de entrar na fila; o servidor valida o **Salary Cap (`310 pts`)**, travas anti-exploit (teto `95`, máx. `2` lendários, máx. `2` cópias de skill, separação de skills GK/linha), e revela os elencos completos apenas no kickoff.
   * **Validação Estrita de Ordens:** Antes de simular, o servidor valida cooldowns (`N + cd`), filtro de *Voleio*, orçamento euclidiano de `MOV`, mira de chute dentro de $y \in [3{,}5,\; 8{,}5]$, proibição de entrada na zona de exclusão ($\le 2{,}5$ casas) e posicionamento inicial na própria metade. A resolução só ocorre após ambos confirmarem ou o relógio encerrar.
2. **Simulação Autoritativa + Amostragem `20 Hz` (`int16` ×1000) & Eventos Sub-Tick:**
   * **Apenas o servidor roda o `CoreSim` oficial**, escrito em GDScript puro (`core_sim/`, sem dependência de `PhysicsServer3D`, nós 3D, `Area3D` ou `CharacterBody3D`), *fixed-step* de `1/60s`, **colisão contínua por segmento (*swept intersection*)** entre $P_{t-1}$ e $P_t$, e constante global **`EPSILON = 1e-4`** para todos os limiares ($\le 0{,}20$ casa, $\le 2{,}5$ casas, janela `0,20s`).
   * **Protocolo `20 Hz` + Eventos Precisos:** Após resolver o turno com `turn_seed` pós-lock no servidor, o servidor transmite aos clientes:
     1. **Amostras de posição a `20 Hz` (`50ms`)** quantizadas em **`int16` com fator de escala fixo `×1000`** (`0,001` casa de precisão);
     2. **Lista de eventos discretos com timestamp/sub-tick exato (`1/60s`) e posição exata** (roubo em *wind-up*, rebote, carrinho, gol, impedimento, desvio de dispersão), garantindo precisão sub-tick e reprodução fiel sem *popping*.
   * **Interpolação & Reuso Local:** Clientes reproduzem curvas e replays *slow-motion* com interpolação suave (Hermite/Catmull-Rom) sobre os pacotes `20 Hz` + eventos. O cliente só roda `CoreSim` localmente para o ***Ghost Preview* ("sem adversário")** — e, no Modo Treino offline, via instância local em memória.
3. **Transporte Unificado & Segurança (`WSS`):** Uso exclusivo de **`WebSocket` com TLS (`WSS`)** desde o início (nunca `ENet`), garantindo compatibilidade nativa Desktop + Web (WebAssembly) e **token de sessão autenticado** contra *hijacking* na reconexão.
4. **Resiliência de Sessão & Replays:**
   * **Desconexão / Pausa Técnica / AFK:** Cada jogador possui **`1` pausa técnica automática de até `45s` por partida** em caso de queda de conexão durante o planejamento (protegendo a janela de reconexão de **`60s`** contra timeouts de `25s`). Esgotada a pausa ou em timeout normal em campo aberto, o servidor executa nenhuma ordem (em bola parada, aplica cobrança mínima padrão); `2` timeouts consecutivos geram aviso e `3` declaram **W.O.**
   * **Reconexão & Replays:** O *snapshot* de reconexão inclui estado atual, cooldowns e o **histórico de pacotes `20 Hz` + eventos dos turnos anteriores**, mantendo replays cinematográficos íntegros até o fim da partida.

---

## 8. Roadmap de Produção (Em Ondas Incrementais)

1. **Fase 1 — Núcleo Simulado *Sem Skills* (`core_sim/` *Headless* em Godot 4):**
   * Implementar grid `[-0,5; 22,5] × [-0,5; 12,5]`, gol de `5` casas ($y \in [3{,}5,\; 8{,}5]$), Linha de Fundo, *swept intersection* em `Vector2` (`EPSILON = 1e-4`), `LMB` em 2 segmentos + Regra Pura do `RMB`, velocidades `2,0`/`1,7`/`4,0`/`6,0`, *wind-ups*, janela `0,20s` de `FIS`, Zona do Goleiro (`2,8`/`3,4`), `FIN`/`PAS`/`POT`, snap de fim de turno, validador de `310 pts`, amostragem `20 Hz` (`×1000`) + eventos sub-tick, Pênaltis Táticos geométricos e **hooks limpos de trajetória curva/gatilhos condicionais** (sem implementar skills).
   * Configurar runner de testes *headless* (`godot --headless -s ...`) cobrindo `EPSILON = 1e-4`, *roundtrip* `int16` e *swept intersection*.
2. **Fase 2 — Servidor Multi-Instância (`WSS`) + *Greybox* Desktop & Web (`Compatibility`):**
   * Integrar servidor autoritativo em `WSS` (sigilo, validação completa de ordens, trava pré-matchmaking, pacotes `20 Hz`, pausa técnica de `45s`/reconexão de `60s`), serviço básico de matchmaking/persistência de presets e **Modo Treino *Sandbox* offline** (servidor local em memória).
   * Validar o **renderer `Compatibility` (WebGL)** para iluminação e sombras do diorama desde o *greybox*.
   * Implementar controles Web-safe (`LMB`/`RMB`/`Shift+LMB`/`F`/`X`), fluxo de mira, *Ghost Preview* ("sem adversário"), câmera *Top-Down* (`V`) e overlays hierarquizados (`FIN%` + desfecho GK).
3. **Fase 3 — Skills em Ondas, Customizador & Bots Roteirizados:**
   * Introduzir as **21 skills em ondas de 4–5**, rodando simulações **bot vs bot** a cada onda para detectar builds ou combos dominantes antes da próxima onda.
   * Tela pré-partida com identidade do clube, nomes, distribuidor progressivo de `310 pts` (`FIN`/`PAS`/`POT`), seleção de até 3 skills (respeitando slots GK vs linha), 3 slots de presets (+ import/export) e presets de Escanteio.
   * Implementar **bots roteirizados** para treino e tutorial interativo em 3 lições curtas.
4. **Fase 4 — Vertical Slice Visual (Diorama 3D), Áudio & Polimento:**
   * Modelos 3D estilizados de miniaturas, iluminação de estádio diorama, animações sincronizadas com *wind-ups* e pausa de domínio (`0,20s`), replays cinematográficos com interpolação Hermite/Catmull-Rom sobre os pacotes `20 Hz` + eventos, SFX tático e polimento final.
