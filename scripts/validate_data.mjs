#!/usr/bin/env node
// Validador de datos (Node puro, sin deps): schemas, referencias cruzadas y
// bandas de balance del GDD §6. Corre en cualquier sitio con Node; no necesita Godot.
// Uso: node scripts/validate_data.mjs   (exit 0 = datos válidos)

import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const read = (f) => JSON.parse(readFileSync(join(root, "data", f), "utf8"));

const cards = read("cards.json");
const parts = read("parts.json");
const enemies = read("enemies.json");
const encounters = read("encounters.json");
const fusionRules = read("fusion_rules.json");
const rungs = read("rungs.json");

const errors = [];
const err = (msg) => errors.push(msg);

const OPS = new Set(["damage", "block", "draw", "energy", "apply_power", "heal", "exhaust_self", "flip", "pay_debt"]);
const TARGETS = new Set(["enemy", "self", "all_enemies"]);
// La escalera de la carne (pudredumbre → gangrena → lepra), la del oro
// (deuda → mora → embargo, sobre el JUGADOR), los elementales del mago
// (quemadura muerde y mengua; enredo muerde y NO se va solo) y los de siempre.
const POWERS = new Set(["strength", "pudredumbre", "gangrena", "lepra", "thorns", "regen",
  "deuda", "mora", "embargo", "quemadura", "enredo"]);
// DoTs que cuentan 1:1 como daño en las bandas de balance (diferidos y se
// pierden al matar: valoración conservadora, la misma del veneno).
const DOT_POWERS = new Set(["pudredumbre", "quemadura", "enredo"]);
const RARITIES = new Set(["starter", "common", "rare", "legendary"]);
// FAMILIES = las del CUERPO (partes, fusión, escalera). Cada mazo trae las
// suyas de carta, y una carta con familia de otro mazo es un dedazo que
// filtraría al pool equivocado sin que ningún test lo vea.
const FAMILIES = new Set(["fauces", "caparazon", "glandulas", "membranas", "ninguna"]);
const DECK_FAMILIES = {
  leproso: new Set([...FAMILIES]),
  coinflip: new Set(["contrato", "patrimonio", "interes", "influencia"]),
  mago: new Set(["fuego", "escarcha", "hierba", "arcano"]),
};
const CARD_FAMILIES = new Set(Object.values(DECK_FAMILIES).flatMap((s) => [...s]));
const DECKS = new Set(Object.keys(DECK_FAMILIES));
const STATS = new Set(["damage_bonus", "block_bonus", "pudredumbre_bonus", "block_on_turn_start", "heal_on_turn_start", "max_hp_bonus"]);
const KEYWORDS = new Set(["colmillos", "colmillos_por_nivel", "espinas_1", "espinas_por_nivel", "digestion", "digestion_por_nivel", "planeo", "planeo_por_nivel"]);
const MOVES = new Set(["attack", "block", "apply_power", "heal"]);

const uniq = (arr, what) => {
  const seen = new Set();
  for (const x of arr) {
    if (seen.has(x.id)) err(`${what}: id duplicado ${x.id}`);
    seen.add(x.id);
  }
  return seen;
};

const cardIds = uniq(cards, "cards");
const partIds = uniq(parts, "parts");
const enemyIds = uniq(enemies, "enemies");

// ---- cartas ----
const checkEffects = (effects, ctx) => {
  for (const e of effects) {
    if (!OPS.has(e.op)) err(`${ctx}: op desconocida "${e.op}"`);
    if (["damage", "block", "apply_power"].includes(e.op) && e.target !== undefined && !TARGETS.has(e.target))
      err(`${ctx}: target desconocido "${e.target}"`);
    if (e.op === "apply_power" && !POWERS.has(e.power)) err(`${ctx}: power desconocido "${e.power}"`);
    // La tirada anida sus dos brazos; se validan recursivo y no lleva amount.
    if (e.op === "flip") {
      for (const arm of ["win", "lose"]) {
        if (!Array.isArray(e[arm]) || e[arm].length === 0) err(`${ctx}: flip sin brazo ${arm}`);
        else checkEffects(e[arm], `${ctx} (flip ${arm})`);
      }
      continue;
    }
    if (e.op !== "exhaust_self" && e.op !== "apply_power" && typeof e.amount !== "number")
      err(`${ctx}: amount ausente en op ${e.op}`);
  }
};

// Daño de una lista de efectos para la banda de balance. Una tirada aporta su
// ESPERANZA: (daño del brazo cara + daño del brazo cruz) / 2 — así las cartas de
// moneda quedan dentro del mismo contrato aritmético que las planas.
const effDamage = (effects) => {
  let d = 0;
  for (const e of effects) {
    if (e.op === "damage") d += e.amount;
    if (e.op === "apply_power" && DOT_POWERS.has(e.power) && e.target !== "self") d += e.stacks;
    if (e.op === "flip") d += (effDamage(e.win ?? []) + effDamage(e.lose ?? [])) / 2;
  }
  return d;
};

for (const c of cards) {
  const ctx = `card ${c.id}`;
  if (!RARITIES.has(c.rarity)) err(`${ctx}: rareza "${c.rarity}"`);
  if (!CARD_FAMILIES.has(c.family)) err(`${ctx}: familia "${c.family}"`);
  if (c.deck !== undefined && !DECKS.has(c.deck)) err(`${ctx}: deck "${c.deck}"`);
  const deckOf = c.deck ?? "leproso";
  if (DECKS.has(deckOf) && !DECK_FAMILIES[deckOf].has(c.family))
    err(`${ctx}: familia "${c.family}" no casa con deck "${deckOf}"`);
  if (!["attack", "skill"].includes(c.type)) err(`${ctx}: type "${c.type}"`);
  if (c.cost < 0 || c.cost > 3) err(`${ctx}: coste ${c.cost} fuera de banda 0-3`);
  checkEffects(c.effects, ctx);
  if (c.upgrade?.effects) checkEffects(c.upgrade.effects, ctx + " (upgrade)");
  // Simbionte(X) (GDD §4.2): host carta o family:<familia>, zona declarada, efectos válidos.
  if (c.symbiosis !== undefined) {
    const s = c.symbiosis;
    if (!["played_this_combat", "in_hand"].includes(s.zone))
      err(`${ctx}: symbiosis.zone "${s.zone}" (solo played_this_combat | in_hand, D8)`);
    if (typeof s.host !== "string" || s.host === "") err(`${ctx}: symbiosis.host ausente`);
    else if (s.host.startsWith("family:")) {
      const fam = s.host.slice(7);
      if (!CARD_FAMILIES.has(fam) || fam === "ninguna") err(`${ctx}: symbiosis.host familia "${fam}"`);
    } else if (!cardIds.has(s.host)) err(`${ctx}: symbiosis.host "${s.host}" no existe`);
    else if (s.host === c.id) err(`${ctx}: una carta no puede ser su propio huésped`);
    if (!Array.isArray(s.effects) || s.effects.length === 0) err(`${ctx}: symbiosis.effects vacío`);
    else checkEffects(s.effects, ctx + " (symbiosis)");
  }
  if (c.implemented === false && c.rarity !== "legendary")
    err(`${ctx}: solo la legendaria-spec puede ir sin implementar (D6)`);
  // Banda de balance: daño EFECTIVO por energía de COMUNES entre 5 y 7 (GDD §6).
  // El veneno cuenta 1:1 (diferido y se pierde al matar: valoración conservadora).
  if (c.rarity === "common" && c.type === "attack") {
    const perEnergy = effDamage(c.effects) / Math.max(1, c.cost);
    if (perEnergy < 5 || perEnergy > 7) err(`${ctx}: ${perEnergy} daño/energía fuera de banda 5-7`);
  }
}

// ---- partes ----
for (const p of parts) {
  const ctx = `part ${p.id}`;
  if (!FAMILIES.has(p.family) || p.family === "ninguna") err(`${ctx}: familia "${p.family}"`);
  for (const [stat, v] of Object.entries(p.per_level)) {
    if (!STATS.has(stat)) err(`${ctx}: stat desconocido "${stat}"`);
    if (typeof v !== "number" || v < 0 || v > 2) err(`${ctx}: per_level.${stat}=${v} fuera de banda 0-2`);
  }
  for (const k of ["keyword_level_3", "keyword_level_5"]) {
    if (p[k] && !KEYWORDS.has(p[k])) err(`${ctx}: keyword desconocida "${p[k]}"`);
  }
}

// ---- enemigos ----
const starterAvgDmgPerTurn = 13; // ~2 zarpazos (12) y pico con 3; referencia del GDD §6
const normals = enemies.filter((e) => !e.is_boss && e.id !== "enemy_mantis_veterana");
for (const e of enemies) {
  const ctx = `enemy ${e.id}`;
  if (!partIds.has(e.part_drop)) err(`${ctx}: part_drop "${e.part_drop}" no existe`);
  if (!["cycle", "random"].includes(e.intent_mode)) err(`${ctx}: intent_mode "${e.intent_mode}"`);
  if (!Array.isArray(e.intents) || e.intents.length === 0) err(`${ctx}: sin intents (el pilar 4 exige información completa)`);
  for (const it of e.intents) {
    if (!MOVES.has(it.move)) err(`${ctx}: move "${it.move}"`);
    if (it.move === "apply_power" && !POWERS.has(it.power)) err(`${ctx}: power "${it.power}"`);
    if (!it.icon) err(`${ctx}: intent sin icono (los intents son visibles SIEMPRE)`);
  }
  // Banda: un normal muere en 3-6 turnos contra el deck starter.
  if (normals.includes(e)) {
    const turns = e.max_hp / starterAvgDmgPerTurn;
    if (turns < 1.5 || turns > 6) err(`${ctx}: ${e.max_hp} HP ≈ ${turns.toFixed(1)} turnos, fuera de banda`);
  }
}
const boss = enemies.find((e) => e.is_boss);
const avgNormalHp = normals.reduce((s, e) => s + e.max_hp, 0) / normals.length;
if (boss && (boss.max_hp < 3 * avgNormalHp || boss.max_hp > 4.5 * avgNormalHp))
  err(`boss ${boss.id}: ${boss.max_hp} HP fuera de banda 3-4.5× normal (${avgNormalHp.toFixed(0)})`);

// ---- encuentros ----
for (const [act, nodes] of Object.entries(encounters)) {
  for (const [i, n] of nodes.entries()) {
    const ctx = `${act}[${i}]`;
    if (!["combat", "elite", "rest", "boss"].includes(n.type)) err(`${ctx}: type "${n.type}"`);
    for (const eid of n.pool ?? []) {
      if (!enemyIds.has(eid)) err(`${ctx}: enemigo "${eid}" no existe`);
      // Suelo de fusión (GDD §4.1): el plasma solo existe tras la élite. Un
      // enemigo que pague plasma en un nodo "combat" normal rompe el suelo.
      const en = enemies.find((e) => e.id === eid);
      if (n.type === "combat" && en?.drops_plasma)
        err(`${ctx}: ${eid} paga plasma en un combate normal (rompe el suelo de fusión)`);
    }
  }
}

// ---- reglas de fusión (GDD §4.1) ----
// Ya no hay whitelist: todo par fusiona y aquí solo viven las EXCEPCIONES, así que
// la lista VACÍA es el estado normal y no un error.
if (!Array.isArray(fusionRules.incompatible))
  err("fusion_rules: falta la lista `incompatible` (puede estar vacía)");
const seenPairs = new Set();
for (const p of fusionRules.incompatible ?? []) {
  if (!Array.isArray(p) || p.length !== 2) { err(`fusion_rules.incompatible: par inválido ${JSON.stringify(p)}`); continue; }
  for (const fam of p) if (!FAMILIES.has(fam) || fam === "ninguna") err(`fusion_rules.incompatible: familia "${fam}"`);
  const key = [...p].sort().join("+");
  if (seenPairs.has(key)) err(`fusion_rules.incompatible: par duplicado ${key}`);
  seenPairs.add(key);
}

// ---- la escalera (data/rungs.json) ----
// La clave es <brazo>/<rango>+<rango>/<familia> y se construye en src/core/rung.gd.
// Un typo aquí no rompe nada en rojo: simplemente esa carta no sale nunca y la
// fusión cae al respaldo, que es el fallo más difícil de ver de todos.
const ARMS = new Set(["ascenso", "aberracion", "vestigio"]);
const RUNG_NUM = /^-?\d+(\.\d+)?$/;
let rungCount = 0;
for (const [key, card] of Object.entries(rungs)) {
  if (key === "_doc") continue;
  const ctx = `rungs ${key}`;
  rungCount++;
  const parts = key.split("/");
  if (parts.length !== 3) { err(`${ctx}: la clave necesita <brazo>/<rango>+<rango>/<familia>`); continue; }
  const [arm, pair, fam] = parts;
  if (!ARMS.has(arm)) err(`${ctx}: brazo "${arm}"`);
  const tiers = pair.split("+");
  if (tiers.length !== 2 || !tiers.every((t) => RUNG_NUM.test(t)))
    err(`${ctx}: par de rangos "${pair}" (se espera algo como 1+2 o 2+2.5)`);
  if (!FAMILIES.has(fam) || fam === "ninguna") err(`${ctx}: familia "${fam}"`);
  if (typeof card.name !== "string" || !card.name) err(`${ctx}: sin nombre`);
  if (!["attack", "skill"].includes(card.type)) err(`${ctx}: type "${card.type}"`);
  if (typeof card.cost !== "number" || card.cost < 0 || card.cost > 3)
    err(`${ctx}: coste ${card.cost} fuera de banda 0-3`);
  if (!Array.isArray(card.effects) || card.effects.length === 0) err(`${ctx}: sin efectos`);
  else checkEffects(card.effects, ctx);
}

// ---- resumen ----
if (errors.length) {
  console.error(`ROJO: ${errors.length} errores de datos:`);
  for (const e of errors) console.error("  - " + e);
  process.exit(1);
}
console.log(`VERDE: ${cards.length} cartas, ${rungCount} peldaños, ${parts.length} partes, ${enemies.length} enemigos, ${Object.values(encounters).flat().length} nodos — datos válidos y en banda.`);
