// The store copy (approved storyboard, 2026-12-21), per language.
// Each shot: [kicker, headline, small line].
const COPY = {
  en: {
    shots: [
      ['STEADLOCK', "Lock apps until it's done", 'Your to-do is the key'],
      ['LOCKING TASKS', 'Pick a task, pick your distractions', 'Social apps stay shut until you finish'],
      ['UNLOCK', 'Check it off, get your apps back', 'Instant unlock, every time'],
      ["BLOCK STATS", "See how often you held back", "Every blocked open, counted"],
      ['SLEEP LOCK', 'Lock your phone at bedtime', 'From bedtime until you wake up'],
      ['STREAKS', 'Build streaks that stick', 'Freezes save a missed day'],
      ['PRIVACY', 'Your Screen Time stays private', 'We never see which apps you use'],
    ],
  },
  tr: {
    shots: [
      ['STEADLOCK', 'Bitirene kadar uygulamaları kilitle', 'Anahtar, yapılacaklar listen'],
      ['KİLİTLEYEN GÖREVLER', 'Bir görev seç, dikkat dağıtıcıları seç', 'Sosyal medya, sen bitirene kadar kapalı'],
      ['KİLİT AÇMA', 'İşaretle, uygulamaların geri gelsin', 'Her seferinde anında açılır'],
      ["ENGEL İSTATİSTİĞİ", "Kaç kez kendini tuttuğunu gör", "Engellenen her açılış sayılır"],
      ['UYKU KİLİDİ', 'Yatarken telefonunu kilitle', 'Yatma saatinden uyanana kadar'],
      ['SERİLER', 'Bozulmayan seriler kur', 'Seri koruması kaçan günü kurtarır'],
      ['GİZLİLİK', 'Ekran Süren sende kalır', 'Hangi uygulamaları kullandığını asla görmeyiz'],
    ],
  },
  de: {
    shots: [
      ['STEADLOCK', 'Apps gesperrt, bis es erledigt ist', 'Deine To-do-Liste ist der Schlüssel'],
      ['SPERRENDE AUFGABEN', 'Wähl eine Aufgabe und deine Ablenkungen', 'Social Apps bleiben zu, bis du fertig bist'],
      ['ENTSPERREN', 'Abhaken, Apps zurückbekommen', 'Sofort entsperrt, jedes Mal'],
      ["SPERRSTATISTIK", "Sieh, wie oft du widerstanden hast", "Jedes gesperrte Öffnen zählt"],
      ['SCHLAFSPERRE', 'Sperr dein Handy zur Schlafenszeit', 'Von der Schlafenszeit bis zum Aufwachen'],
      ['SERIEN', 'Serien, die halten', 'Ein Schutz rettet einen verpassten Tag'],
      ['DATENSCHUTZ', 'Deine Bildschirmzeit bleibt privat', 'Wir sehen nie, welche Apps du nutzt'],
    ],
  },
  es: {
    shots: [
      ['STEADLOCK', 'Bloquea apps hasta terminar', 'Tu lista de tareas es la llave'],
      ['TAREAS CON BLOQUEO', 'Elige una tarea y tus distracciones', 'Las redes sociales, cerradas hasta que termines'],
      ['DESBLOQUEO', 'Márcala y recupera tus apps', 'Desbloqueo al instante, siempre'],
      ["ESTADÍSTICAS", "Mira cuántas veces te frenaste", "Cada apertura bloqueada cuenta"],
      ['BLOQUEO DE SUEÑO', 'Bloquea el móvil al irte a dormir', 'Desde la hora de dormir hasta que despiertas'],
      ['RACHAS', 'Rachas que se mantienen', 'Un protector salva un día perdido'],
      ['PRIVACIDAD', 'Tu tiempo de uso es privado', 'Nunca vemos qué apps usas'],
    ],
  },
  fr: {
    shots: [
      ['STEADLOCK', "Pas d'apps tant que ce n'est pas fait", 'Ta liste de tâches est la clé'],
      ['TÂCHES VERROUILLANTES', 'Choisis une tâche et tes distractions', "Les réseaux sociaux restent fermés jusqu'à la fin"],
      ['DÉVERROUILLAGE', 'Coche-la, récupère tes apps', 'Déverrouillage immédiat, à chaque fois'],
      ["STATISTIQUES", "Vois combien de fois tu as résisté", "Chaque ouverture bloquée est comptée"],
      ['VERROU DU SOMMEIL', 'Verrouille ton téléphone au coucher', "Du coucher jusqu'au réveil"],
      ['SÉRIES', 'Des séries qui tiennent', 'Une protection sauve un jour manqué'],
      ['CONFIDENTIALITÉ', "Ton temps d'écran reste privé", 'Nous ne voyons jamais quelles apps tu utilises'],
    ],
  },
};
