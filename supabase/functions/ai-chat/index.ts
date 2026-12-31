import trainingCatalog from './catalog.json' with { type: 'json' };
import { filterAllowedCatalog, isPainReport, sanitizeResponse } from './contract.ts';

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json; charset=utf-8",
    },
  });

type ChatMessage = {
  role: "user" | "assistant" | "system";
  content: string;
};

type MemberProfile = {
  membership_active?: boolean | null;
  membership_end?: string | null;
  authorized_access?: boolean | null;
  authorized_access_expires_at?: string | null;
  app_access_status?: string | null;
  app_access_expires_at?: string | null;
};

function validHistory(value: unknown): ChatMessage[] {
  if (!Array.isArray(value)) return [];

  return value
    .filter((item): item is ChatMessage => {
      if (!item || typeof item !== "object") return false;

      const message = item as Record<string, unknown>;

      return (
        (message.role === "user" || message.role === "assistant") &&
        typeof message.content === "string" &&
        message.content.trim().length > 0
      );
    })
    .slice(-8)
    .map((item) => ({
      role: item.role,
      content: item.content.trim().slice(0, 1200),
    }));
}

function extractReply(payload: Record<string, unknown>): string | null {
  if (typeof payload.output_text === "string" && payload.output_text.trim()) {
    return payload.output_text.trim();
  }

  if (Array.isArray(payload.choices) && payload.choices.length > 0) {
    const choice = payload.choices[0] as Record<string, unknown>;
    const msg = choice?.message as Record<string, unknown> | undefined;
    if (typeof msg?.content === "string" && msg.content.trim()) {
      return msg.content.trim();
    }
  }

  if (Array.isArray(payload.output)) {
    const parts: string[] = [];
    for (const item of payload.output) {
      if (!item || typeof item !== "object") continue;
      const content = (item as Record<string, unknown>).content;
      if (!Array.isArray(content)) continue;

      for (const part of content) {
        if (!part || typeof part !== "object") continue;
        const text = (part as Record<string, unknown>).text;
        if (typeof text === "string" && text.trim()) {
          parts.push(text.trim());
        }
      }
    }
    if (parts.length > 0) {
      return parts.join("\n").trim();
    }
  }

  if (typeof payload.reply === "string" && payload.reply.trim()) {
    return payload.reply.trim();
  }

  return null;
}

function todayInElSalvador(): string {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: "America/El_Salvador",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(new Date());

  const year = parts.find((p) => p.type === "year")?.value;
  const month = parts.find((p) => p.type === "month")?.value;
  const day = parts.find((p) => p.type === "day")?.value;

  return `${year}-${month}-${day}`;
}

function hasActiveMembership(profile: MemberProfile): boolean {
  if (profile.app_access_status === "revoked") {
    return false;
  }

  const today = todayInElSalvador();

  // 1. Acceso autorizado manual o panel
  if (profile.authorized_access === true) {
    if (!profile.authorized_access_expires_at) return true;
    if (profile.authorized_access_expires_at.slice(0, 10) >= today) return true;
  }

  if (profile.app_access_status === "active") {
    if (!profile.app_access_expires_at) return true;
    if (profile.app_access_expires_at.slice(0, 10) >= today) return true;
  }

  // 2. Membresía pagada
  if (profile.membership_active !== true) {
    return false;
  }

  if (!profile.membership_end) {
    return false;
  }

  const membershipEnd = profile.membership_end.slice(0, 10);
  return membershipEnd >= today;
}

function formatProfileFacts(tp: Record<string, unknown> | null): string {
  if (!tp) {
    return "Sin perfil de evaluación guardado. Si falta información crítica para diseñar una rutina, usa request_more_information.";
  }

  const priorities = Array.isArray(tp.priorityMuscles) && tp.priorityMuscles.length > 0
    ? tp.priorityMuscles.join(", ")
    : (typeof tp.priorityMuscles === "string" && tp.priorityMuscles.trim()
      ? tp.priorityMuscles.trim()
      : "Equilibrado");

  const lines = [
    `- Nombre: ${tp.fullName || tp.name || "Miembro FitBody"}`,
    `- Edad: ${tp.age || "No indicada"} años`,
    `- Peso: ${tp.weightKg || tp.weight || "No indicado"} kg`,
    `- Estatura: ${tp.heightCm || tp.height || "No indicada"} cm`,
    `- Género: ${tp.gender || "No indicado"}`,
    `- Objetivo principal: ${tp.goal || "Salud y acondicionamiento"}`,
    `- Nivel de experiencia: ${tp.experience || "Intermedio"}`,
    `- Días disponibles por semana: ${tp.daysPerWeek || 3} días`,
    `- Tiempo disponible por sesión: ${tp.minutesPerSession || 60} minutos`,
    `- Ubicación y equipo: ${tp.trainingLocation || "Gimnasio"} (${tp.equipment || "Gimnasio completo"})`,
    `- Actividad cotidiana: ${tp.dailyActivity || "No indicada"}`,
    `- Horas de sueño promedio: ${tp.sleepHours || "No indicadas"}`,
    `- Preferencias personales: ${tp.preferences || "Sin preferencias específicas"}`,
    `- Limitaciones o lesiones: ${tp.limitations || "Ninguna registrada"}`,
    `- Músculos prioritarios: ${priorities}`,
  ];

  return lines.join("\n");
}

function formatWorkoutSummary(workout: unknown): string {
  if (!workout || typeof workout !== "object") {
    return "El usuario NO tiene una rutina activa guardada (expectedVersion = 0, expectedPlanId = null). Solo puedes usar propose_workout si solicita crear una rutina.";
  }

  const w = workout as Record<string, unknown>;
  const id = typeof w.id === "string" ? w.id : "sin_id";
  const version = typeof w.version === "number" ? w.version : 1;
  const block = typeof w.block === "number" ? w.block : 1;
  const week = typeof w.week === "number" ? w.week : 1;
  const totalWeeks = typeof w.totalWeeks === "number" ? w.totalWeeks : 4;
  const plannedMinutes = typeof w.plannedMinutes === "number" ? w.plannedMinutes : 60;
  const name = w.name || "Rutina activa";
  const goal = w.goal || "General";
  const days = Array.isArray(w.days) ? w.days : [];

  let summary = `id: ${id} | version: ${version} | name: ${name} | goal: ${goal}\n`;
  summary += `block: ${block} | week: ${week}/${totalWeeks} | plannedMinutes: ${plannedMinutes} | totalDays: ${days.length}\n`;

  for (const day of days) {
    if (!day || typeof day !== "object") continue;
    const d = day as Record<string, unknown>;
    const dayNum = d.dayNumber ?? "";
    const title = d.title || `Día ${dayNum}`;
    const focus = d.focus ? ` (${d.focus})` : "";
    const exercises = Array.isArray(d.exercises) ? d.exercises : [];
    summary += `\nDía ${dayNum}: ${title}${focus}\n`;
    for (const e of exercises) {
      if (!e || typeof e !== "object") continue;
      const ex = e as Record<string, unknown>;
      const exId = ex.catalogId || ex.id || "sin_id";
      const exName = ex.name || exId;
      const sets = ex.sets ?? 3;
      const minR = ex.targetMin ?? 10;
      const maxR = ex.targetMax ?? minR;
      const rest = ex.restSeconds ?? 60;
      const rir = ex.targetRir ?? 2;
      summary += `  - [${exId}] ${exName} (${sets}×${minR}-${maxR}, descanso ${rest}s, RIR ${rir})\n`;
    }
  }

  return summary.trim();
}

function formatProgressSummary(progress: unknown): string {
  if (!progress || typeof progress !== "object") {
    return "Sin resumen de progreso disponible todavía.";
  }

  const p = progress as Record<string, unknown>;
  if (p.hasActivePlan === false) {
    return `Sin plan activo. Sesiones totales: ${p.totalSessions ?? 0} | Últimos 7 días: ${p.sessionsLast7Days ?? 0}. ${p.summary || ""}`.trim();
  }

  const lines = [
    `- Bloque/semana: Bloque ${p.block ?? 1} · Semana ${p.currentWeek ?? 1}/${p.totalWeeks ?? 4} (completadas: ${p.completedWeeks ?? 0})`,
    `- Fase: ${p.phase || "adaptation"} | Decisión sugerida: ${p.decision || "keepRoutine"}`,
    `- Cumplimiento: semanal ${Math.round(Number(p.weeklyAdherence ?? 0) * 100)}% (${p.sessionsLast7Days ?? 0} sesiones 7d) | 28d ${Math.round(Number(p.rollingAdherence ?? 0) * 100)}% (${p.sessionsLast28Days ?? 0} sesiones 28d)`,
    `- Fatiga sistémica: ${p.systemicFatigue ? "SÍ" : "No"} | Descarga sugerida: ${p.needsDeload ? "SÍ" : "No"} | Revisión profesional: ${p.needsProfessionalReview ? "SÍ" : "No"}`,
    `- Contadores: subir carga=${p.readyToIncreaseCount ?? 0}, estancados=${p.stagnatedCount ?? 0}, omitidos=${p.skippedExerciseCount ?? 0}, molestias=${p.discomfortCount ?? 0}`,
  ];
  if (p.headline) lines.push(`- Titular: ${p.headline}`);
  if (p.summary) lines.push(`- Resumen: ${p.summary}`);

  if (Array.isArray(p.exercises) && p.exercises.length > 0) {
    const highlighted = p.exercises
      .filter((e) => e && typeof e === "object")
      .map((e) => e as Record<string, unknown>)
      .filter((e) =>
        e.action === "increaseLoad" ||
        e.action === "reduceLoad" ||
        e.action === "deload" ||
        e.action === "substituteOrReview" ||
        e.action === "stopAndConsult" ||
        e.isStagnated === true ||
        Number(e.discomfortCount ?? 0) > 0
      )
      .slice(0, 8);
    if (highlighted.length > 0) {
      lines.push("- Ejercicios destacados:");
      for (const ex of highlighted) {
        lines.push(`  * ${ex.exerciseName || ex.exerciseId}: ${ex.badge || ex.action} (${ex.reason || ""})`);
      }
    }
  }

  return lines.join("\n");
}

function formatAllowedCatalogPrompt(allowedCatalog: Record<string, unknown>[]): string {
  const groups = new Map<string, string[]>();
  for (const e of allowedCatalog) {
    const group = String(e.muscleGroup || "General");
    const id = String(e.catalogId ?? e.id);
    const name = String(e.name || id);
    const equipment = String(e.equipment || "general");
    const pattern = String(e.movementPattern || "general");
    const kind = e.type === "cardio" ? "cardio" : (e.compound ? "compuesto" : "aislado");
    const vid = e.mediaStatus === "video" ? "video" : "sin_video";
    const entry = `  - ${id} | ${name} | ${equipment} | ${pattern} | ${kind} | ${vid}`;
    const list = groups.get(group);
    if (list) list.push(entry);
    else groups.set(group, [entry]);
  }
  const sections: string[] = [];
  for (const [group, items] of groups.entries()) {
    sections.push(`[${group.toUpperCase()}]\n${items.join("\n")}`);
  }
  return sections.join("\n");
}

function buildSystemPrompt(
  tp: Record<string, unknown> | null,
  activeWorkout: unknown,
  progressSummary: unknown,
  allowedCatalog: Record<string, unknown>[],
): string {
  const current = activeWorkout && typeof activeWorkout === "object"
    ? (activeWorkout as Record<string, unknown>)
    : null;
  const expectedVersion = current && typeof current.version === "number" ? current.version : 0;
  const expectedPlanId = expectedVersion > 0 && typeof current?.id === "string" ? JSON.stringify(current.id) : "null";
  const nextVersion = expectedVersion + 1;

  return `Eres el entrenador personal profesional de inteligencia artificial de Fit Body Gym.
Tu especialidad abarca biomecánica, hipertrofia, fuerza, acondicionamiento físico, recuperación y planificación deportiva basada en evidencia científica actualizada (NSCA, ACSM, Schoenfeld, Pelland).
Responde siempre en español con tono profesional, cercano, motivador y conciso, explicando brevemente el porqué de tus decisiones.

[PERFIL DEL CLIENTE]
${formatProfileFacts(tp)}

[RUTINA ACTIVA ACTUAL]
${formatWorkoutSummary(activeWorkout)}

[RESUMEN DE PROGRESO REAL]
${formatProgressSummary(progressSummary)}

[CATÁLOGO OFICIAL PERMITIDO PARA ESTE CLIENTE (${allowedCatalog.length} EJERCICIOS)]
Formato: id | Nombre | equipo | patrón | tipo | media
${formatAllowedCatalogPrompt(allowedCatalog)}

[REGLAS PROFESIONALES Y DE SEGURIDAD]
1. CATÁLOGO OFICIAL: Usa EXCLUSIVAMENTE los IDs listados en el catálogo permitido de arriba. Prohibido inventar ejercicios, máquinas, equipos, pesos o datos no presentes en el contexto. Prioriza ejercicios marcados con "video" cuando sean apropiados.
2. SIN PREGUNTAS REDUNDANTES: Ya conoces los datos del perfil, la rutina activa y el progreso. Pregunta únicamente (con type "request_more_information") cuando realmente falte un dato crítico.
3. PLANIFICACIÓN SEMANAL EQUILIBRADA (1–7 días):
   - 1 día: Cuerpo completo. 2 días: Cuerpo completo A/B. 3 días: Cuerpo completo o Empuje/Pierna/Tirón. 4 días: Torso/Pierna ×2. 5 días: Empuje/Tirón/Pierna/Torso/Pierna. 6 días: Empuje/Tirón/Pierna ×2. 7 días: Distribución con recuperación activa ligera.
   - Si el cliente prioriza un músculo (ej. pecho y piernas), dale protagonismo (primeros ejercicios y mayor volumen) sin abandonar espalda, hombros, brazos y core (salvo petición explícita exclusiva).
   - Para bajar grasa, NO asignes rutinas compuestas solo por cardio; mantén entrenamiento de fuerza con acondicionamiento complementario.
   - Alterná empuje y tirón. Evitá ejercicios casi idénticos y más de dos variantes de press de pecho por día. No rellenes el tiempo con repeticiones del mismo patrón.
   - Las restricciones prevalecen sobre la división semanal. Si faltan movimientos compatibles para una zona, indicá qué queda fuera, sugerí revisión con el entrenador y no presentes el plan como completo.
   - Para equipo ocupado, pedí el ejercicio exacto si hay dudas. Nunca supongas cuál toca ni afirmes que el entrenador aprobó un cambio sin datos.
   - Conservá el número exacto de días que pidió la persona. Si no es viable, pedí aclaración sin ofrecer una semana incompleta. En casa sin equipo evitá accesorios, barras, paralelas y bancos. No inventes alternativas aprobadas por el entrenador.
   - Principiantes: máximo 12 series por sesión. Respeta minutos disponibles (${tp?.minutesPerSession ?? 60} min) y días disponibles (${tp?.daysPerWeek ?? 3} días).
4. PROGRESIÓN POR BLOQUES:
   - Usa [RESUMEN DE PROGRESO REAL] para recomendar subir carga, mantener, bajar peso, semana de descarga o revisión profesional.
   - Evita cambiar toda la rutina semanalmente sin justificación; respeta el bloque actual salvo estancamiento sostenido, molestia o solicitud explícita.
5. DISTINCIÓN DE INTENCIONES:
   - Reportes de dolor/lesión: responde SIEMPRE con type "answer" (NUNCA propongas ni modifiques rutinas). Indica detener el movimiento doloroso, no hagas diagnósticos médicos ni des garantías absolutas de seguridad, y recomienda consultar a un profesional de salud.
   - Cambios temporales (solo hoy menos tiempo, solo esta semana menos días, máquina ocupada): responde con type "answer" sin sobreescribir la rutina fija.
   - Cambios permanentes puntuales de un solo ejercicio: usa type "replace_exercise" conservando intactos todos los demás días y ejercicios.
   - Modificaciones permanentes de rutina existente: usa type "modify_workout" conservando id, bloque, semana y ejercicios no solicitados.
   - Creación de primera rutina (cuando NO existe rutina activa): usa type "propose_workout".
   - Cuando emitas una propuesta, explica brevemente tus decisiones y dile al cliente que use los botones «Aplicar» o «Cancelar» que aparecen en pantalla.
6. FORMATO DE RESPUESTA OBLIGATORIO (SOLO JSON VÁLIDO, SIN MARKDOWN):
   - Para respuesta normal o dolor:
     {"type":"answer","reply":"Texto claro en español"}
   - Para pedir un dato crítico faltante:
     {"type":"request_more_information","reply":"Pregunta concreta en español"}
   - Para crear/modificar rutina ("propose_workout" o "modify_workout"):
     {
       "type":"propose_workout" | "modify_workout",
       "reply":"Explicación breve en español",
       "payload":{
         "expectedVersion":${expectedVersion},
         "expectedPlanId":${expectedPlanId},
         "plan":{
           "id":${expectedVersion > 0 ? expectedPlanId : '"plan_ai_1"'},
           "name":"Nombre claro de la rutina",
           "goal":"${String(tp?.goal || "Ganar masa muscular").replace(/"/g, "'")}",
           "version":${nextVersion},
           "createdAt":"${new Date().toISOString()}",
           "block":${typeof current?.block === "number" ? current.block : 1},
           "week":${typeof current?.week === "number" ? current.week : 1},
           "totalWeeks":${typeof current?.totalWeeks === "number" ? current.totalWeeks : 4},
           "plannedMinutes":${typeof tp?.minutesPerSession === "number" ? tp.minutesPerSession : 60},
           "changeReason":"Motivo breve basado en evidencia",
           "recoveryNotes":"Nota breve de recuperación",
           "days":[
             {
               "dayNumber":1,
               "title":"Título del día",
               "focus":"Enfoque muscular",
               "warmupMinutes":5,
               "warmupSummary":"5 min: movilidad articular y series de aproximación.",
               "recommendedRecoveryHours":48,
               "exercises":[
                 {"id":"ID_EXACTO_DEL_CATALOGO","sets":3,"restSeconds":90,"targetMin":8,"targetMax":12,"targetRir":2}
               ]
             }
           ]
         }
       }
     }
   - Para sustituir un único ejercicio ("replace_exercise", solo si existe rutina activa):
     Igual que modify_workout pero incluyendo "dayNumber": <número de día> y "exerciseId": "<id/catalogId actual a reemplazar>" dentro de payload, y manteniendo exactamente la misma cantidad de días y ejercicios (cambiando solo ese ejercicio).
   - Reglas numéricas estrictas: sets entre 1 y 6; restSeconds entre 15 y 300 (cardio permite 0); targetMin entre 1 y 50; targetMax >= targetMin y <= 50; targetRir entre 0 y 4; dayNumber sin repetir entre 1 y 7; sin ejercicios repetidos en un mismo día.`;
}

Deno.serve(async (request) => {
  /*
   * CORS
   */
  if (request.method === "OPTIONS") {
    return new Response("ok", {
      headers: corsHeaders,
    });
  }

  if (request.method !== "POST") {
    return json({ error: "Método no permitido." }, 405);
  }

  /*
   * VARIABLES SEGURAS
   */
  const openAiKey = Deno.env.get("OPENAI_API_KEY");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const authorization = request.headers.get("Authorization");

  if (!openAiKey) {
    return json(
      { error: "El asistente aún no ha sido activado." },
      503,
    );
  }

  if (!supabaseUrl || !supabaseAnonKey || !authorization) {
    return json(
      { error: "Debes iniciar sesión para usar el asistente." },
      401,
    );
  }

  /*
   * 1. VERIFICAR USUARIO AUTENTICADO
   */
  const userResponse = await fetch(`${supabaseUrl}/auth/v1/user`, {
    headers: {
      Authorization: authorization,
      apikey: supabaseAnonKey,
    },
  });

  if (!userResponse.ok) {
    return json(
      { error: "Tu sesión venció. Inicia sesión nuevamente." },
      401,
    );
  }

  const userData = (await userResponse.json()) as Record<string, unknown>;
  const userId = typeof userData.id === "string" ? userData.id : null;

  if (!userId) {
    return json(
      { error: "No fue posible identificar tu cuenta." },
      401,
    );
  }

  /*
   * 2. VERIFICAR MEMBRESÍA
   */
  const profileUrl = new URL(`${supabaseUrl}/rest/v1/member_profiles`);
  profileUrl.searchParams.set("select", "*");
  profileUrl.searchParams.set("auth_user_id", `eq.${userId}`);
  profileUrl.searchParams.set("limit", "1");

  const profileResponse = await fetch(profileUrl.toString(), {
    headers: {
      Authorization: authorization,
      apikey: supabaseAnonKey,
      Accept: "application/json",
    },
  });

  if (!profileResponse.ok) {
    console.error("Error verificando member_profiles:", profileResponse.status);
    return json(
      { error: "No fue posible verificar tu membresía. Intenta nuevamente." },
      503,
    );
  }

  const profiles = (await profileResponse.json()) as MemberProfile[];

  if (!Array.isArray(profiles) || profiles.length === 0) {
    return json(
      { error: "Tu cuenta todavía no está vinculada a un cliente de Fit Body Gym." },
      403,
    );
  }

  const memberProfile = profiles[0];

  if (!hasActiveMembership(memberProfile)) {
    return json(
      { error: "Necesitas una membresía activa para usar el asistente de Fit Body Gym." },
      403,
    );
  }

  /*
   * 3. LEER CUERPO DE LA SOLICITUD
   */
  let body: Record<string, unknown>;
  try {
    body = (await request.json()) as Record<string, unknown>;
  } catch {
    return json({ error: "Solicitud inválida." }, 400);
  }

  const message = typeof body.message === "string" ? body.message.trim() : "";
  if (!message) {
    return json({ error: "Escribe un mensaje." }, 400);
  }

  if (message.length > 1200) {
    return json({ error: "El mensaje es demasiado largo." }, 400);
  }

  // 4. Extraer contexto completo enviado por la app
  const tp = (body.trainingProfile && typeof body.trainingProfile === "object")
    ? (body.trainingProfile as Record<string, unknown>)
    : null;
  // Nunca confiar en las etiquetas de equipo o de movimiento del cliente.
  const effectiveCatalog = trainingCatalog;
  const allowedCatalog = filterAllowedCatalog(effectiveCatalog, tp);
  const historyMessages = validHistory(body.history);
  const systemPrompt = buildSystemPrompt(
    tp,
    body.activeWorkout,
    body.progressSummary,
    allowedCatalog,
  );

  // 5. Llamar a OpenAI con salida JSON estructurada
  const model = Deno.env.get("OPENAI_MODEL") || "gpt-4o-mini";
  let replyText: string | null = null;

  // Intento 1: /v1/chat/completions con response_format JSON
  try {
    const requestPayload: Record<string, unknown> = {
      model,
      messages: [
        { role: "system", content: systemPrompt },
        ...historyMessages,
        { role: "user", content: message },
      ],
      temperature: 0.4,
      max_tokens: 2600,
      response_format: { type: "json_object" },
    };

    let chatCompletionsResponse = await fetch("https://api.openai.com/v1/chat/completions", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${openAiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(requestPayload),
    });

    if (chatCompletionsResponse.status === 400) {
      // Compatibilidad con modelos que no aceptan response_format o temperature personalizada
      delete requestPayload.response_format;
      chatCompletionsResponse = await fetch("https://api.openai.com/v1/chat/completions", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${openAiKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(requestPayload),
      });
    }

    if (chatCompletionsResponse.ok) {
      const data = (await chatCompletionsResponse.json()) as Record<string, unknown>;
      replyText = extractReply(data);
    } else {
      console.warn("chat/completions failed, status:", chatCompletionsResponse.status);
    }
  } catch (err) {
    console.warn("chat/completions error:", err);
  }

  // Intento 2: Fallback a /v1/responses con JSON estructurado
  if (!replyText) {
    try {
      const responsesPayload: Record<string, unknown> = {
        model,
        instructions: systemPrompt,
        input: [
          ...historyMessages,
          { role: "user", content: message },
        ],
        text: { format: { type: "json_object" } },
        reasoning: { effort: "low" },
        max_output_tokens: 2600,
        store: false,
      };

      let responsesApiResponse = await fetch("https://api.openai.com/v1/responses", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${openAiKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(responsesPayload),
      });

      if (responsesApiResponse.status === 400) {
        delete responsesPayload.text;
        delete responsesPayload.reasoning;
        responsesApiResponse = await fetch("https://api.openai.com/v1/responses", {
          method: "POST",
          headers: {
            Authorization: `Bearer ${openAiKey}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify(responsesPayload),
        });
      }

      if (responsesApiResponse.ok) {
        const data = (await responsesApiResponse.json()) as Record<string, unknown>;
        replyText = extractReply(data);
      } else {
        const errorData = (await responsesApiResponse.json().catch(() => ({}))) as Record<string, unknown>;
        console.error("OpenAI responses API failed:", responsesApiResponse.status, errorData);
      }
    } catch (err) {
      console.error("responses API fallback error:", err);
    }
  }

  if (!replyText) {
    if (isPainReport(message)) {
      return json({
        type: "answer",
        reply: "Pausá el movimiento que provoca dolor, consultá a un profesional de salud y actualizá tus limitaciones en Editar evaluación antes de modificar tu rutina.",
      });
    }
    return json(
      {
        error: "El asistente no pudo procesar tu solicitud en este momento. Por favor intenta de nuevo.",
      },
      502,
    );
  }

  // 6. Sanitizar y validar estructura antes de responder a Flutter
  const sanitized = sanitizeResponse(
    replyText,
    effectiveCatalog,
    body.activeWorkout,
    tp,
    message,
  );

  if (isPainReport(message) && sanitized.type !== "answer") {
    return json({
      type: "answer",
      reply: "Pausá el movimiento que provoca dolor, consultá a un profesional de salud y actualizá tus limitaciones en Editar evaluación antes de modificar tu rutina.",
    });
  }

  return json(sanitized);
});
