import assert from 'node:assert/strict';
import { readFile, writeFile, mkdtemp } from 'node:fs/promises';
import { stripTypeScriptTypes } from 'node:module';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { join, dirname, resolve } from 'node:path';
import { tmpdir } from 'node:os';

// Ejecutable con Node >= 22. Sin llamadas a red ni lectura de secretos.
export async function runContractTests(
  base = dirname(fileURLToPath(import.meta.url)),
) {
  let count = 0;
  const testAssert = (actual, expected, message) => {
    assert.equal(actual, expected, message);
    count++;
  };

  const temp = await mkdtemp(join(tmpdir(), 'fitbody-contract-'));
  const source = await readFile(join(base, 'contract.ts'), 'utf8');
  await writeFile(join(temp, 'contract.mjs'), stripTypeScriptTypes(source));
  const { sanitizeResponse } = await import(
    pathToFileURL(join(temp, 'contract.mjs')).href
  );
  const catalog = JSON.parse(
    await readFile(join(base, 'catalog.json'), 'utf8'),
  );
  const index = stripTypeScriptTypes(
    await readFile(join(base, 'index.ts'), 'utf8'),
  )
    .replace(
      "import trainingCatalog from './catalog.json' with { type: 'json' };",
      'const trainingCatalog = ' + JSON.stringify(catalog) + ';',
    )
    .replace("from './contract.ts'", "from './contract.mjs'");
  await writeFile(join(temp, 'index.mjs'), index);
  let handler;
  const original = globalThis.Deno;
  globalThis.Deno = {
    serve: (callback) => {
      handler = callback;
    },
    env: {
      get: () => {
        throw new Error('No se leen variables de entorno en pruebas.');
      },
    },
  };
  try {
    await import(pathToFileURL(join(temp, 'index.mjs')).href);
  } finally {
    globalThis.Deno = original;
  }
  testAssert(typeof handler, 'function', 'Deno handler exportado');
  const action = {
    type: 'propose_workout',
    reply: 'Propuesta',
    payload: {
      expectedVersion: 0,
      expectedPlanId: null,
      plan: {
        id: 'plan_test',
        name: 'Prueba',
        goal: 'Fuerza',
        version: 1,
        createdAt: '2026-09-18T00:00:00Z',
        block: 1,
        week: 1,
        plannedMinutes: 30,
        changeReason: 'Inicial',
        days: [
          {
            dayNumber: 1,
            title: 'Día 1',
            focus: 'General',
            exercises: [
              {
                id: 'dumbbell_row',
                sets: 2,
                restSeconds: 60,
                targetMin: 10,
                targetMax: 12,
                targetRir: 2,
              },
            ],
          },
        ],
      },
    },
  };
  const check = (a, profile = null, current = null) =>
    sanitizeResponse(JSON.stringify(a), catalog, current, profile);
  testAssert(check(action).type, 'propose_workout');
  testAssert(
    check(action).payload.plan.days[0].exercises[0].movementPattern,
    'horizontal_pull',
  );
  for (const [field, value] of [
    ['id', 'unknown'],
    ['sets', 99],
    ['restSeconds', 999],
    ['targetRir', 7],
    ['targetMin', -1],
  ]) {
    const invalid = structuredClone(action);
    invalid.payload.plan.days[0].exercises[0][field] = value;
    testAssert(check(invalid).type, 'answer');
  }
  const duplicate = structuredClone(action);
  duplicate.payload.plan.days[0].exercises.push(
    duplicate.payload.plan.days[0].exercises[0],
  );
  testAssert(check(duplicate).type, 'answer');
  const stale = structuredClone(action);
  stale.payload.expectedVersion = 2;
  testAssert(check(stale).type, 'answer');
  const knee = structuredClone(action);
  knee.payload.plan.days[0].exercises[0].id = 'goblet_squat';
  testAssert(
    check(knee, {
      daysPerWeek: 2,
      minutesPerSession: 30,
      limitations: 'rodilla',
    }).type,
    'answer',
  );

  // Parity Tests
  // 1. Mancuernas + preferencia sin mancuernas -> rechaza
  testAssert(
    check(action, {
      daysPerWeek: 2,
      minutesPerSession: 30,
      preferences: 'sin mancuernas',
    }).type,
    'answer',
    'Rechaza mancuerna con preferencia sin mancuernas',
  );

  // 2. Máquina + preferencia sin máquinas -> rechaza
  const machineAction = structuredClone(action);
  machineAction.payload.plan.days[0].exercises[0].id = 'lat_pulldown';
  testAssert(
    check(machineAction, {
      daysPerWeek: 2,
      minutesPerSession: 30,
      preferences: 'sin maquinas',
    }).type,
    'answer',
    'Rechaza máquina con preferencia sin máquinas',
  );

  // 3. Aire libre + sin equipo -> rechaza mancuerna, acepta bodyweight
  testAssert(
    check(action, {
      daysPerWeek: 2,
      minutesPerSession: 30,
      trainingLocation: 'Aire libre',
      equipment: 'Sin equipo',
    }).type,
    'answer',
    'Rechaza mancuerna al aire libre sin equipo',
  );
  const bwAction = structuredClone(action);
  bwAction.payload.plan.days[0].exercises[0].id = 'calf_raise';
  testAssert(
    check(bwAction, {
      daysPerWeek: 2,
      minutesPerSession: 30,
      trainingLocation: 'Aire libre',
      equipment: 'Sin equipo',
    }).type,
    'propose_workout',
    'Acepta bodyweight al aire libre sin equipo',
  );

  // 4. Casa con equipamiento incompatible (máquina en casa con mancuernas) -> rechaza
  testAssert(
    check(machineAction, {
      daysPerWeek: 2,
      minutesPerSession: 30,
      trainingLocation: 'Casa',
      equipment: 'Mancuernas y bandas',
    }).type,
    'answer',
    'Rechaza máquina en casa',
  );

  // Punto 6: ejercicios de gimnasio más allá del índice 100 deben ser aceptados
  for (const tailId of [
    'bicep_curl_barbell',
    'tricep_extension_dumbbell',
    'incline_bench_dumbbell_row',
    'low_pulley_row',
    'dumbbell_pullover',
    'parallel_dips',
  ]) {
    const tailAction = structuredClone(action);
    tailAction.payload.plan.days[0].exercises[0].id = tailId;
    testAssert(
      check(tailAction).type,
      'propose_workout',
      `Acepta ejercicio de gimnasio después del índice 100: ${tailId}`,
    );
  }

  // Los de casa están bloqueados en Gimnasio, pero permitidos en Casa / Sin equipo
  const gymProfile = {
    daysPerWeek: 2,
    minutesPerSession: 30,
    trainingLocation: 'Gimnasio',
    equipment: 'Gimnasio completo',
  };
  for (const homeId of ['wall_pushup', 'plank_hold', 'pull_ups']) {
    const homeAction = structuredClone(action);
    homeAction.payload.plan.days[0].exercises[0].id = homeId;
    testAssert(
      check(homeAction, gymProfile).type,
      'answer',
      `Rechaza ejercicio de casa en Gimnasio: ${homeId}`,
    );
  }
  const dipsAction = structuredClone(action);
  dipsAction.payload.plan.days[0].exercises[0].id = 'parallel_dips';
  testAssert(
    check(dipsAction, gymProfile).type,
    'propose_workout',
    'Acepta Fondos en paralelas en Gimnasio',
  );
  for (const homeId of ['glute_bridge', 'plank_hold', 'calf_raise']) {
    const homeAction = structuredClone(action);
    homeAction.payload.plan.days[0].exercises[0].id = homeId;
    testAssert(
      check(homeAction, {
        daysPerWeek: 2,
        minutesPerSession: 30,
        trainingLocation: 'Casa',
        equipment: 'Sin equipo',
      }).type,
      'propose_workout',
      `Acepta ejercicio de casa en modo Casa/Sin equipo: ${homeId}`,
    );
  }

  // Punto 6: los 9 ejercicios retirados por el gimnasio se rechazan siempre
  for (const excludedId of [
    'incline_chest_machine_unilateral',
    'ex_009_incline_chest_machine_unilateral',
    'reverse_cable_crossover',
    'ex_023_reverse_cable_crossover',
    'cable_woodchop',
    'ex_078_cable_woodchop',
    'good_mornings_barbell',
    'ex_092_good_mornings_barbell',
    'hyperextension_isometric_hold',
    'ex_094_hyperextension_isometric_hold',
    'assisted_scapular_depression',
    'ex_095_assisted_scapular_depression',
    'chest_press_machine',
    'shoulder_press_machine',
    't_bar_row',
  ]) {
    const bad = structuredClone(action);
    bad.payload.plan.days[0].exercises[0].id = excludedId;
    testAssert(
      check(bad).type,
      'answer',
      `Rechaza ejercicio excluido: ${excludedId}`,
    );
  }

  // Punto 6: preserva catalogId, mediaUrl y mediaStatus usando id o catalogId
  const videoAction = structuredClone(action);
  videoAction.payload.plan.days[0].exercises[0].id = 'bench_press_barbell';
  const videoRes = check(videoAction);
  testAssert(videoRes.type, 'propose_workout');
  testAssert(
    videoRes.payload.plan.days[0].exercises[0].catalogId,
    'ex_001_bench_press_barbell',
    'Preserva catalogId canónico',
  );
  testAssert(
    videoRes.payload.plan.days[0].exercises[0].mediaStatus,
    'video',
    'Preserva mediaStatus video',
  );
  testAssert(
    Boolean(videoRes.payload.plan.days[0].exercises[0].mediaUrl?.includes('supabase.co')),
    true,
    'Preserva mediaUrl oficial',
  );

  // Punto 6: preferencias alineadas con Flutter + cardio "8 min" + campos Punto 5
  const cardioAction = structuredClone(action);
  cardioAction.payload.plan.plannedMinutes = 45;
  cardioAction.payload.plan.recoveryNotes = 'Deja 48 h entre sesiones.';
  cardioAction.payload.plan.days[0].warmupMinutes = 6;
  cardioAction.payload.plan.days[0].warmupSummary = '6 min: movilidad general.';
  cardioAction.payload.plan.days[0].recommendedRecoveryHours = 48;
  cardioAction.payload.plan.days[0].exercises[0] = {
    id: 'treadmill_walk',
    sets: 1,
    restSeconds: 0,
    targetMin: 8,
    targetMax: 8,
    targetRir: 2,
  };
  const cardioRes = check(cardioAction);
  testAssert(cardioRes.type, 'propose_workout');
  testAssert(cardioRes.payload.plan.days[0].exercises[0].repetitions, '8 min');
  testAssert(cardioRes.payload.plan.days[0].warmupMinutes, 6);
  testAssert(cardioRes.payload.plan.days[0].recommendedRecoveryHours, 48);
  testAssert(cardioRes.payload.plan.recoveryNotes, 'Deja 48 h entre sesiones.');

  testAssert(
    check(cardioAction, {
      daysPerWeek: 2,
      minutesPerSession: 45,
      preferences: 'sin cardio',
    }).type,
    'answer',
    'Rechaza cardio con preferencia sin cardio',
  );
  const barbellAction = structuredClone(action);
  barbellAction.payload.plan.days[0].exercises[0].id = 'bench_press_barbell';
  testAssert(
    check(barbellAction, {
      daysPerWeek: 2,
      minutesPerSession: 30,
      preferences: 'no me gustan las barras',
    }).type,
    'answer',
    'Rechaza barra con negación natural',
  );
  const cableAction = structuredClone(action);
  cableAction.payload.plan.days[0].exercises[0].id = 'rope_tricep_pushdown';
  testAssert(
    check(cableAction, {
      daysPerWeek: 2,
      minutesPerSession: 30,
      preferences: 'sin poleas',
    }).type,
    'answer',
    'Rechaza polea con preferencia sin poleas',
  );
  const runAction = structuredClone(cardioAction);
  runAction.payload.plan.days[0].exercises[0].id = 'treadmill_run';
  testAssert(
    check(runAction, {
      daysPerWeek: 2,
      minutesPerSession: 45,
      preferences: 'sin correr',
    }).type,
    'answer',
    'Rechaza carrera con preferencia sin correr',
  );

  testAssert(
    sanitizeResponse('{broken', catalog, null, null).type,
    'answer',
  );
  testAssert(
    sanitizeResponse('Hola', catalog, null, null).reply,
    'Hola',
  );

  return `${count} comprobaciones de contrato y sintaxis TypeScript correctas`;
}

if (
  process.argv[1] &&
  resolve(process.argv[1]) === fileURLToPath(import.meta.url)
) {
  runContractTests()
    .then((summary) => {
      console.log(summary);
      process.exit(0);
    })
    .catch((err) => {
      console.error(err);
      process.exit(1);
    });
}
