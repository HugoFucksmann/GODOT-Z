export type ResourceKey =
  | 'madera'
  | 'piedra'
  | 'metal'
  | 'comida'
  | 'agua'
  | 'medicina'
  | 'balas_pistola'
  | 'cartuchos'
  | 'balas_rifle'
  | 'flechas';

export type Reserve = Record<ResourceKey, number>;

export type WeaponType = 'cuerpo_a_cuerpo' | 'pistola' | 'escopeta' | 'rifle' | 'arco';

export interface WeaponDef {
  id: string;
  nombre: string;
  tipo: WeaponType;
  tier: number;
  municion?: ResourceKey;
  danio: number;
  alcance: number;
  cadencia: number;
  peso: number;
  perdigones?: number;
  dispersion?: number;
  empuje?: number;
  ruido: number;
  silenciada?: boolean;
  valor_progreso: number;
}

export interface ArmorDef {
  id: string;
  tier: number;
  reduccion_danio: number;
  peso: number;
  valor_progreso: number;
}

export interface PackDef {
  id: string;
  tier: number;
  bonus_capacidad: number;
  peso: number;
  valor_progreso: number;
}

export interface PieceDef {
  id: string;
  nombre: string;
  categoria?: string;
  material?: string;
  tipo?: string;
  automatica?: boolean;
  requiere_operador?: boolean;
  vida: number;
  costo?: Partial<Reserve>;
  tiempo_construccion?: number;
  bloquea: boolean;
  atraviesan_personajes?: boolean;
  reembolso_completo?: boolean;
  danio?: number;
  alcance?: number;
  cadencia?: number;
  danio_por_paso?: number;
  ralentiza?: number;
  radio_luz?: number;
  produce?: Partial<Reserve>;
  intervalo_produccion?: number;
  desbloquea_craft_municion?: boolean;
  mejora_a?: string;
  costo_mejora?: Partial<Reserve>;
  tiempo_mejora?: number;
  valor_progreso: number;
}

export interface ZombieTypeDef {
  id: string;
  nombre: string;
  vida: number;
  velocidad: number;
  danio: number;
  danio_estructuras: number;
  intervalo_ataque: number;
  costo_amenaza: number;
  radio_deteccion: number;
  escala: number;
  es_jefe?: boolean;
}

export type OrderType =
  | { type: 'idle' }
  | { type: 'hold' }
  | { type: 'move'; dest: [number, number] }
  | { type: 'attack_move'; dest: [number, number] }
  | { type: 'attack'; uid: number }
  | { type: 'attack_npc'; nid: number }
  | { type: 'follow'; leader: number }
  | { type: 'loot'; cid: number }
  | { type: 'gather'; nid: number }
  | { type: 'build'; cellIdx: number }
  | { type: 'upgrade'; cellIdx: number }
  | { type: 'repair'; cellIdx: number; chain?: boolean }
  | { type: 'operate'; cellIdx: number }
  | { type: 'recruit'; rid: number }
  | { type: 'found'; sid: number };

export interface CharacterState {
  id: number;
  name: string;
  x: number;
  y: number;
  vx: number;
  vy: number;
  facing: number;
  hp: number;
  maxHp: number;
  stamina: number;
  maxStamina: number;
  fatigue: number;
  dodgeT: number;
  dodgeCd: number;
  dodgeDirX: number;
  dodgeDirY: number;
  alive: boolean;
  dominated: WeaponType[];
  manejoDefensas: number;
  weapon: string;
  armor: string;
  pack: string;
  preferMelee: boolean;
  ammo: Partial<Record<ResourceKey, number>>;
  loot: Partial<Record<ResourceKey, number>>;
  itemsBag: string[];
  order: OrderType;
  orderQueue: OrderType[];
  followId: number;
  attackCd: number;
  actionTimer: number;
  stepPhase: number;
}

export interface ZombieState {
  uid: number;
  typeIdx: number;
  typeId: string;
  x: number;
  y: number;
  hp: number;
  maxHp: number;
  mode: 'wave' | 'map';
  state: 0 | 1; // 0 wander/advance, 1 chasing
  cd: number;
  speedMul: number;
  homeX: number;
  homeY: number;
  zoneR: number;
  wanderT: number;
  wanderGoalX: number;
  wanderGoalY: number;
  slowT: number;
  slowMul: number;
  alertX: number;
  alertY: number;
  alertT: number;
  facing: number;
}

export interface CorpseState {
  id: number;
  x: number;
  y: number;
  typeId: string;
  timer: number;
  isBoss: boolean;
  looted: boolean;
}

export interface LootContainerState {
  id: number;
  x: number;
  y: number;
  lugar: string;
  resources: Partial<Reserve>;
  items: string[];
  opened: boolean;
  respawnIn: number;
  maxRespawn: number;
  zTier: number;
}

export interface ResourceNodeState {
  id: number;
  kind: 'madera' | 'piedra' | 'metal';
  x: number;
  y: number;
  amount: number;
  maxAmount: number;
  respawnIn: number;
}

export interface BuildingRect {
  x: number;
  y: number;
  w: number;
  h: number;
  lugar: string;
  doorX: number;
}

export interface OutpostSiteState {
  id: number;
  nombre: string;
  x: number;
  y: number;
  founded: boolean;
}

export interface RecruitState {
  id: number;
  x: number;
  y: number;
  taken: boolean;
  stats: {
    vida: number;
    armas: WeaponType[];
    manejo: number;
  };
}

export interface TradeOffer {
  dar: Partial<Reserve>;
  recibir: Partial<Reserve>;
}

export interface CommunityState {
  idx: number;
  id: string;
  nombre: string;
  faction: 'aliada' | 'neutral' | 'hostil';
  x: number;
  y: number;
  radio: number;
  hp: number;
  maxHp: number;
  alive: boolean;
  rel: number;
  ofertas: TradeOffer[];
  botin: Partial<Reserve>;
  recruited: boolean;
  raidT: number;
}

export interface NPCState {
  id: number;
  cid: number;
  x: number;
  y: number;
  homeX: number;
  homeY: number;
  hp: number;
  maxHp: number;
  alive: boolean;
  faction: 'aliada' | 'neutral' | 'hostil';
  dmg: number;
  range: number;
  cd: number;
  isRaider: boolean;
}

export interface BaseEntry {
  cx: number;
  cy: number;
  radius: number;
  isCentral: boolean;
}

export interface BlueprintEntry {
  cellIdx: number;
  pieceId: string;
  progress: number;
  totalTime: number;
}

export interface UpgradeEntry {
  cellIdx: number;
  targetId: string;
  progress: number;
  totalTime: number;
}

export interface AlertMsg {
  id: number;
  text: string;
  level: 0 | 1 | 2;
  time: number;
}

export interface FxEvent {
  kind: 'shot' | 'hit' | 'trap' | 'build' | 'break' | 'death' | 'heal' | 'loot';
  x1: number;
  y1: number;
  x2?: number;
  y2?: number;
  ranged?: boolean;
  color?: string;
}

export interface SaveSlotSummary {
  slot: number;
  savedAt: string;
  time: number;
  day: number;
  waveN: number;
  kills: number;
  aliveCount: number;
}

export interface SurvivalRecord {
  id: string;
  date: string;
  day: number;
  time: number;
  waves: number;
  kills: number;
  explored: number;
  score: number;
  reason: string;
}

export interface GameOptions {
  masterVolume: number;
  muted: boolean;
  edgePan: boolean;
  showDamageNumbers: boolean;
  cameraSpeed: number;
  autoFollow: boolean;
}
