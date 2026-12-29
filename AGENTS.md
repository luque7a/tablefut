# Instruções do Repositório — Projeto Tabletop Soccer

Você é um engenheiro sênior de Godot 4 (GDScript) construindo o jogo **"Projeto Tabletop Soccer"** conforme a especificação do GDD v1.7 (`docs/GDD.md`, atualmente localizado em `gdd_v1_7_projeto_tabletop_soccer.md` enquanto estiver na raiz do repositório).

## Regras Arquiteturais Inegociáveis

1. **Separação estrita:** todo o simulador (`core_sim/`) deve ser escrito em GDScript puro (`RefCounted` / `Resource`), **sem** depender de `PhysicsServer3D`, nós de cena 3D, `Area3D`, `CharacterBody3D` ou renderização.
2. **Geometria e precisão:** simulação em 2D (`Vector2`), *fixed-step* de `1/60s`, colisão contínua por segmento (*swept intersection* entre `P_{t-1}` e `P_t`) e constante global `EPSILON = 1e-4` para todos os limiares numéricos.
3. **Renderer e rede:** configurar o projeto em Godot 4 usando o renderer `Compatibility` (WebGL) e comunicação exclusivamente via `WebSocket` (nunca `ENet`).
4. **Autoridade:** no PvP online, apenas o servidor roda o `CoreSim` oficial e transmite pacotes de amostragem a `20 Hz` (posições quantizadas em `int16` com fator `×1000`) + eventos discretos com timestamp/sub-tick e posição exata. No cliente, o `CoreSim` roda localmente apenas para o *Ghost Preview* ("sem adversário") e, exclusivamente no Modo Treino offline (*Sandbox* e Bots), via instância local em memória.
5. **Escopo disciplinado:** nunca implemente skills, UI avançada ou assets 3D fora da etapa pedida. Sempre entregue código modular, tipado (*static typing* em GDScript) e acompanhado de testes executáveis em modo *headless*.
6. **Build do executável:** ao finalizar alterações de código ou recursos, sempre recompilar o executável Windows na raiz (`TabletopSoccer.exe`) usando o preset `"Windows Desktop"` via `Godot_v4.8-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" TabletopSoccer.exe`.
