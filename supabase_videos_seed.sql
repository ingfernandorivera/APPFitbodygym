-- FitBodyGym App - Sincronización limpia e idempotente de public.exercise_catalog
-- Proyecto Supabase ID: iqlxotcjmvixnisetpiy
-- Bucket público: exercise-videos (100 videos verificados HTTP 200: 90 oficiales + 10 complementarios del gimnasio)
-- 9 ejercicios retirados (#009, #023, #078, #092, #094, #095, chest_press_machine, shoulder_press_machine, t_bar_row)
-- y los 11 ejercicios reservados solo para casa quedan con is_active = false.
--
-- Seguro y no destructivo:
--   1. Desactiva (is_active = false) registros previos, duplicados y retirados sin usar DELETE,
--      para respetar las llaves foráneas (ON DELETE RESTRICT) de workout_exercises.
--   2. Inserta o actualiza los 100 ejercicios del gimnasio con sus nombres, equipment y videos exactos.
--   3. No usa las columnas slug ni metadata (no existen en el esquema actual en producción).
--
-- Ejecutar en: https://supabase.com/dashboard/project/iqlxotcjmvixnisetpiy/sql/new

BEGIN;

-- 1. Desactivar registros previos, duplicados fantasma, retirados y ejercicios solo-casa
UPDATE public.exercise_catalog SET is_active = false;

-- 2. Insertar / reactivar los 100 ejercicios activos del gimnasio con video verificado (HTTP 200)
INSERT INTO public.exercise_catalog (name, muscle_group, equipment, instructions, media_url, media_type, is_active)
VALUES
  -- ex_001_bench_press_barbell
  (
    'Press de banca plano con barra',
    'Pecho',
    'barbell',
    'Acuéstate con cinco apoyos estables, escápulas retraídas y pies firmes. Fase inicial con la barra sobre el centro del pecho y codos extendidos sin bloquear; fase final con la barra descendida de forma controlada hasta la línea media del pecho, antebrazos verticales y codos aproximadamente a 45–70 grados del torso.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/Press%20de%20banca%20plano%20con%20barra.mp4',
    'video',
    true
  ),
  -- ex_002_dumbbell_press
  (
    'Press de banca plano con mancuernas',
    'Pecho',
    'dumbbell',
    'Acuéstate, pies firmes y escápulas retraídas. Fase inicial con mancuernas sobre el pecho, palmas al frente; fase final con mancuernas a ambos lados del pecho, muñecas neutras y antebrazos verticales.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/Press%20de%20banca%20plano%20con%20mancuernas.mp4',
    'video',
    true
  ),
  -- ex_003_dumbbell_flyes
  (
    'Aperturas planas con mancuernas',
    'Pecho',
    'dumbbell',
    'Acuéstate, brazos sobre el pecho con codos suavemente flexionados; segunda fase con brazos abiertos a los lados hasta una amplitud segura, manteniendo el mismo ángulo del codo.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/Aperturas%20planas%20con%20mancuernas.mp4',
    'video',
    true
  ),
  -- ex_004_close_grip_bench_press
  (
    'Press de banca con agarre cerrado',
    'Pecho',
    'barbell',
    'Manos a una anchura ligeramente menor que los hombros, muñecas alineadas. Fase alta con barra sobre el esternón; fase baja con barra cerca de la parte inferior del pecho y codos próximos al torso.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/press_banca_agarre_cerrado_loop.mp4',
    'video',
    true
  ),
  -- ex_005_incline_barbell_press
  (
    'Press inclinado con barra',
    'Pecho',
    'barbell',
    'Banco inclinado unos 30–45 grados. Fase inicial con barra sobre la parte alta del pecho y brazos extendidos; fase final con barra descendida hacia la parte superior del pecho, antebrazos verticales.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/press_inclinado_con_barra_loop.mp4',
    'video',
    true
  ),
  -- ex_006_incline_dumbbell_press
  (
    'Press inclinado con mancuernas',
    'Pecho',
    'dumbbell',
    'Banco a 30–45 grados. Fase inicial con mancuernas juntas sobre hombros; fase final con mancuernas a los lados de la parte alta del pecho, palmas al frente, muñecas neutras.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/press_inclinado_con_mancuernas_loop.mp4',
    'video',
    true
  ),
  -- ex_007_incline_dumbbell_flyes
  (
    'Aperturas inclinadas con mancuernas',
    'Pecho',
    'dumbbell',
    'Banco a 30–45 grados, brazos arriba con leve flexión fija de codos; segunda fase con apertura amplia y controlada a ambos lados.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/007_aperturas_inclinadas_mancuernas.mp4',
    'video',
    true
  ),
  -- ex_008_incline_chest_machine
  (
    'Press inclinado en máquina con discos',
    'Pecho',
    'machine',
    'Siéntate con espalda y cabeza apoyadas. Fase inicial con empuñaduras cerca de la parte alta del pecho y codos flexionados; fase final empujando las palancas hacia delante y arriba sin bloquear codos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/press_inclinado_en_maquina_loop.mp4',
    'video',
    true
  ),
  -- ex_010_pec_deck
  (
    'Apertura de pecho en pec deck',
    'Pecho',
    'machine',
    'Siéntate con espalda apoyada, antebrazos o manos en los brazos de la máquina. Fase inicial con brazos abiertos a los lados; fase final con brazos cerrados delante del pecho.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/apertura_pecho_pec_deck_loop.mp4',
    'video',
    true
  ),
  -- ex_011_cable_crossover_high_to_low
  (
    'Cruce de poleas alto a bajo',
    'Pecho',
    'cable',
    'Poleas colocadas altas. Colócate de pie en posición escalonada, torso levemente inclinado. Fase inicial con brazos abiertos arriba y atrás; fase final juntando manijas delante y abajo de la cintura con codos suaves.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/cruce_de_poleas_alto_a_bajo_loop.mp4',
    'video',
    true
  ),
  -- ex_012_cable_crossover_mid
  (
    'Cruce de poleas a media altura',
    'Pecho',
    'cable',
    'Poleas alineadas con el pecho. Fase inicial con brazos abiertos horizontalmente; fase final con manijas juntas delante del esternón. Mantén codos ligeramente flexionados y torso estable.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/012_cruce_poleas_media_altura.mp4',
    'video',
    true
  ),
  -- ex_013_cable_crossover_low_to_high
  (
    'Cruce de poleas bajo a alto',
    'Pecho',
    'cable',
    'Poleas en posición baja. Brazos parten abiertos junto a las caderas y terminan juntos delante de la parte alta del pecho con trayectoria diagonal ascendente.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/cruce_de_poleas_bajo_a_alto_loop.mp4',
    'video',
    true
  ),
  -- ex_014_standing_cable_chest_press
  (
    'Press de pecho de pie en polea',
    'Pecho',
    'cable',
    'Colócate de espaldas a las poleas, posición escalonada. Fase inicial con manijas junto al pecho y codos detrás; fase final empujando al frente hasta extender brazos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/013_press_pecho_pie_polea.mp4',
    'video',
    true
  ),
  -- ex_015_lat_pulldown
  (
    'Jalón al pecho con agarre ancho',
    'Espalda y deltoides posteriores',
    'machine',
    'Siéntate con muslos fijados, agarre prono más ancho que hombros. Fase inicial con brazos extendidos arriba; fase final llevando barra a la parte alta del pecho, codos hacia abajo y atrás, sin inclinar excesivamente el torso.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/jalon_pecho_agarre_ancho.mp4',
    'video',
    true
  ),
  -- ex_016_lat_pulldown_close_neutral
  (
    'Jalón al pecho con agarre neutro estrecho',
    'Espalda y deltoides posteriores',
    'machine',
    'Siéntate y estable. Manos enfrentadas. Fase inicial con brazos arriba; fase final llevando el agarre hacia el esternón superior con codos pegados al torso.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/015_jalon_pecho_neutro_estrecho.mp4',
    'video',
    true
  ),
  -- ex_017_lat_pulldown_underhand
  (
    'Jalón al pecho con agarre supino',
    'Espalda y deltoides posteriores',
    'machine',
    'Agarre supino a anchura de hombros. Fase inicial con brazos extendidos; fase final con barra hacia el pecho alto y codos descendiendo junto al torso.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/017_jalon_pecho_agarre_supino.mp4',
    'video',
    true
  ),
  -- ex_018_seated_row
  (
    'Remo sentado en polea',
    'Espalda y deltoides posteriores',
    'machine',
    'Siéntate con torso erguido y columna neutra. Fase inicial con brazos extendidos y hombros controlados; fase final llevando el agarre al abdomen, codos atrás y escápulas juntas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/016_remo_sentado_polea.mp4',
    'video',
    true
  ),
  -- ex_019_cable_row_unilateral
  (
    'Remo unilateral en polea',
    'Espalda y deltoides posteriores',
    'cable',
    'Colócate de forma estable frente a la polea. Un brazo parte extendido y termina con la manija junto a las costillas, codo atrás, sin rotar el torso.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/019_remo_unilateral_polea_2_imagenes.mp4',
    'video',
    true
  ),
  -- ex_020_cable_straight_arm_pullover
  (
    'Pullover en polea con brazos extendidos',
    'Espalda y deltoides posteriores',
    'cable',
    'Colócate de pie frente a polea alta, torso levemente inclinado, brazos casi rectos. Fase inicial con manos a la altura de la cabeza; fase final llevando el accesorio hacia los muslos mediante extensión de hombro.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/020_pullover_polea_brazos_extendidos.mp4',
    'video',
    true
  ),
  -- ex_021_face_pull
  (
    'Face pull con cuerda',
    'Espalda y deltoides posteriores',
    'cable',
    'Polea a altura de cara. Colócate de pie, brazos extendidos al frente; fase final tirando la cuerda hacia ojos y sienes, separando sus extremos, codos altos y rotación externa visible.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/021_face_pull_cuerda.mp4',
    'video',
    true
  ),
  -- ex_022_reverse_pec_deck
  (
    'Apertura inversa en pec deck',
    'Espalda y deltoides posteriores',
    'machine',
    'Siéntate mirando el respaldo, pecho apoyado, brazos al frente sujetando manijas. Fase final abriendo los brazos horizontalmente hasta quedar alineados con hombros, codos suaves.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/022_apertura_inversa_pec_deck.mp4',
    'video',
    true
  ),
  -- ex_024_assisted_pull_up_overhand
  (
    'Dominada asistida pronada',
    'Espalda y deltoides posteriores',
    'machine',
    'Coloca las rodillas sobre plataforma asistida, agarre prono ancho. Fase inicial colgando con brazos extendidos y hombros activos; fase final elevando el pecho hacia las manijas, codos abajo y atrás.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/024_dominada_asistida_pronada.mp4',
    'video',
    true
  ),
  -- ex_025_assisted_pull_up_underhand
  (
    'Dominada asistida supina',
    'Espalda y deltoides posteriores',
    'machine',
    'Coloca las rodillas en plataforma, agarre supino a anchura de hombros. Fase inicial con brazos extendidos; fase final elevando pecho, barbilla cerca de las manijas, sin balanceo.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/025_dominada_asistida_supina_2_imagenes.mp4',
    'video',
    true
  ),
  -- ex_026_assisted_pull_up_neutral
  (
    'Dominada asistida neutra',
    'Espalda y deltoides posteriores',
    'machine',
    'Mantén las palmas enfrentadas, rodillas sobre plataforma. Realiza descenso controlado con brazos extendidos y ascenso hasta acercar pecho a manijas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/026_dominada_asistida_neutra.mp4',
    'video',
    true
  ),
  -- ex_027_inverted_row_smith
  (
    'Remo invertido en Smith',
    'Espalda y deltoides posteriores',
    'smith_machine',
    'Barra fijada a altura segura. Cuerpo recto e inclinado bajo la barra, talones apoyados. Fase inicial con brazos extendidos; fase final llevando el pecho a la barra sin flexionar cadera.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/027_remo_invertido_smith.mp4',
    'video',
    true
  ),
  -- ex_028_barbell_row
  (
    'Remo con barra',
    'Espalda y deltoides posteriores',
    'barbell',
    'Colócate de pie con bisagra de cadera, columna neutra y barra bajo hombros. Fase inicial con brazos extendidos; fase final llevando barra hacia abdomen bajo, codos atrás.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/028_remo_con_barra.mp4',
    'video',
    true
  ),
  -- ex_029_military_press
  (
    'Press militar con barra',
    'Hombros y trapecio',
    'barbell',
    'Colócate de pie, barra sobre clavículas, muñecas sobre codos. Fase final con barra encima de la cabeza, brazos extendidos y torso vertical.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/029_press_militar_barra.mp4',
    'video',
    true
  ),
  -- ex_030_military_press_smith
  (
    'Press militar en Smith',
    'Hombros y trapecio',
    'smith_machine',
    'Siéntate con respaldo casi vertical bajo la barra guiada. Fase baja con barra frente al mentón superior, antebrazos verticales; fase alta sobre la cabeza sin bloquear codos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/030_press_militar_smith.mp4',
    'video',
    true
  ),
  -- ex_031_dumbbell_shoulder_press
  (
    'Press de hombros con mancuernas',
    'Hombros y trapecio',
    'dumbbell',
    'Siéntate con espalda apoyada, mancuernas a nivel de hombros; fase final empujándolas verticalmente sobre la cabeza, muñecas neutrales.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/031_press_hombros_mancuernas.mp4',
    'video',
    true
  ),
  -- ex_032_lateral_raise
  (
    'Elevación lateral con mancuernas',
    'Hombros y trapecio',
    'dumbbell',
    'Colócate de pie, mancuernas junto a muslos; fase final elevando brazos a los lados hasta la altura de hombros, codos suaves y muñecas neutrales. No elevar por encima de hombros.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/032_elevacion_lateral_mancuernas.mp4',
    'video',
    true
  ),
  -- ex_033_cable_lateral_raise
  (
    'Elevación lateral unilateral en polea',
    'Hombros y trapecio',
    'cable',
    'Colócate de lado a la polea, mano externa toma la manija delante o detrás del cuerpo. Fase inicial con brazo junto a cadera; fase final a altura de hombro.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/033_elevacion_lateral_unilateral_polea.mp4',
    'video',
    true
  ),
  -- ex_034_cable_front_raise
  (
    'Elevación frontal en polea',
    'Hombros y trapecio',
    'cable',
    'Colócate de espaldas a polea baja, barra frente a muslos. Fase final elevando brazos al frente hasta altura de hombros, torso quieto y codos suaves.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/034_elevacion_frontal_polea.mp4',
    'video',
    true
  ),
  -- ex_035_dumbbell_shrugs
  (
    'Encogimiento de hombros con mancuernas',
    'Hombros y trapecio',
    'dumbbell',
    'Colócate de pie con mancuernas a los lados. Fase inicial con hombros neutrales; fase final elevando ambos hombros verticalmente hacia las orejas sin rotarlos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/035_encogimiento_hombros_mancuernas.mp4',
    'video',
    true
  ),
  -- ex_036_cable_shrugs
  (
    'Encogimiento de hombros en polea',
    'Hombros y trapecio',
    'cable',
    'Colócate de pie sosteniendo barra frente a muslos. Fase final elevando hombros en línea vertical, brazos rectos, sin círculos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/036_encogimiento_hombros_polea.mp4',
    'video',
    true
  ),
  -- ex_037_preacher_curl_machine
  (
    'Curl predicador bilateral en máquina',
    'Bíceps y tríceps',
    'machine',
    'Apoya los brazos por completo en almohadilla. Fase inicial con codos casi extendidos; fase final flexionando codos y llevando manijas hacia hombros sin despegar brazos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/037_curl_predicador_bilateral_maquina.mp4',
    'video',
    true
  ),
  -- ex_038_preacher_curl_unilateral_machine
  (
    'Curl predicador unilateral en máquina',
    'Bíceps y tríceps',
    'machine',
    'Mantén un brazo apoyado y trabajando, el otro fuera del mecanismo. Realiza extensión controlada y flexión completa sin levantar el hombro.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/038_curl_predicador_unilateral_maquina.mp4',
    'video',
    true
  ),
  -- ex_039_bicep_curl_short_bar
  (
    'Curl de bíceps con barra corta',
    'Bíceps y tríceps',
    'barbell',
    'Colócate de pie, agarre supino a anchura de hombros. Barra parte frente a muslos y termina cerca del pecho mediante flexión de codos, manteniendo codos junto al torso.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/039_curl_biceps_barra_corta.mp4',
    'video',
    true
  ),
  -- ex_040_dumbbell_curl
  (
    'Curl alterno con mancuernas',
    'Bíceps y tríceps',
    'dumbbell',
    'Colócate de pie. Un brazo rota de agarre neutro junto al muslo a supino al flexionar hasta el hombro; el otro queda extendido.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/040_curl_alterno_mancuernas_corregido.mp4',
    'video',
    true
  ),
  -- ex_041_hammer_curl_dumbbell
  (
    'Curl martillo con mancuernas',
    'Bíceps y tríceps',
    'dumbbell',
    'Mantén las palmas enfrentadas durante todo el movimiento. Mancuernas parten junto a muslos y suben hasta cerca de hombros sin mover codos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/041_curl_martillo_mancuernas.mp4',
    'video',
    true
  ),
  -- ex_042_low_pulley_bicep_curl
  (
    'Curl de bíceps en polea baja',
    'Bíceps y tríceps',
    'cable',
    'Colócate de pie frente a polea, barra en agarre supino. Fase inicial frente a muslos; fase final cerca del pecho, codos fijos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/042_curl_biceps_polea_baja.mp4',
    'video',
    true
  ),
  -- ex_043_cable_hammer_curl
  (
    'Curl martillo con cuerda en polea',
    'Bíceps y tríceps',
    'cable',
    'Agarre neutro en extremos de cuerda. Fase inicial con brazos abajo; fase final flexionando codos y separando ligeramente extremos cerca del pecho.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/043_curl_martillo_cuerda_polea.mp4',
    'video',
    true
  ),
  -- ex_044_tricep_extension_machine
  (
    'Extensión de tríceps en máquina',
    'Bíceps y tríceps',
    'machine',
    'Siéntate, brazos apoyados según diseño. Fase inicial con codos flexionados; fase final empujando manijas hasta casi extender codos, sin despegar hombros.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/044_extension_triceps_maquina_loop_5s.mp4',
    'video',
    true
  ),
  -- ex_045_rope_tricep_pushdown
  (
    'Jalón de tríceps con cuerda',
    'Bíceps y tríceps',
    'cable',
    'Colócate de pie frente a polea, codos pegados al torso. Fase inicial con cuerda cerca del pecho y codos flexionados; fase final extendiendo hacia muslos y separando extremos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/045_jalon_triceps_cuerda.mp4',
    'video',
    true
  ),
  -- ex_046_bar_tricep_pushdown
  (
    'Jalón de tríceps con barra',
    'Bíceps y tríceps',
    'cable',
    'Barra parte a la altura del pecho y termina frente a muslos mediante extensión de codos, muñecas neutrales y torso quieto.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/046_jalon_triceps_barra.mp4',
    'video',
    true
  ),
  -- ex_047_overhead_cable_tricep_extension
  (
    'Extensión de tríceps sobre la cabeza con cuerda',
    'Bíceps y tríceps',
    'cable',
    'Colócate de espaldas a polea, posición escalonada, cuerda detrás de cabeza y codos apuntando al frente. Fase final extendiendo brazos por encima de la cabeza sin abrir codos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/047_extension_triceps_sobre_cabeza_cuerda.mp4',
    'video',
    true
  ),
  -- ex_048_assisted_dip
  (
    'Fondo asistido',
    'Bíceps y tríceps',
    'machine',
    'Coloca las rodillas sobre plataforma, manos en paralelas. Fase inicial arriba con brazos extendidos; fase final descendiendo con codos flexionados hasta rango cómodo, torso levemente inclinado.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/048%20Fondo%20asistido.mp4',
    'video',
    true
  ),
  -- ex_049_leg_press
  (
    'Prensa inclinada de piernas',
    'Cuádriceps, glúteos e isquiotibiales',
    'machine',
    'Espalda y pelvis apoyadas, pies a anchura de hombros en plataforma. Fase inicial con rodillas flexionadas en rango seguro; fase final empujando plataforma hasta casi extender piernas sin bloquear rodillas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/049.%20Prensa%20inclinada%20de%20piernas.mp4',
    'video',
    true
  ),
  -- ex_050_leg_press_high_feet
  (
    'Prensa con pies altos',
    'Cuádriceps, glúteos e isquiotibiales',
    'machine',
    'Pies colocados en la zona alta de la plataforma. Realiza flexión profunda pero segura y extensión controlada sin despegar pelvis.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/050.%20Prensa%20con%20pies%20altos.mp4',
    'video',
    true
  ),
  -- ex_051_leg_press_wide_stance
  (
    'Prensa con postura amplia',
    'Cuádriceps, glúteos e isquiotibiales',
    'machine',
    'Pies más anchos que hombros y puntas ligeramente externas. Rodillas siguen dirección de pies durante descenso y empuje.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/051_prensa_postura_amplia.mp4',
    'video',
    true
  ),
  -- ex_052_belt_squat
  (
    'Sentadilla en belt squat',
    'Cuádriceps, glúteos e isquiotibiales',
    'machine',
    'Cinturón unido a la carga, torso vertical y pies a anchura de hombros. Fase inicial de pie; fase final en sentadilla con cadera atrás y abajo, rodillas alineadas con pies.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/052_belt_squat_loop_5s.mp4',
    'video',
    true
  ),
  -- ex_053_belt_squat_sumo
  (
    'Sentadilla sumo en belt squat',
    'Cuádriceps, glúteos e isquiotibiales',
    'machine',
    'Postura amplia, puntas hacia fuera, cinturón centrado. Fase final descendida con rodillas siguiendo los pies y torso estable.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/053_belt_squat_sumo_loop_5s.mp4',
    'video',
    true
  ),
  -- ex_054_squat_barbell
  (
    'Sentadilla trasera con barra',
    'Cuádriceps, glúteos e isquiotibiales',
    'barbell',
    'Barra apoyada sobre trapecios, pies a anchura cómoda. Fase inicial erguida; fase final en sentadilla segura con cadera atrás-abajo, columna neutra y rodillas alineadas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/054_sentadilla_trasera_barra_loop_5s.mp4',
    'video',
    true
  ),
  -- ex_055_front_squat_barbell
  (
    'Sentadilla frontal con barra',
    'Cuádriceps, glúteos e isquiotibiales',
    'barbell',
    'Barra sobre deltoides anteriores en posición de rack, codos altos. Fase final con torso vertical y muslos cerca de paralelos, talones apoyados.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/055_sentadilla_frontal_barra_loop_5s.mp4',
    'video',
    true
  ),
  -- ex_056_sumo_squat_barbell
  (
    'Sentadilla sumo con barra',
    'Cuádriceps, glúteos e isquiotibiales',
    'barbell',
    'Barra sobre espalda alta, postura amplia y pies hacia fuera. Desciende manteniendo rodillas en línea con pies y torso firme.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/056_sentadilla_sumo_barra_loop_5s.mp4',
    'video',
    true
  ),
  -- ex_057_smith_machine_squat
  (
    'Sentadilla en Smith',
    'Cuádriceps, glúteos e isquiotibiales',
    'smith_machine',
    'Barra guiada sobre trapecios, pies ligeramente adelantados. Realiza posición alta y descenso controlado con espalda neutra, rodillas siguiendo pies.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/057_sentadilla_smith_loop_5s.mp4',
    'video',
    true
  ),
  -- ex_058_bulgarian_split_squat_smith
  (
    'Sentadilla búlgara en Smith',
    'Cuádriceps, glúteos e isquiotibiales',
    'smith_machine',
    'Un pie delantero firme y empeine trasero sobre banco, barra guiada sobre trapecios. Realiza arriba y descenso vertical hasta rango cómodo.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/058_sentadilla_bulgara_smith_mujer_loop_5s%20(1).mp4',
    'video',
    true
  ),
  -- ex_059_dumbbell_lunge
  (
    'Zancada con mancuernas',
    'Cuádriceps, glúteos e isquiotibiales',
    'dumbbell',
    'Colócate erguido con mancuernas a los lados; fase final dando un paso al frente y descendiendo ambas rodillas, rodilla delantera alineada con pie.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/059_zancada_mancuernas_loop_5s.mp4',
    'video',
    true
  ),
  -- ex_060_deadlift_conventional
  (
    'Peso muerto convencional',
    'Cuádriceps, glúteos e isquiotibiales',
    'barbell',
    'Barra sobre mediopié, espalda neutra. Fase inicial desde el suelo con caderas y rodillas flexionadas; fase final de pie con barra junto a muslos, sin hiperextender espalda.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/060_peso_muerto_convencional.mp4',
    'video',
    true
  ),
  -- ex_061_romanian_deadlift_barbell
  (
    'Peso muerto rumano con barra',
    'Cuádriceps, glúteos e isquiotibiales',
    'barbell',
    'Barra inicia frente a muslos. Segunda fase con bisagra de cadera, rodillas levemente flexionadas, barra rozando piernas hasta debajo de rodillas y columna neutra.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/061_peso_muerto_rumano_barra_loop_5s.mp4',
    'video',
    true
  ),
  -- ex_062_dumbbell_rdl
  (
    'Peso muerto rumano con mancuernas',
    'Cuádriceps, glúteos e isquiotibiales',
    'dumbbell',
    'Mancuernas frente a muslos. Realiza posición erguida y bisagra de cadera con mancuernas cerca de piernas, espalda neutra y tibias casi verticales.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/062.%20Peso%20muerto%20rumano%20con%20mancuernas.mp4',
    'video',
    true
  ),
  -- ex_063_deadlift_sumo
  (
    'Peso muerto sumo',
    'Cuádriceps, glúteos e isquiotibiales',
    'barbell',
    'Postura amplia, puntas afuera, manos dentro de rodillas. Fase inicial con barra en el suelo y pecho elevado; fase final erguida con barra junto a caderas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/063_Peso_Muerto_Sumo.mp4',
    'video',
    true
  ),
  -- ex_064_hip_thrust_smith
  (
    'Hip thrust en Smith',
    'Cuádriceps, glúteos e isquiotibiales',
    'smith_machine',
    'Parte alta de espalda apoyada en banco, barra acolchada sobre caderas, pies firmes. Fase baja con caderas descendidas; fase alta con caderas extendidas y torso paralelo al suelo, mentón recogido.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/064_Hip_Thrust_en_Smith.mp4',
    'video',
    true
  ),
  -- ex_065_glute_extension_machine
  (
    'Extensión de glúteo en máquina',
    'Cuádriceps, glúteos e isquiotibiales',
    'machine',
    'Apóyate correctamente según el diseño de la máquina, una pierna activa contra la plataforma. Fase inicial con cadera flexionada; fase final empujando la pierna hacia atrás mediante extensión de cadera, pelvis estable.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/065_Extension_de_Gluteo_en_Maquina.mp4',
    'video',
    true
  ),
  -- ex_066_cable_glute_kickback
  (
    'Patada de glúteo en polea',
    'Cuádriceps, glúteos e isquiotibiales',
    'cable',
    'Colócate frente a polea, tobillera en una pierna y manos apoyadas. Pierna parte debajo de la cadera y se desplaza recta hacia atrás sin arquear la espalda.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/066_Patada_de_Gluteo_en_Polea.mp4',
    'video',
    true
  ),
  -- ex_067_cable_pull_through
  (
    'Pull-through en polea',
    'Cuádriceps, glúteos e isquiotibiales',
    'cable',
    'Colócate de espaldas a polea, cuerda entre piernas. Fase inicial en bisagra con cadera atrás; fase final extendiendo caderas hasta quedar erguida, brazos pasivos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/067_Pull-through_en_polea.mp4',
    'video',
    true
  ),
  -- ex_068_seated_hip_abduction_machine
  (
    'Abducción de cadera en máquina',
    'Cuádriceps, glúteos e isquiotibiales',
    'machine',
    'Siéntate con espalda apoyada, almohadillas en caras externas de rodillas. Fase inicial con piernas juntas; fase final abriendo rodillas de forma simétrica hasta rango cómodo.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/068_Abduccion_de_Cadera_en_Maquina_Descargable.mp4',
    'video',
    true
  ),
  -- ex_069_cable_hip_abduction
  (
    'Abducción de cadera en polea',
    'Cuádriceps, glúteos e isquiotibiales',
    'cable',
    'Colócate de lado a la polea, tobillera en pierna externa. Parte con pierna cerca de la línea media y termina desplazándola lateralmente sin inclinar torso.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/069_Abduccion_de_Cadera_en_Polea_Descarga_Nueva.mp4',
    'video',
    true
  ),
  -- ex_070_cable_hip_adduction
  (
    'Aducción de cadera en polea',
    'Cuádriceps, glúteos e isquiotibiales',
    'cable',
    'Colócate de lado a la polea, tobillera en pierna cercana al cable. Pierna parte ligeramente separada y cruza controladamente hacia la línea media por delante del cuerpo, torso estable.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/070_Aduccion_de_Cadera_en_Polea_Descargar.mp4',
    'video',
    true
  ),
  -- ex_071_leg_extension_bilateral
  (
    'Extensión de cuádriceps bilateral',
    'Cuádriceps, glúteos e isquiotibiales',
    'machine',
    'Siéntate con espalda apoyada, eje de rodilla alineado con pivote y rodillo sobre tibias bajas. Fase inicial con rodillas flexionadas; fase final extendiendo ambas rodillas sin bloquearlas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/071_Extension_de_Cuadriceps_Bilateral.mp4',
    'video',
    true
  ),
  -- ex_072_leg_extension_unilateral
  (
    'Extensión de cuádriceps unilateral',
    'Cuádriceps, glúteos e isquiotibiales',
    'machine',
    'Una sola pierna empuja el rodillo; la otra permanece relajada fuera o detrás del apoyo. Realiza rodilla flexionada y luego casi extendida, pelvis estable.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/072_Extension_de_Cuadriceps_Unilateral_Descargable.mp4',
    'video',
    true
  ),
  -- ex_073_leg_press_calf_raise
  (
    'Elevación de talones en prensa',
    'Pantorrillas, abdomen y zona lumbar',
    'machine',
    'Apoya solo los antepiés en borde inferior de plataforma, rodillas casi extendidas sin bloquear. Fase inicial con talones descendidos; fase final empujando con puntas hasta máxima flexión plantar controlada. La plataforma permanece segura y el movimiento ocurre solo en tobillos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/073_elevacion_talones_prensa.mp4',
    'video',
    true
  ),
  -- ex_074_standing_calf_raise_smith
  (
    'Elevación de talones de pie en Smith',
    'Pantorrillas, abdomen y zona lumbar',
    'smith_machine',
    'Barra sobre trapecios, antepiés sobre plataforma baja. Fase inicial con talones abajo; fase final elevando talones y cuerpo verticalmente. Rodillas casi rectas y tobillos alineados.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/074_elevacion_talones_de_pie_smith.mp4',
    'video',
    true
  ),
  -- ex_075_machine_crunch
  (
    'Crunch abdominal en máquina',
    'Pantorrillas, abdomen y zona lumbar',
    'machine',
    'Siéntate y sujeta a los apoyos. Fase inicial con torso erguido; fase final flexionando la columna y acercando costillas a pelvis, sin tirar con brazos ni mover caderas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/075_Crunch_Abdominal_en_Maquina_Descarga_Directa.mp4',
    'video',
    true
  ),
  -- ex_076_kneeling_cable_crunch
  (
    'Crunch arrodillado en polea',
    'Pantorrillas, abdomen y zona lumbar',
    'cable',
    'Arrodíllate frente a polea, cuerda junto a sienes. Fase inicial con torso alto; fase final flexionando columna y acercando costillas a pelvis, manteniendo cadera casi fija.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/076.%20Crunch%20arrodillado%20en%20polea.mp4',
    'video',
    true
  ),
  -- ex_077_pallof_press
  (
    'Press Pallof',
    'Pantorrillas, abdomen y zona lumbar',
    'cable',
    'Colócate de lado a la polea, pies firmes. Fase inicial sosteniendo manija junto al esternón; fase final extendiendo brazos al frente sin permitir que torso rote hacia el cable.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/077_press_pallof.mp4',
    'video',
    true
  ),
  -- ex_079_hyperextension_45
  (
    'Hiperextensión a 45 grados',
    'Pantorrillas, abdomen y zona lumbar',
    'bodyweight',
    'Talones fijados y pelvis sobre almohadilla. Fase inicial con torso inclinado abajo manteniendo columna neutra; fase final levantando hasta formar línea recta con piernas, sin hiperextender.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/079_Hiperextension_a_45_Grados.mp4',
    'video',
    true
  ),
  -- ex_080_hyperextension_hip_extension
  (
    'Extensión de cadera en banco de hiperextensión',
    'Pantorrillas, abdomen y zona lumbar',
    'bodyweight',
    'Espalda ligeramente redondeada de manera controlada para enfatizar cadera, mentón recogido. Torso parte abajo y sube mediante extensión de cadera hasta alinearse con piernas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/080_Extension_de_Cadera_en_Banco_de_Hiperextension_a_45_Grados_Loop_15s%20(2).mp4',
    'video',
    true
  ),
  -- ex_081_treadmill_walk
  (
    'Caminata en caminadora',
    'Cardio',
    'machine',
    'Camina de forma natural sobre la caminadora, manteniendo el torso erguido. Apoya el talón y realiza el impulso con el pie de manera fluida. Deja que los brazos se balanceen naturalmente y evita sujetarte de los barandales.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/081.%20Caminata%20en%20caminadora..mp4',
    'video',
    true
  ),
  -- ex_082_treadmill_run
  (
    'Carrera en caminadora',
    'Cardio',
    'machine',
    'Corre con una zancada natural y controlada, alternando correctamente las fases de apoyo e impulso. Mantén el torso estable y evita depender de los barandales.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/082.%20Carrera%20en%20caminadora..mp4',
    'video',
    true
  ),
  -- ex_083_stair_climber
  (
    'Escaladora de peldaños',
    'Cardio',
    'machine',
    'Sube los peldaños manteniendo el torso erguido. Apoya un pie mientras el otro realiza el impulso hacia el siguiente escalón. Utiliza los apoyos de las manos solo ligeramente cuando sea necesario.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/083_escaladora_peldanos.mp4',
    'video',
    true
  ),
  -- ex_084_elliptical_trainer
  (
    'Entrenamiento en elíptica',
    'Cardio',
    'machine',
    'Mantén los pies apoyados sobre los pedales y las manos en los brazos móviles. Conserva el torso erguido y coordina el movimiento de empuje y tracción de los brazos con el movimiento alternado de las piernas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/084_entrenamiento_eliptica.mp4',
    'video',
    true
  ),
  -- ex_085_spinning_bike
  (
    'Bicicleta de spinning',
    'Cardio',
    'machine',
    'Ajusta correctamente la bicicleta, mantén las manos sobre el manillar y conserva la espalda neutra. Pedalea de forma continua y coordinada, dejando que una pierna empuje mientras la otra completa la fase ascendente.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/085.%20Bicicleta%20de%20spinning.mp4',
    'video',
    true
  ),
  -- ex_086_hybrid_climber_elliptical
  (
    'Equipo híbrido escaladora/elíptica',
    'Cardio',
    'machine',
    'Mantén los pies apoyados sobre los pedales durante todo el recorrido y el torso erguido. Coordina los brazos móviles con el movimiento de las piernas, siguiendo de forma fluida la trayectoria combinada de ascenso y recorrido elíptico de la máquina.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/086_equipo_hibrido_escaladora_eliptica.mp4',
    'video',
    true
  ),
  -- ex_087_leg_press_low_feet
  (
    'Prensa inclinada con pies bajos',
    'Variantes adicionales compatibles',
    'machine',
    'Pies paralelos a anchura de caderas en la zona media-baja de la plataforma, sin colocarlos tan abajo que los talones se levanten. Realiza flexión segura y empuje controlado sin bloquear rodillas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/087_prensa_inclinada_pies_bajos.mp4',
    'video',
    true
  ),
  -- ex_088_belt_squat_calf_raise
  (
    'Elevación de talones en belt squat',
    'Variantes adicionales compatibles',
    'machine',
    'Colócate erguido con cinturón conectado a la carga y antepiés sobre una superficie estable. Fase inicial con talones descendidos y fase final de puntillas, rodillas casi extendidas y torso vertical.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/088_elevacion_talones_belt_squat.mp4',
    'video',
    true
  ),
  -- ex_089_unilateral_tricep_extension_machine
  (
    'Extensión unilateral de tríceps en máquina',
    'Variantes adicionales compatibles',
    'machine',
    'Siéntate y estable. Solo un brazo mueve su empuñadura desde codo flexionado hasta casi extendido; el otro queda relajado y fuera del mecanismo.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/089_extension_unilateral_triceps_maquina.mp4',
    'video',
    true
  ),
  -- ex_090_barbell_split_squat
  (
    'Split squat con barra',
    'Variantes adicionales compatibles',
    'barbell',
    'Barra sobre trapecios y postura escalonada fija. Realiza posición alta y descenso vertical flexionando ambas rodillas, talón delantero apoyado y pelvis orientada al frente.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/090_split_squat_barra.mp4',
    'video',
    true
  ),
  -- ex_091_rack_pull
  (
    'Rack pull',
    'Variantes adicionales compatibles',
    'barbell',
    'Barra apoyada sobre seguros justo debajo de las rodillas. Fase inicial con bisagra de cadera y columna neutra; fase final erguida con barra junto a muslos y hombros neutrales, sin hiperextender.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/091_rack_pull.mp4',
    'video',
    true
  ),
  -- ex_093_glute_bridge_smith
  (
    'Puente de glúteo en Smith',
    'Variantes adicionales compatibles',
    'smith_machine',
    'Acuéstate en el suelo, rodillas flexionadas, pies firmes y barra acolchada sobre caderas. Fase baja con pelvis cerca del suelo; fase alta extendiendo caderas hasta alinear rodillas, cadera y hombros.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/093_Puente_de_Gluteo_en_Maquina_Smith_Vertical.mp4',
    'video',
    true
  ),
  -- ex_096_close_grip_incline_bench_press
  (
    'Press inclinado con agarre cerrado',
    'Variantes adicionales compatibles',
    'barbell',
    'Banco a 30–45 grados, manos apenas más estrechas que hombros. Fase alta con barra sobre hombros; fase baja hacia la parte alta del pecho, codos próximos al torso y muñecas alineadas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/096_press_inclinado_agarre_cerrado.mp4',
    'video',
    true
  ),
  -- bicep_curl_barbell
  (
    'Curl con barra',
    'Bíceps',
    'barbell',
    'De pie, flexiona los codos subiendo la barra sin mover los codos hacia atrás.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/bicep_curl_barbell.mp4',
    'video',
    true
  ),
  -- decline_dumbbell_press
  (
    'Press declinado con mancuernas',
    'Pecho',
    'dumbbell',
    'En banco declinado, empuja las mancuernas controlando la bajada.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/decline_dumbbell_press.mp4',
    'video',
    true
  ),
  -- dumbbell_pullover
  (
    'Pull-over con mancuerna',
    'Espalda',
    'dumbbell',
    'Tumbado en banco plano, baja la mancuerna detrás de la cabeza en arco amplio sintiendo los dorsales.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/dumbbell_pullover.mp4',
    'video',
    true
  ),
  -- dumbbell_row
  (
    'Remo con mancuerna',
    'Espalda',
    'dumbbell',
    'Apoya una mano en el banco, mantén la espalda neutra y sube el codo hacia la cadera.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/dumbbell_row.mp4',
    'video',
    true
  ),
  -- goblet_squat
  (
    'Sentadilla goblet',
    'Piernas',
    'dumbbell',
    'Sujeta la mancuerna al pecho, baja con torso erguido y rodillas hacia fuera.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/goblet_squat.mp4',
    'video',
    true
  ),
  -- incline_bench_dumbbell_row
  (
    'Remo con mancuernas en banco inclinado',
    'Espalda',
    'dumbbell',
    'Apoya el pecho en banco a 30-45 grados y jala las mancuernas hacia la cadera con soporte lumbar total.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/incline_bench_dumbbell_row.mp4',
    'video',
    true
  ),
  -- leg_curl
  (
    'Curl femoral',
    'Isquiotibiales',
    'machine',
    'Ajusta el rodillo sobre los tobillos y flexiona las rodillas de forma controlada.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/leg_curl.mp4',
    'video',
    true
  ),
  -- low_pulley_row
  (
    'Remo en polea baja',
    'Espalda',
    'machine',
    'Siéntate con torso erguido y lleva el maneral hacia el ombligo retrayendo las escápulas.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/low_pulley_row.mp4',
    'video',
    true
  ),
  -- parallel_dips
  (
    'Fondos en paralelas',
    'Pecho y tríceps',
    'bodyweight',
    'Suspéndete con brazos rectos, desciende inclinando el torso y empuja hasta extender brazos.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/parallel_dips.mp4',
    'video',
    true
  ),
  -- tricep_extension_dumbbell
  (
    'Extensión de tríceps con mancuerna',
    'Tríceps',
    'dumbbell',
    'Sentado, sostén la mancuerna detrás de la cabeza y extiende codos verticalmente.',
    'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/tricep_extension_dumbbell.mp4',
    'video',
    true
  )
ON CONFLICT (name, equipment) DO UPDATE SET
  muscle_group = EXCLUDED.muscle_group,
  instructions = EXCLUDED.instructions,
  media_url = EXCLUDED.media_url,
  media_type = EXCLUDED.media_type,
  is_active = true;

COMMIT;
