class_name SimConstants
extends RefCounted

## Global constants, enums, pitch dimensions, and static skill catalog metadata
## for Projeto Tabletop Soccer (GDD v1.7).

# ------------------------------------------------------------------------------
# Precision, Fixed-Step & Protocol Constants
# ------------------------------------------------------------------------------
const EPSILON: float = 1e-4
const FIXED_FPS: int = 60
const FIXED_DT: float = 1.0 / 60.0
const SAMPLE_HZ: int = 20
const TICKS_PER_SAMPLE: int = 3
const POSITION_QUANT_SCALE: float = 1000.0

# ------------------------------------------------------------------------------
# Grid & Pitch Dimensions (23x13)
# ------------------------------------------------------------------------------
const GRID_COLS: int = 23
const GRID_ROWS: int = 13
const GRID_MIN_X: int = 0
const GRID_MAX_X: int = 22
const GRID_MIN_Y: int = 0
const GRID_MAX_Y: int = 12
const CELL_SIZE: float = 1.0

const FIELD_MIN_X: float = -0.5
const FIELD_MAX_X: float = 22.5
const FIELD_MIN_Y: float = -0.5
const FIELD_MAX_Y: float = 12.5
const FIELD_BOUNDS: Rect2 = Rect2(-0.5, -0.5, 23.0, 13.0)

const MIDFIELD_X: float = 11.0
const CENTER_Y: float = 6.0
const KICKOFF_POS: Vector2 = Vector2(11.0, 6.0)
const KICKOFF_CELL: Vector2i = Vector2i(11, 6)
const KICKOFF_OPPONENT_EXCLUSION_RADIUS: float = 2.0

const TEAM_LEFT_OWN_HALF_MIN_X: int = 0
const TEAM_LEFT_OWN_HALF_MAX_X: int = 10
const TEAM_RIGHT_OWN_HALF_MIN_X: int = 12
const TEAM_RIGHT_OWN_HALF_MAX_X: int = 22

# ------------------------------------------------------------------------------
# Goal, Penalty Area, Goal Area, Penalty Spots & Corners
# ------------------------------------------------------------------------------
const GOAL_LEFT_X: float = -0.5
const GOAL_RIGHT_X: float = 22.5
const GOAL_MIN_Y: float = 3.5
const GOAL_MAX_Y: float = 8.5
const GOAL_WIDTH: float = 5.0

const PENALTY_AREA_LEFT: Rect2 = Rect2(-0.5, 1.5, 4.0, 9.0)
const PENALTY_AREA_RIGHT: Rect2 = Rect2(18.5, 1.5, 4.0, 9.0)
const GOAL_AREA_LEFT: Rect2 = Rect2(-0.5, 3.5, 2.0, 5.0)
const GOAL_AREA_RIGHT: Rect2 = Rect2(20.5, 3.5, 2.0, 5.0)

const PENALTY_SPOT_LEFT: Vector2 = Vector2(3.0, 6.0)
const PENALTY_SPOT_RIGHT: Vector2 = Vector2(19.0, 6.0)
const PENALTY_DISTANCE_TO_GOAL: float = 3.5

const CORNER_TOP_LEFT: Vector2i = Vector2i(0, 0)
const CORNER_BOTTOM_LEFT: Vector2i = Vector2i(0, 12)
const CORNER_TOP_RIGHT: Vector2i = Vector2i(22, 0)
const CORNER_BOTTOM_RIGHT: Vector2i = Vector2i(22, 12)

# ------------------------------------------------------------------------------
# Speeds, Wind-ups & Timing Windows
# ------------------------------------------------------------------------------
const SPEED_RUN: float = 2.0
const SPEED_DRIBBLE: float = 1.7
const SPEED_SLIDE_TACKLE: float = 4.0
const SPEED_BALL_DEFLECTION: float = 6.0

const WINDUP_SHORT_PASS: float = 0.28
const WINDUP_SHOT: float = 0.35
const WINDUP_HIGH_PASS: float = 0.50
const WINDUP_BOMBETA: float = 0.50

const RECEPTION_CONTROL_PAUSE: float = 0.20
const FIS_CONTEST_WINDOW: float = 0.20

const WINDUP_STEAL_RADIUS: float = 0.20
const RECEPTION_RADIUS: float = 0.35
const SLIDE_TACKLE_CONTACT_RADIUS: float = 0.55
const GK_HIGH_PASS_INTERCEPT_RADIUS: float = 1.5
const SET_PIECE_EXCLUSION_RADIUS: float = 2.5

const SLIDE_TACKLE_COOLDOWN: int = 2
const SLIDE_TACKLE_DEFLECTION_DIST: float = 3.5
const BLOCK_SHADOW_WIDTH: float = 0.6
const BLOCK_SHADOW_MAX_DIST: float = 2.5
const BLOCK_SHADOW_DEFLECTION_DIST: float = 2.5
const BLIND_CONE_HALF_ANGLE_DEG: float = 45.0

# ------------------------------------------------------------------------------
# Salary Cap & Roster Rules
# ------------------------------------------------------------------------------
const TEAM_SIZE: int = 6
const OUTFIELD_COUNT: int = 5
const GK_COUNT: int = 1

const SALARY_CAP_TOTAL: int = 310
const MAX_POINTS_PER_PLAYER: int = 95
const ATTR_MIN: int = 0
const ATTR_MAX: int = 20
const LEGENDARY_ATTR_MIN: int = 18
const MAX_LEGENDARY_ATTRS_PER_PLAYER: int = 2
const MAX_SKILLS_PER_PLAYER: int = 3
const MAX_SKILL_COPIES_PER_TEAM: int = 2

# ------------------------------------------------------------------------------
# Enums
# ------------------------------------------------------------------------------
enum PlayerRole {
	OUTFIELD = 0,
	GOALKEEPER = 1,
}

enum TeamSide {
	LEFT = 0,
	RIGHT = 1,
}

enum SetPieceType {
	NONE = 0,
	KICKOFF = 1,
	THROW_IN = 2,
	GOAL_KICK = 3,
	CORNER = 4,
	PENALTY = 5,
}

enum MatchPhase {
	FIRST_HALF = 0,
	HALF_TIME = 1,
	SECOND_HALF = 2,
	GOLDEN_GOAL = 3,
	PENALTY_SHOOTOUT = 4,
	FINISHED = 5,
}

enum ActionType {
	NONE = 0,
	MOVE = 1,
	PASS_LOW = 2,
	PASS_HIGH = 3,
	SHOOT = 4,
	SLIDE_TACKLE = 5,
}

enum GkSaveOutcome {
	CLEAN_CATCH = 0,
	REBOUND = 1,
	PIERCE_GOAL = 2,
}

# ------------------------------------------------------------------------------
# Static Skill Metadata Catalog (GDD v1.7 Section 6.5 — 21 Skills)
# ------------------------------------------------------------------------------
const SKILL_CATALOG: Dictionary = {
	# Outfield — Attack & Finishing (6)
	"voleio": {
		"name": "Voleio / Chute de Primeira",
		"role": PlayerRole.OUTFIELD,
		"cost": 14,
		"cooldown": 4,
		"category": "Ataque",
		"description": "Obrigatória para chutar de primeira na Fase 2 após passe direto no pé.",
	},
	"chute_colocado": {
		"name": "Chute Colocado (Curva)",
		"role": PlayerRole.OUTFIELD,
		"cost": 18,
		"cooldown": 4,
		"category": "Ataque",
		"description": "Chute em curva (Bézier) que contorna bloqueios e a borda da zona normal do goleiro. Tecla F alterna lado.",
	},
	"cavadinha": {
		"name": "Cavadinha",
		"role": PlayerRole.OUTFIELD,
		"cost": 15,
		"cooldown": 4,
		"category": "Ataque",
		"description": "Chute lento em arco (65% vel.) que ignora sombra de bloqueio; só é interceptado dentro da pequena área.",
	},
	"bombeta": {
		"name": "Bombeta",
		"role": PlayerRole.OUTFIELD,
		"cost": 12,
		"cooldown": 4,
		"category": "Ataque",
		"description": "Chute parado (wind-up 0,50s) com +4 FIN efetivo (teto 22) e +20% velocidade da bola.",
	},
	"corte_seco": {
		"name": "Corte Seco / Finta",
		"role": PlayerRole.OUTFIELD,
		"cost": 15,
		"cooldown": 4,
		"category": "Ataque",
		"description": "Concede +8 DRI temporário em duelos 1v1 e esquiva carrinhos durante o turno (inclusive no wind-up).",
	},
	"arrancada": {
		"name": "Arrancada",
		"role": PlayerRole.OUTFIELD,
		"cost": 12,
		"cooldown": 3,
		"category": "Ataque",
		"description": "Concede +2 casas extras de MOV no turno (não acumula com distância de carrinho).",
	},
	# Outfield — Playmaking & Midfield (6)
	"lancamento_cirurgico": {
		"name": "Lançamento Cirúrgico",
		"role": PlayerRole.OUTFIELD,
		"cost": 15,
		"cooldown": 4,
		"category": "Armação",
		"description": "+15% de precisão em passes altos/longos (teto 50% acima de 10c) e reduz dispersão de 2 para 1 casa.",
	},
	"passe_de_trivela": {
		"name": "Passe de Trivela",
		"role": PlayerRole.OUTFIELD,
		"cost": 15,
		"cooldown": 4,
		"category": "Armação",
		"description": "Passe rasteiro em curva (Bézier) sem dispersão de passe alto para contornar interceptadores. Tecla F alterna lado.",
	},
	"passe_em_profundidade": {
		"name": "Passe em Profundidade",
		"role": PlayerRole.OUTFIELD,
		"cost": 12,
		"cooldown": 4,
		"category": "Armação",
		"description": "Aumenta em +30% a velocidade de um passe rasteiro, reduzindo a janela de interceptação.",
	},
	"toca_e_passa": {
		"name": "Toca e Passa",
		"role": PlayerRole.OUTFIELD,
		"cost": 14,
		"cooldown": 4,
		"category": "Armação",
		"description": "Após passe rasteiro na Fase 1, arranca imediatamente durante o voo da bola com +2 casas extras de MOV.",
	},
	"dominio_orientado": {
		"name": "Domínio Orientado",
		"role": PlayerRole.OUTFIELD,
		"cost": 12,
		"cooldown": 3,
		"category": "Armação",
		"description": "Elimina a pausa de domínio (0,20s) ao receber passe, saindo imediatamente em condução na Fase 2.",
	},
	"parede_pivo": {
		"name": "Parede / Pivô",
		"role": PlayerRole.OUTFIELD,
		"cost": 10,
		"cooldown": 3,
		"category": "Armação",
		"description": "+6 FIS em divididas e protege flancos/costas: só pode ser desarmado pelo cone frontal de 90°.",
	},
	# Outfield — Defense & Physical (5)
	"antecipacao": {
		"name": "Antecipação",
		"role": PlayerRole.OUTFIELD,
		"cost": 15,
		"cooldown": 4,
		"category": "Defesa",
		"description": "Marca um corredor de até 3c × 1c; se um passe rasteiro cruzar e for alcançável a 4 c/s, intercepta limpo (CD 3 se não disparar).",
	},
	"espelhamento": {
		"name": "Espelhamento",
		"role": PlayerRole.OUTFIELD,
		"cost": 15,
		"cooldown": 4,
		"category": "Defesa",
		"description": "Perseguição dinâmica sobre rival a até 4 casas; em contato lateral (<=0,5c) ignora o cone cego traseiro.",
	},
	"marcacao_cerrada": {
		"name": "Marcação Cerrada",
		"role": PlayerRole.OUTFIELD,
		"cost": 12,
		"cooldown": 4,
		"category": "Defesa",
		"description": "A <=2 casas do alvo na saída do passe (exceto bola parada), soma +1 casa de dispersão (CD 3 se não disparar).",
	},
	"jogo_de_corpo": {
		"name": "Jogo de Corpo",
		"role": PlayerRole.OUTFIELD,
		"cost": 12,
		"cooldown": 3,
		"category": "Defesa",
		"description": "Em contato sem bola com FIS >= rival, empurra-o 1,0 casa perpendicularmente ao vetor de corrida.",
	},
	"bote_limpo": {
		"name": "Bote Limpo",
		"role": PlayerRole.OUTFIELD,
		"cost": 12,
		"cooldown": 4,
		"category": "Defesa",
		"description": "+4 DEF e +0,35 casa no raio da Zona de Interceptação durante o turno.",
	},
	# Goalkeeper (4)
	"ponte": {
		"name": "Ponte / Defesa Elástica",
		"role": PlayerRole.GOALKEEPER,
		"cost": 18,
		"cooldown": 4,
		"category": "Goleiro",
		"description": "Expande em +30% a largura da Zona de Defesa do goleiro na área (teto de 3,4 casas).",
	},
	"reposicao_relampago": {
		"name": "Reposição Relâmpago",
		"role": PlayerRole.GOALKEEPER,
		"cost": 12,
		"cooldown": 3,
		"category": "Goleiro",
		"description": "Na Fase 2 após recuo ou encaixe limpo, elimina a pausa de 0,20s e passa com -50% wind-up e +25% velocidade.",
	},
	"saida_de_libero": {
		"name": "Saída de Líbero",
		"role": PlayerRole.GOALKEEPER,
		"cost": 12,
		"cooldown": 4,
		"category": "Goleiro",
		"description": "+2 casas de MOV e +5 DEF_GK ao sair da grande área como goleiro-linha.",
	},
	"lancamento_teleguiado": {
		"name": "Lançamento Teleguiado",
		"role": PlayerRole.GOALKEEPER,
		"cost": 12,
		"cooldown": 4,
		"category": "Goleiro",
		"description": "Disparado da grande área: +15% precisão (teto 50% acima de 10c) e reduz dispersão de 2 para 1 casa.",
	},
}


static func is_valid_skill(skill_id: String) -> bool:
	return SKILL_CATALOG.has(skill_id)


static func get_skill_info(skill_id: String) -> Dictionary:
	if not SKILL_CATALOG.has(skill_id):
		return {}
	return (SKILL_CATALOG[skill_id] as Dictionary).duplicate()


static func get_skill_cost(skill_id: String) -> int:
	if not SKILL_CATALOG.has(skill_id):
		return -1
	var entry: Dictionary = SKILL_CATALOG[skill_id] as Dictionary
	return int(entry.get("cost", -1))


static func get_skill_role(skill_id: String) -> int:
	if not SKILL_CATALOG.has(skill_id):
		return -1
	var entry: Dictionary = SKILL_CATALOG[skill_id] as Dictionary
	return int(entry.get("role", -1))


static func get_skill_cooldown(skill_id: String) -> int:
	if not SKILL_CATALOG.has(skill_id):
		return -1
	var entry: Dictionary = SKILL_CATALOG[skill_id] as Dictionary
	return int(entry.get("cooldown", -1))


static func get_skill_description(skill_id: String) -> String:
	if not SKILL_CATALOG.has(skill_id):
		return ""
	var entry: Dictionary = SKILL_CATALOG[skill_id] as Dictionary
	return str(entry.get("description", ""))


static func is_valid_grid_cell(cell: Vector2i) -> bool:
	return (
		cell.x >= GRID_MIN_X
		and cell.x <= GRID_MAX_X
		and cell.y >= GRID_MIN_Y
		and cell.y <= GRID_MAX_Y
	)


static func get_defensive_corners(team_side: int) -> Array[Vector2i]:
	if team_side == TeamSide.LEFT:
		return [CORNER_TOP_LEFT, CORNER_BOTTOM_LEFT]
	if team_side == TeamSide.RIGHT:
		return [CORNER_TOP_RIGHT, CORNER_BOTTOM_RIGHT]
	return []
