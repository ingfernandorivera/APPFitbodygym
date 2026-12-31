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
  const { sanitizeResponse, isPainReport, isExerciseAllowed } = await import(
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
  const repetitive = structuredClone(action);
  const pressDay = repetitive.payload.plan.days[0];
  pressDay.exercises = ['dumbbell_press', 'incline_dumbbell_press', 'bench_press_barbell']
    .map(id => ({...pressDay.exercises[0], id}));
  testAssert(check(repetitive).type, 'answer');
  pressDay.exercises.pop();
  testAssert(check(repetitive).type, 'propose_workout');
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
  // Las mismas opciones que envía la evaluación de Flutter.
  const available = (profile) => catalog.filter(e => isExerciseAllowed(e, profile)).map(e => e.id);
  const profile = { daysPerWeek: 3, minutesPerSession: 45, equipment: 'Gimnasio completo' };
  const unrestricted = available(profile);
  for (const limitations of ['Sin molestias', 'Sin dolor', 'No tengo lesiones', 'No tengo dolor.']) {
    testAssert(available({...profile, limitations}).join(), unrestricted.join(), limitations);
  }
  const limited = available({...profile,limitations:'Espalda baja, Rodilla sensible'});
  for(const id of ['close_grip_bench_press','close_grip_incline_bench_press','bench_press_barbell','squat_barbell','hip_thrust_smith','leg_press']) {
    testAssert(limited.includes(id),false,id);
  }
  testAssert(limited.includes('dumbbell_curl'),true);
  for (const [id, label] of [
    ['seated_hip_abduction_machine','Abducción sentada en máquina'],
    ['glute_extension_machine','Extensión de glúteo en máquina'],
    ['leg_press_calf_raise','Elevación de talones en prensa'],
  ]) {
    const limitations = 'Espalda baja, Rodilla sensible, Tolerado: ' + label;
    testAssert(limited.includes(id), false);
    testAssert(available({...profile, limitations}).includes(id), true);
    for (const extra of [', Menisco', ', Dolor de rodilla', ', Cirugía', ', Cadera']) {
      testAssert(available({...profile, limitations:limitations+extra}).includes(id), false);
    }
    testAssert(available({...profile, limitations, preferences:'sin máquinas'}).includes(id), false);
  }
  const rowZones = ['Espalda baja', 'Hombro sensible', 'Muñeca'];
  const approvedRow = rowZones.map(zone => 'Tolerado ' + zone + ': Remo sentado en polea');
  const listFor = (...parts) => available({...profile, limitations:parts.join(', ')});
  for (let mask = 0; mask < 8; mask++) {
    testAssert(listFor(...rowZones, ...approvedRow.filter((_,i) => mask & (1<<i))).includes('seated_row'), mask === 7);
  }
  testAssert(listFor(...rowZones, ...approvedRow, 'Codo').includes('seated_row'), false);
  testAssert(listFor('Cuello').length, 0);
  testAssert(listFor('Cuello','Tolerado Cuello: Curl femoral').join(), 'leg_curl');
  testAssert(listFor('Cuello','Tolerado Cuello: Curl femoral','Rodilla sensible').length, 0);
  testAssert(listFor('Cuello','Tolerado Cuello: Curl femoral','Cirugía cervical').length, 0);
  const wrist = available({...profile, limitations:'Muñeca'});
  testAssert(wrist.length > 0, true);
  testAssert(wrist.join(), available({...profile, limitations:'Muneca'}).join());
  testAssert(available({...profile, limitations:'Sin molestias, Rodilla'}).join(), available({...profile, limitations:'Rodilla'}).join());
  testAssert(available({...profile, limitations:'Evitar saltos'}).includes('treadmill_run'), false);
  testAssert(available({...profile, limitations:'Evitar saltos'}).length > 0, true);
  testAssert(available({...profile, limitations:'Cuello'}).length, 0);
  testAssert(isPainReport('No me duele nada'), false);
  testAssert(isPainReport('Ya no me duele el hombro'), false);
  testAssert(isPainReport('No me duele nada, pero me molesta el hombro'), true);
  testAssert(isPainReport('No me duele mucho la rodilla'), true);
  const home = available({...profile, trainingLocation:'Casa', equipment:'Sin equipo'});
  for (const id of ['parallel_dips','pull_ups','hyperextension_45','hyperextension_hip_extension','elevated_push_ups']) {
    testAssert(home.includes(id), false, id);
  }
  testAssert(home.includes('glute_bridge'), true);
  testAssert(available({...profile, preferences:'no quiero hacer sentadillas'}).includes('squat_barbell'), false);
  testAssert(available({...profile, preferences:'sin press militar'}).includes('military_press_smith'), false);
  for (const message of ['Quiero una rutina de 3 días','Quiero una rutina de tres días']) {
    testAssert(sanitizeResponse(JSON.stringify(action),catalog,null,profile,message).type, 'answer');
  }
  testAssert(sanitizeResponse(JSON.stringify(action),catalog,null,profile,'Quiero una rutina de un día').type, 'propose_workout');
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

  // Punto 9: Markdown code fence stripping, totalWeeks, pain guard, modify/replace validation
  testAssert(
    sanitizeResponse('```json\n' + JSON.stringify(action) + '\n```', catalog, null, null).type,
    'propose_workout',
    'Extrae JSON envuelto en bloque Markdown',
  );
  const modifyWithoutCurrent = structuredClone(action);
  modifyWithoutCurrent.type = 'modify_workout';
  testAssert(
    check(modifyWithoutCurrent, null, null).type,
    'answer',
    'Rechaza modify_workout sin rutina previa',
  );
  const actionWithWeeks = structuredClone(action);
  actionWithWeeks.payload.plan.totalWeeks = 6;
  testAssert(
    check(actionWithWeeks).payload.plan.totalWeeks,
    6,
    'Preserva totalWeeks en plan nuevo',
  );
  testAssert(
    isPainReport('Me duele la rodilla al bajar'),
    true,
    'Detecta reporte de dolor',
  );
  testAssert(
    isPainReport('Entreno sin dolor y sin molestias'),
    false,
    'No marca falso positivo cuando niega dolor',
  );
  testAssert(
    sanitizeResponse(JSON.stringify(action), catalog, null, null, 'me duele la rodilla').type,
    'answer',
    'Guardia de dolor degrada propuesta a answer',
  );
  const reqInfo = {
    type: 'request_more_information',
    reply: '¿Qué ejercicio quieres cambiar?',
    payload: { extra: true },
  };
  const reqInfoRes = sanitizeResponse(JSON.stringify(reqInfo), catalog, null, null);
  testAssert(reqInfoRes.type, 'request_more_information', 'Permite request_more_information');
  testAssert(reqInfoRes.payload, undefined, 'Omite payload en request_more_information');

  // Punto 9: replace_exercise quirúrgico preservando byte a byte otros días y ejercicios
  const currentPlan = {
    id: 'plan_active_9',
    name: 'Torso / Pierna',
    goal: 'Ganar masa muscular',
    version: 2,
    createdAt: '2026-09-18T00:00:00Z',
    block: 1,
    week: 2,
    totalWeeks: 4,
    plannedMinutes: 60,
    changeReason: 'Base',
    days: [
      {
        dayNumber: 1,
        title: 'Torso A',
        focus: 'Pecho',
        exercises: [
          {
            id: 'bench_press_barbell',
            catalogId: 'ex_001_bench_press_barbell',
            name: 'Press de banca plano con barra',
            sets: 3,
            restSeconds: 90,
            targetMin: 8,
            targetMax: 10,
            targetRir: 2,
            type: 'strength',
          },
          {
            id: 'seated_row',
            catalogId: 'ex_018_seated_row',
            name: 'Remo sentado en polea',
            sets: 3,
            restSeconds: 90,
            targetMin: 10,
            targetMax: 12,
            targetRir: 2,
            type: 'strength',
          },
        ],
      },
      {
        dayNumber: 2,
        title: 'Pierna A',
        focus: 'Tren inferior',
        exercises: [
          {
            id: 'leg_press',
            catalogId: 'ex_049_leg_press',
            name: 'Prensa inclinada de piernas',
            sets: 3,
            restSeconds: 120,
            targetMin: 10,
            targetMax: 12,
            targetRir: 2,
            type: 'strength',
          },
        ],
      },
    ],
  };
  const validReplace = {
    type: 'replace_exercise',
    reply: 'Sustituí solo el press con barra por press con mancuernas.',
    payload: {
      expectedVersion: 2,
      expectedPlanId: 'plan_active_9',
      dayNumber: 1,
      exerciseId: 'bench_press_barbell',
      plan: {
        ...structuredClone(currentPlan),
        version: 3,
        changeReason: 'Cambio puntual de press',
        days: [
          {
            ...structuredClone(currentPlan.days[0]),
            exercises: [
              {
                id: 'dumbbell_press',
                sets: 3,
                restSeconds: 90,
                targetMin: 8,
                targetMax: 10,
                targetRir: 2,
              },
              structuredClone(currentPlan.days[0].exercises[1]),
            ],
          },
          structuredClone(currentPlan.days[1]),
        ],
      },
    },
  };
  const replaceRes = check(validReplace, { daysPerWeek: 4, minutesPerSession: 60 }, currentPlan);
  testAssert(replaceRes.type, 'replace_exercise', 'Acepta replace_exercise válido');
  testAssert(
    replaceRes.payload.exerciseId,
    'ex_001_bench_press_barbell',
    'Normaliza exerciseId al stableId del plan actual',
  );
  testAssert(
    replaceRes.payload.plan.days[0].exercises[0].id,
    'dumbbell_press',
    'Reemplaza solo el ejercicio objetivo',
  );
  testAssert(
    JSON.stringify(replaceRes.payload.plan.days[0].exercises[1]),
    JSON.stringify(currentPlan.days[0].exercises[1]),
    'Conserva intacto otro ejercicio del mismo día',
  );
  testAssert(
    JSON.stringify(replaceRes.payload.plan.days[1]),
    JSON.stringify(currentPlan.days[1]),
    'Conserva intacto el resto de días',
  );
  testAssert(replaceRes.payload.plan.totalWeeks, 4, 'Preserva totalWeeks del plan activo');

  const missingReplace = structuredClone(validReplace);
  missingReplace.payload.exerciseId = 'no_existe';
  testAssert(
    check(missingReplace, { daysPerWeek: 4, minutesPerSession: 60 }, currentPlan).type,
    'answer',
    'Rechaza replace_exercise con exerciseId inexistente',
  );
  const dupReplace = structuredClone(validReplace);
  dupReplace.payload.plan.days[0].exercises[0].id = 'seated_row';
  testAssert(
    check(dupReplace, { daysPerWeek: 4, minutesPerSession: 60 }, currentPlan).type,
    'answer',
    'Rechaza replace_exercise que duplica ejercicio en el mismo día',
  );

  // Punto 9: pruebas HTTP simuladas del handler de index.ts (sin red real)
  const runHandlerTest = async ({ method = 'POST', headers = {}, env = {}, profileRow = null, openAiReply = null, body = null }) => {
    const prevDeno = globalThis.Deno;
    const prevFetch = globalThis.fetch;
    let capturedOpenAiBody = null;
    globalThis.Deno = {
      serve: () => {},
      env: { get: (k) => env[k] },
    };
    globalThis.fetch = async (url, opts) => {
      const u = String(url);
      if (u.endsWith('/auth/v1/user')) {
        return new Response(JSON.stringify({ id: 'user_123' }), { status: 200 });
      }
      if (u.includes('/rest/v1/member_profiles')) {
        return new Response(JSON.stringify(profileRow ? [profileRow] : []), { status: 200 });
      }
      if (u.includes('api.openai.com')) {
        capturedOpenAiBody = JSON.parse(String(opts?.body || '{}'));
        return new Response(
          JSON.stringify({ choices: [{ message: { content: typeof openAiReply === 'string' ? openAiReply : JSON.stringify(openAiReply) } }] }),
          { status: 200 },
        );
      }
      return new Response('{}', { status: 404 });
    };
    try {
      const req = new Request('https://example.supabase.co/functions/v1/ai-chat', {
        method,
        headers: { 'Content-Type': 'application/json', ...headers },
        body: method === 'POST' ? JSON.stringify(body ?? {}) : undefined,
      });
      const res = await handler(req);
      const data = method === 'OPTIONS' ? await res.text() : await res.json();
      return { status: res.status, data, capturedOpenAiBody };
    } finally {
      globalThis.Deno = prevDeno;
      globalThis.fetch = prevFetch;
    }
  };

  const baseEnv = {
    OPENAI_API_KEY: 'test-key',
    SUPABASE_URL: 'https://test.supabase.co',
    SUPABASE_ANON_KEY: 'test-anon',
  };
  const authHeaders = { Authorization: 'Bearer valid-token' };

  testAssert((await runHandlerTest({ method: 'OPTIONS' })).status, 200, 'OPTIONS responde 200');
  testAssert((await runHandlerTest({ method: 'GET' })).status, 405, 'GET responde 405');
  testAssert((await runHandlerTest({ env: baseEnv, body: { message: 'Hola' } })).status, 401, 'Sin Authorization responde 401');

  const revokedRes = await runHandlerTest({
    env: baseEnv,
    headers: authHeaders,
    profileRow: { app_access_status: 'revoked', membership_active: true, membership_end: '2099-12-31' },
    body: { message: 'Hola' },
  });
  testAssert(revokedRes.status, 403, 'Acceso revocado responde 403');

  const expiredRes = await runHandlerTest({
    env: baseEnv,
    headers: authHeaders,
    profileRow: { membership_active: true, membership_end: '2020-01-01' },
    body: { message: 'Hola' },
  });
  testAssert(expiredRes.status, 403, 'Membresía vencida responde 403');

  const authProposalRes = await runHandlerTest({
    env: baseEnv,
    headers: authHeaders,
    profileRow: { authorized_access: true, authorized_access_expires_at: '2099-12-31' },
    openAiReply: action,
    body: {
      message: 'Crea mi rutina',
      trainingProfile: { daysPerWeek: 2, minutesPerSession: 30, goal: 'Fuerza' },
      catalog,
    },
  });
  testAssert(authProposalRes.status, 200, 'Acceso autorizado vigente responde 200');
  testAssert(authProposalRes.data.type, 'propose_workout', 'Devuelve propose_workout validado');

  const progressRes = await runHandlerTest({
    env: baseEnv,
    headers: authHeaders,
    profileRow: { membership_active: true, membership_end: '2099-12-31' },
    openAiReply: validReplace,
    body: {
      message: 'Cambiame el press con barra por mancuernas',
      trainingProfile: { daysPerWeek: 4, minutesPerSession: 60, goal: 'Ganar masa muscular', dailyActivity: 'Oficina', sleepHours: 7 },
      activeWorkout: currentPlan,
      progressSummary: {
        block: 1,
        currentWeek: 2,
        totalWeeks: 4,
        completedWeeks: 1,
        phase: 'accumulation',
        decision: 'keepRoutine',
        weeklyAdherence: 0.75,
        rollingAdherence: 0.8,
        headline: 'Bloque 1 · Semana 2 (Progresión)',
        summary: 'Mantené esta rutina.',
      },
      catalog,
    },
  });
  testAssert(progressRes.status, 200, 'Membresía activa responde 200');
  testAssert(progressRes.data.type, 'replace_exercise', 'Handler devuelve replace_exercise quirúrgico');
  const sentPrompt = progressRes.capturedOpenAiBody?.messages?.[0]?.content || '';
  testAssert(sentPrompt.includes('Oficina'), true, 'Prompt incluye dailyActivity');
  testAssert(sentPrompt.includes('Bloque 1 · Semana 2'), true, 'Prompt incluye progressSummary');

  const painHandlerRes = await runHandlerTest({
    env: baseEnv,
    headers: authHeaders,
    profileRow: { membership_active: true, membership_end: '2099-12-31' },
    openAiReply: action,
    body: {
      message: 'Me duele mucho la rodilla',
      trainingProfile: { daysPerWeek: 2, minutesPerSession: 30, goal: 'Fuerza' },
      catalog,
    },
  });
  testAssert(painHandlerRes.status, 200, 'Reporte de dolor responde 200');
  testAssert(painHandlerRes.data.type, 'answer', 'Handler degrada propuesta a answer ante dolor');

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
