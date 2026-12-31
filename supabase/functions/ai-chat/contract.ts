type ObjectValue = Record<string, unknown>;
const object = (value: unknown): value is ObjectValue => !!value && typeof value === "object" && !Array.isArray(value);
const integer = (value: unknown, min: number, max: number): value is number => typeof value === "number" && Number.isInteger(value) && value >= min && value <= max;
const text = (value: unknown, max = 500): string => typeof value === "string" ? value.trim().slice(0, max) : "";
const normalize = (value: unknown): string => text(value).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();

const EXCLUDED_IDS = new Set([
  "incline_chest_machine_unilateral",
  "ex_009_incline_chest_machine_unilateral",
  "reverse_cable_crossover",
  "ex_023_reverse_cable_crossover",
  "cable_woodchop",
  "ex_078_cable_woodchop",
  "good_mornings_barbell",
  "ex_092_good_mornings_barbell",
  "hyperextension_isometric_hold",
  "ex_094_hyperextension_isometric_hold",
  "assisted_scapular_depression",
  "ex_095_assisted_scapular_depression",
  "chest_press_machine",
  "shoulder_press_machine",
  "t_bar_row",
]);

const EXCLUDED_NAMES = new Set([
  "pressinclinadounilateralenmaquina",
  "aperturainversaencrossover",
  "woodchopaltoabajo",
  "buenosdiasconbarra",
  "isometricodetroncoenbancodehiperextension",
  "descensoescapularasistido",
  "pressdepechoenmaquina",
  "pressdehombrosenmaquina",
  "remoenbarrat",
]);

const HOME_ONLY_IDS = new Set([
  "calf_raise",
  "glute_bridge",
  "wall_pushup",
  "bird_dog",
  "dead_bug",
  "march_in_place",
  "elevated_push_ups",
  "diamond_push_ups",
  "pull_ups",
  "superman_extension",
  "plank_hold",
]);

const normalizeCompact = (value: unknown): string => normalize(value).replace(/[^a-z0-9]/g, "");

const isExcluded = (entry: ObjectValue): boolean => {
  const id = typeof entry.id === "string" ? entry.id : "";
  const catalogId = typeof entry.catalogId === "string" ? entry.catalogId : "";
  const nameKey = normalizeCompact(entry.name);
  return EXCLUDED_IDS.has(id) || EXCLUDED_IDS.has(catalogId) || (nameKey.length > 0 && EXCLUDED_NAMES.has(nameKey));
};

const hasNegatedPreference = (prefs: string, targetPattern: string): boolean => {
  const re = new RegExp("\\b(?:sin|no|evitar|nada de)\\s+(?:(?:hacer|usar|quiero|me gusta\\w*)\\s+)*(?:el\\s+|la\\s+|los\\s+|las\\s+)?(?:" + targetPattern + ")\\b");
  return re.test(prefs);
};

const SPINE_EXCLUDED_IDS = new Set([
  "squat_barbell",
  "front_squat_barbell",
  "sumo_squat_barbell",
  "barbell_split_squat",
  "barbell_row",
  "rack_pull",
  "deadlift_conventional",
  "deadlift_sumo",
]);

const IGNORED_LIMITATIONS = new Set([
  "ninguna",
  "ninguno",
  "ninguna indicada",
  "sin limitaciones",
  "no",
  "sin lesiones", "sin molestias", "sin dolor", "no tengo lesiones",
  "no tengo molestias", "no tengo dolor", "no tengo limitaciones", "no me duele nada",
]);

const NEEDS_APPARATUS = new Set([
  "pull_ups", "parallel_dips", "hyperextension_45",
  "hyperextension_hip_extension", "elevated_push_ups",
]);

function requestedDays(message: unknown): number | undefined {
  const match = /\b([1-7]|un|uno|una|dos|tres|cuatro|cinco|seis|siete)\s*dias?\b/.exec(normalize(message));
  if (!match) return undefined;
  const words: Record<string, number> = {un:1, uno:1, una:1, dos:2, tres:3, cuatro:4, cinco:5, seis:6, siete:7};
  return words[match[1]] ?? Number(match[1]);
}

export function isPainReport(value: unknown): boolean {
  const cleaned = normalize(value).replace(/\b(?:(?:sin|no tengo) (?:dolor|molestias|lesiones)|no me duele nada|(?:ya )?no me duele(?:n)?(?=\s*(?:[.,;!?]|$)|\s+(?:el|la|los|las)\b))\b/g, "");
  return /\b(duele\w*|duelen|me duele|me dolio|esguince|desgarro|no puedo levantar|no puedo mover|no puedo cargar|me operaron|dolor\w*|molest\w*|lesion\w*|lastim\w*|pinchazo\w*|operad\w*|cirugia|fractura\w*|tendinitis|hernia\w*|inflam\w*|no puedo hacer|tengo prohibido)\b/.test(cleaned);
}

const zoneOptions: Record<string, Record<string, string>> = {
  "espalda baja": {
    "seated_row": "tolerado espalda baja: remo sentado en polea",
    "pallof_press": "tolerado espalda baja: press pallof",
    "cable_glute_kickback": "tolerado espalda baja: patada de gluteo en polea"
  },
  "hombro sensible": {
    "seated_row": "tolerado hombro sensible: remo sentado en polea",
    "preacher_curl_machine": "tolerado hombro sensible: curl predicador bilateral en maquina",
    "tricep_extension_machine": "tolerado hombro sensible: extension de triceps en maquina"
  },
  "cuello": {
    "leg_curl": "tolerado cuello: curl femoral",
    "leg_extension_bilateral": "tolerado cuello: extension de cuadriceps bilateral",
    "seated_hip_abduction_machine": "tolerado cuello: abduccion sentada en maquina",
    "leg_press_calf_raise": "tolerado cuello: elevacion de talones en prensa",
    "preacher_curl_machine": "tolerado cuello: curl predicador bilateral en maquina",
    "tricep_extension_machine": "tolerado cuello: extension de triceps en maquina"
  },
  "muneca": {
    "seated_row": "tolerado muneca: remo sentado en polea",
    "preacher_curl_machine": "tolerado muneca: curl predicador bilateral en maquina",
    "tricep_extension_machine": "tolerado muneca: extension de triceps en maquina",
    "pallof_press": "tolerado muneca: press pallof"
  }
};

const kneeOptions = new Map([
  ["seated_hip_abduction_machine", "tolerado: abduccion sentada en maquina"],
  ["glute_extension_machine", "tolerado: extension de gluteo en maquina"],
  ["leg_press_calf_raise", "tolerado: elevacion de talones en prensa"],
]);

export function isExerciseAllowed(canonical: ObjectValue, profile: ObjectValue): boolean {
  if (isExcluded(canonical)) return false;
  const limitations = text(profile.limitations, 4000).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
  const impact = canonical.id === "treadmill_run" || /salto|jump|pliometr/.test(normalize([canonical.name, canonical.movementPattern].join(" ")));
  const pattern = String(canonical.movementPattern ?? "");
  const muscleText = normalize([
    canonical.name,
    canonical.muscleGroup,
    ...(Array.isArray(canonical.primaryMuscles) ? canonical.primaryMuscles : []),
    ...(Array.isArray(canonical.secondaryMuscles) ? canonical.secondaryMuscles : []),
  ].join(" "));
  const upper = /push|pull|elbow|shoulder|shrug/.test(pattern) || /pecho|brazo|biceps|triceps|hombro|deltoide|dorsal/.test(muscleText);
  const lower = /squat|lunge|knee|hip_|hinge|plantar|cardio|ankle/.test(pattern) || /pierna|glute|cuadriceps|pantorrilla|isquio/.test(muscleText);

  if (limitations.length > 0 && !IGNORED_LIMITATIONS.has(limitations)) {
    const parts = new Set(limitations.split(/[,;\n]+/).map(v => v.trim()));
    for (const part of parts) {
      if (!part.trim() || IGNORED_LIMITATIONS.has(part.trim().replace(/[.!]+$/, ""))) continue;
      const zone = part.trim();
      const owner = Object.keys(zoneOptions).find(key => Object.values(zoneOptions[key]).includes(zone));
      if (owner) {
        if (!parts.has(owner)) return false;
        continue;
      }
      if (zone.startsWith("tolerado ")) return false;
      if (Object.hasOwn(zoneOptions, zone)) {
        const tag = zoneOptions[zone][String(canonical.id)];
        if (tag || zone === "cuello") {
          if (!tag || !parts.has(tag)) return false;
          continue;
        }
      }
      if ([...kneeOptions.values()].includes(part.trim())) {
        if (!limitations.split(/[,;\n]+/).some(v => v.trim() === "rodilla sensible")) return false;
        continue;
      }
      if (/^(?:no puedo (?:hacer|realizar)|evitar|sin) (?:las )?sentadillas?[.!]?$/.test(part.trim())) {
        if (normalize(canonical.name).includes("sentadilla") || ["squat", "belt_squat"].includes(pattern) ||
            (/(^|_)squat($|_)/.test(String(canonical.id)) && !String(canonical.id).includes("calf"))) return false;
        continue;
      }
      if (part.trim() === "rodilla sensible" && lower) {
        const tag = kneeOptions.get(String(canonical.id));
        if (!tag || !limitations.split(/[,;\n]+/).some(v => v.trim() === tag)) return false;
        continue;
      }
      if (/^(evitar|sin) (saltos|impacto)$/.test(part.trim())) {
        if (impact) return false;
        continue;
      }
      if (/fractura|cirugia|operad|agud|intens|severo|hernia|desgarro|esguince|postoperatorio|prohibid|no puedo|evitar|cervical/.test(part)) {
        return false;
      }
      const arm = /hombro|manguito|codo|muneca|brazo|mano|clavicula|pectoral/.test(part);
      const leg = /rodilla|menisco|rotula|tobillo|cadera|pierna|pie\b|talon|femoral|cuadriceps|gluteo|isquio/.test(part);
      const spine = /lumbar|espalda|columna|lumbalgia/.test(part);
      if ((!arm && !leg && !spine) || (arm && (upper || canonical.equipment === "barbell" || canonical.equipment === "dumbbell")) || (leg && lower)) {
        return false;
      }
      if (spine && (["barbell", "smith", "smith_machine"].includes(normalize(canonical.equipment)) || /hinge|core_flexion|core_rotation|vertical_push|shrug/.test(pattern) || /hiperextension|superman|barra|smith/.test(muscleText))) {
        return false;
      }
    }
  }

  if (limitations.includes("rodilla") && ["squat", "lunge", "knee_flexion", "cardio"].includes(pattern)) return false;
  if (limitations.includes("hombro") && ["vertical_push", "shoulder_abduction"].includes(pattern)) return false;
  if ((limitations.includes("lumbar") || limitations.includes("espalda") || limitations.includes("columna")) &&
      (pattern === "hinge" || pattern === "hinge_pull" || SPINE_EXCLUDED_IDS.has(String(canonical.id)))) {
    return false;
  }

  const equipment = normalize(profile.equipment);
  const place = normalize(profile.trainingLocation);
  const home = place.includes("casa") || place.includes("aire libre");
  const preferences = normalize(profile.preferences);

  if (hasNegatedPreference(preferences, "sentadillas?|squats?") &&
      (normalize(canonical.name).includes("sentadilla") ||
        (/(^|_)squat($|_)/.test(String(canonical.id)) && !String(canonical.id).includes("calf")))) return false;
  if (hasNegatedPreference(preferences, "press (?:militar|de hombros)") && pattern === "vertical_push") return false;
  if (hasNegatedPreference(preferences, "cardio") && canonical.type === "cardio") return false;
  if (hasNegatedPreference(preferences, "correr|impacto|saltos|trotar") && impact) return false;
  if (hasNegatedPreference(preferences, "mancuernas?") && canonical.equipment === "dumbbell") return false;
  if (hasNegatedPreference(preferences, "maquinas?") && canonical.equipment === "machine") return false;
  if (hasNegatedPreference(preferences, "barras?") && canonical.equipment === "barbell") return false;
  if (hasNegatedPreference(preferences, "poleas?|cables?") && canonical.equipment === "cable") return false;

  const bodyweightOnly = equipment.includes("sin equipo") || equipment.includes("peso corporal");
  if (!home && !bodyweightOnly && HOME_ONLY_IDS.has(String(canonical.id ?? ""))) return false;

  if ((home || equipment.includes("sin equipo")) && NEEDS_APPARATUS.has(String(canonical.id))) return false;
  if (canonical.equipment !== "bodyweight") {
    if (equipment.includes("sin equipo") || equipment.includes("peso corporal")) return false;
    if (equipment.includes("mancuerna") && !equipment.includes("maquina") && !equipment.includes("completo") && canonical.equipment !== "dumbbell") return false;
    if (home && !(equipment.includes("mancuerna") && canonical.equipment === "dumbbell")) return false;
  }
  return true;
}

export function filterAllowedCatalog(catalog: unknown, profile: unknown): ObjectValue[] {
  if (!Array.isArray(catalog)) return [];
  const result: ObjectValue[] = [];
  const seen = new Set<string>();
  for (const entry of catalog.slice(0, 500)) {
    if (!object(entry) || typeof entry.id !== "string" || isExcluded(entry)) continue;
    const stableId = String(entry.catalogId ?? entry.id);
    if (seen.has(stableId)) continue;
    if (object(profile) && !isExerciseAllowed(entry, profile)) continue;
    seen.add(stableId);
    result.push(entry);
  }
  return result;
}

const stripMarkdownJsonFence = (raw: string): string => {
  const trimmed = raw.trim();
  const match = trimmed.match(/^```(?:json)?\s*([\s\S]*?)\s*```$/i);
  return match ? match[1].trim() : trimmed;
};

const buildCatalogMap = (catalog: unknown): Map<string, ObjectValue> => {
  const known = new Map<string, ObjectValue>();
  if (Array.isArray(catalog)) {
    for (const e of catalog.slice(0, 500)) {
      if (object(e) && typeof e.id === "string" && !isExcluded(e)) {
        const stableId = String(e.catalogId ?? e.id);
        known.set(stableId, e);
        known.set(e.id, e);
      }
    }
  }
  return known;
};

const exerciseSeconds = (canonical: ObjectValue, e: ObjectValue): number =>
  45 + (canonical.type === "cardio"
    ? (e.targetMin as number) * 60
    : (e.sets as number) * ((e.targetMax as number) * 4 + 10) + ((e.sets as number) - 1) * (e.restSeconds as number));

const normalizeExercise = (canonical: ObjectValue, e: ObjectValue): ObjectValue => {
  const canonicalStableId = String(canonical.catalogId ?? canonical.id);
  const repsLabel = canonical.type === "cardio"
    ? (e.targetMin === e.targetMax ? `${e.targetMin} min` : `${e.targetMin}-${e.targetMax} min`)
    : `${e.targetMin}-${e.targetMax}`;
  return {
    ...canonical,
    id: canonical.id,
    catalogId: canonicalStableId,
    sets: e.sets,
    restSeconds: e.restSeconds,
    targetMin: e.targetMin,
    targetMax: e.targetMax,
    targetRir: e.targetRir,
    repetitions: repsLabel,
  };
};

export function sanitizeResponse(
  raw: string,
  catalog: unknown,
  current: unknown,
  profile: unknown,
  userMessage?: unknown,
): ObjectValue {
  const fallback = { type: "answer", reply: "No pude validar una propuesta segura. Intenta de nuevo o crea una rutina local desde tu evaluación." };
  const cleanedRaw = stripMarkdownJsonFence(raw);
  let value: unknown;
  try {
    value = JSON.parse(cleanedRaw);
  } catch {
    return cleanedRaw.startsWith("{") || cleanedRaw.startsWith("[")
      ? fallback
      : { type: "answer", reply: text(cleanedRaw, 6000) || fallback.reply };
  }
  if (!object(value) || !text(value.reply, 6000)) return fallback;
  const reply = text(value.reply, 6000);
  if (value.type === "answer" || value.type === "request_more_information") return { type: value.type, reply };
  if (!["propose_workout", "modify_workout", "replace_exercise"].includes(String(value.type)) || !object(value.payload)) return fallback;

  // Guardia de dolor en servidor: nunca devolver propuesta ante reporte de dolor.
  if (isPainReport(userMessage)) {
    return {
      type: "answer",
      reply: reply || "Pausá el movimiento que provoca dolor, consultá a un profesional de salud y actualizá tus limitaciones antes de modificar la rutina.",
    };
  }

  const payload = value.payload;
  const expected = object(current) && integer(current.version, 1, 1000000) ? current.version : 0;
  if (expected === 0 && value.type !== "propose_workout") return fallback;
  if (payload.expectedVersion !== expected || expected > 0 && (!object(current) || payload.expectedPlanId !== current.id)) return fallback;
  if (!object(payload.plan)) return fallback;
  const p = payload.plan;
  if (!text(p.name) || !text(p.goal) || !text(p.id) || p.version !== expected + 1 || !integer(p.plannedMinutes, 15, 240) || !integer(p.block, 1, 1000) || !integer(p.week, 1, 1000) || !text(p.changeReason) || !Number.isFinite(Date.parse(String(p.createdAt))) || !Array.isArray(p.days) || p.days.length < 1 || p.days.length > 7) return fallback;
  if (expected > 0 && object(current) && p.id !== current.id) return fallback;
  if (object(profile) && (typeof profile.daysPerWeek !== "number" || p.days.length > profile.daysPerWeek || typeof profile.minutesPerSession !== "number" || p.plannedMinutes > profile.minutesPerSession)) return fallback;

  const count = requestedDays(userMessage);
  if (count !== undefined && p.days.length !== count) {
    return {type: "answer", reply: "La propuesta no coincide con los días solicitados. Tu rutina sigue igual. Pedime otra propuesta."};
  }

  const known = buildCatalogMap(catalog);
  const chestPress = (exercise: ObjectValue) => exercise.compound === true &&
    (exercise.movementPattern === "horizontal_push" || exercise.movementPattern === "incline_push");
  const totalWeeks = integer(p.totalWeeks, 1, 12)
    ? p.totalWeeks
    : (object(current) && integer(current.totalWeeks, 1, 12) ? current.totalWeeks : 4);
  const recoveryNotes = text(p.recoveryNotes, 500);

  // Preservación quirúrgica para replace_exercise
  if (value.type === "replace_exercise") {
    if (!integer(payload.dayNumber, 1, 7) || !text(payload.exerciseId) || !object(current) || !Array.isArray(current.days)) {
      return fallback;
    }
    const targetDayNumber = payload.dayNumber;
    const rawTargetId = text(payload.exerciseId);
    const currentDay = current.days.find((d) => object(d) && d.dayNumber === targetDayNumber);
    const proposedDay = p.days.find((d) => object(d) && d.dayNumber === targetDayNumber);
    if (!object(currentDay) || !Array.isArray(currentDay.exercises) || !object(proposedDay) || !Array.isArray(proposedDay.exercises)) {
      return fallback;
    }
    if (currentDay.exercises.length !== proposedDay.exercises.length) return fallback;

    const targetIndex = currentDay.exercises.findIndex(
      (e) => object(e) && (String(e.catalogId ?? e.id ?? "") === rawTargetId || String(e.id ?? "") === rawTargetId),
    );
    if (targetIndex < 0) return fallback;

    const currentTarget = currentDay.exercises[targetIndex] as ObjectValue;
    const normalizedTargetId = String(currentTarget.catalogId ?? currentTarget.id);
    const proposedReplacement = proposedDay.exercises[targetIndex];
    if (!object(proposedReplacement)) return fallback;

    const lookupId = String(proposedReplacement.catalogId ?? proposedReplacement.id ?? "");
    if (EXCLUDED_IDS.has(lookupId) || EXCLUDED_IDS.has(String(proposedReplacement.id ?? ""))) return fallback;
    const canonical = known.get(lookupId) ?? known.get(String(proposedReplacement.id ?? ""));
    if (!canonical) return fallback;
    const canonicalStableId = String(canonical.catalogId ?? canonical.id);
    if (
      !integer(proposedReplacement.sets, 1, 6) ||
      !integer(proposedReplacement.restSeconds, canonical.type === "cardio" ? 0 : 15, 300) ||
      !integer(proposedReplacement.targetMin, 1, 50) ||
      !integer(proposedReplacement.targetMax, proposedReplacement.targetMin, 50) ||
      !integer(proposedReplacement.targetRir, 0, 4)
    ) {
      return fallback;
    }
    if (object(profile) && !isExerciseAllowed(canonical, profile)) return fallback;

    // Verificar no duplicación contra los demás ejercicios del día original
    const otherIds = new Set<string>();
    for (let i = 0; i < currentDay.exercises.length; i++) {
      if (i === targetIndex) continue;
      const other = currentDay.exercises[i];
      if (!object(other)) return fallback;
      otherIds.add(String(other.catalogId ?? other.id));
    }
    if (otherIds.has(canonicalStableId)) return fallback;

    const cleanReplacement = normalizeExercise(canonical, proposedReplacement);
    const updatedExercises = currentDay.exercises.map((item, idx) =>
      idx === targetIndex ? cleanReplacement : structuredClone(item as ObjectValue),
    );

    const warmupMinutes = integer(currentDay.warmupMinutes, 1, 30) ? currentDay.warmupMinutes : undefined;
    let seconds = warmupMinutes ? warmupMinutes * 60 : 300;
    let totalSets = 0;
    let chestPressCount = 0;
    for (const item of updatedExercises) {
      const entry = known.get(String(item.catalogId ?? item.id)) ?? known.get(String(item.id));
      if (!entry || (object(profile) && !isExerciseAllowed(entry, profile))) return fallback;
      if (chestPress(entry) && ++chestPressCount > 2) return fallback;
      const exSets = integer(item.sets, 1, 6) ? item.sets : 0;
      const exMax = integer(item.targetMax, 1, 50) ? item.targetMax : 10;
      const exMin = integer(item.targetMin, 1, 50) ? item.targetMin : exMax;
      const exRest = integer(item.restSeconds, 0, 300) ? item.restSeconds : 60;
      totalSets += exSets;
      seconds += 45 + (item.type === "cardio" ? exMin * 60 : exSets * (exMax * 4 + 10) + (exSets - 1) * exRest);
    }
    const estimatedMinutes = Math.ceil(seconds / 60);
    if (estimatedMinutes > p.plannedMinutes || object(profile) && normalize(profile.experience).includes("princip") && totalSets > 12) {
      return fallback;
    }

    const days: ObjectValue[] = current.days.map((d) => {
      const dayObj = d as ObjectValue;
      if (dayObj.dayNumber !== targetDayNumber) {
        return structuredClone(dayObj);
      }
      return {
        ...structuredClone(dayObj),
        exercises: updatedExercises,
        estimatedMinutes,
      };
    });

    const cleanPlan: ObjectValue = {
      id: text(p.id),
      name: text(p.name),
      goal: text(p.goal),
      version: p.version,
      createdAt: p.createdAt,
      startDate: typeof p.startDate === "string" && Number.isFinite(Date.parse(p.startDate)) ? p.startDate : p.createdAt,
      block: p.block,
      week: p.week,
      totalWeeks,
      plannedMinutes: p.plannedMinutes,
      source: "ai",
      changeReason: text(p.changeReason),
      isDemo: false,
      days,
    };
    if (recoveryNotes) cleanPlan.recoveryNotes = recoveryNotes;

    return {
      type: "replace_exercise",
      reply,
      payload: {
        expectedVersion: expected,
        expectedPlanId: expected > 0 && object(current) ? current.id : null,
        dayNumber: targetDayNumber,
        exerciseId: normalizedTargetId,
        plan: cleanPlan,
      },
    };
  }

  const dayIds = new Set<number>();
  const days: ObjectValue[] = [];
  for (const day of p.days) {
    if (!object(day) || !integer(day.dayNumber, 1, 7) || dayIds.has(day.dayNumber) || !Array.isArray(day.exercises) || day.exercises.length < 1 || day.exercises.length > 12) return fallback;
    dayIds.add(day.dayNumber);
    const warmupMinutes = integer(day.warmupMinutes, 1, 30) ? day.warmupMinutes : undefined;
    const warmupSummary = text(day.warmupSummary, 400);
    const recommendedRecoveryHours = integer(day.recommendedRecoveryHours, 12, 168) ? day.recommendedRecoveryHours : undefined;
    const ids = new Set<string>();
    const exercises: ObjectValue[] = [];
    let seconds = warmupMinutes ? warmupMinutes * 60 : 300;
    let totalSets = 0;
    let chestPressCount = 0;

    for (const e of day.exercises) {
      if (!object(e)) return fallback;
      const lookupId = String(e.catalogId ?? e.id ?? "");
      if (EXCLUDED_IDS.has(lookupId) || EXCLUDED_IDS.has(String(e.id ?? ""))) return fallback;
      const canonical = known.get(lookupId) ?? known.get(String(e.id ?? ""));
      if (!canonical) return fallback;
      const canonicalStableId = String(canonical.catalogId ?? canonical.id);
      if (ids.has(canonicalStableId) || !integer(e.sets, 1, 6) || !integer(e.restSeconds, canonical.type === "cardio" ? 0 : 15, 300) || !integer(e.targetMin, 1, 50) || !integer(e.targetMax, e.targetMin, 50) || !integer(e.targetRir, 0, 4)) return fallback;
      if (object(profile) && !isExerciseAllowed(canonical, profile)) return fallback;

      if (chestPress(canonical) && ++chestPressCount > 2) return fallback;
      ids.add(canonicalStableId);
      totalSets += e.sets;
      seconds += exerciseSeconds(canonical, e);
      exercises.push(normalizeExercise(canonical, e));
    }

    const estimatedMinutes = Math.ceil(seconds / 60);
    if (estimatedMinutes > p.plannedMinutes || object(profile) && normalize(profile.experience).includes("princip") && totalSets > 12) return fallback;

    const cleanDay: ObjectValue = {
      dayNumber: day.dayNumber,
      title: text(day.title),
      focus: text(day.focus),
      exercises,
      estimatedMinutes,
    };
    if (warmupMinutes !== undefined) cleanDay.warmupMinutes = warmupMinutes;
    if (warmupSummary) cleanDay.warmupSummary = warmupSummary;
    if (recommendedRecoveryHours !== undefined) cleanDay.recommendedRecoveryHours = recommendedRecoveryHours;
    days.push(cleanDay);
  }

  const cleanPlan: ObjectValue = {
    id: text(p.id),
    name: text(p.name),
    goal: text(p.goal),
    version: p.version,
    createdAt: p.createdAt,
    startDate: typeof p.startDate === "string" && Number.isFinite(Date.parse(p.startDate)) ? p.startDate : p.createdAt,
    block: p.block,
    week: p.week,
    totalWeeks,
    plannedMinutes: p.plannedMinutes,
    source: "ai",
    changeReason: text(p.changeReason),
    isDemo: false,
    days,
  };
  if (recoveryNotes) cleanPlan.recoveryNotes = recoveryNotes;

  return {
    type: value.type,
    reply,
    payload: {
      expectedVersion: expected,
      expectedPlanId: expected > 0 && object(current) ? current.id : null,
      plan: cleanPlan,
    },
  };
}
