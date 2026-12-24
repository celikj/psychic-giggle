// The store copy, per language, in the order of the shots (Ali, 2026-12-24).
// head: [first line, second line]; the line marked with * is the bold one. iPad has its own bedtime line.
// screen: the line under each shot's symbol. foot: the lines under the first two shots.
// tasks: the sample items, the same ones the app's raw screens use.
const COPY = {
  en: {
    clock: '9:41',
    head: [['Apps stay locked', '*until it’s done.'], ['The apps you scroll', '*stay shut.'], ['Your to-do list', '*is the key.'], ['Finish your list,', '*get your apps back.'],
      ['*Lock your phone', 'at bedtime.'], ['Build streaks', '*that stick.'], ['See how often', '*you held back.']],
    ipadBedtime: ['*Lock your iPad', 'at bedtime.'],
    screen: ['1 locking item left', 'Instagram is<br>locked by Steadlock', 'Done today', 'Apps Unlocked', 'Sleep lock', 'days in a row', 'Held back this week'],
    foot: [['Real app blocking', 'with Apple Screen Time'], ['No account needed', 'Blocks stay on your device']],
    tasks: ['Morning workout', 'Take vitamins', 'Read 20 pages'], morning: '7:00 AM', evening: '7:00 PM',
  },
  tr: {
    clock: '21:41',
    head: [['Uygulamalar kilitli,', '*işin bitene kadar.'], ['Sürekli açtığın', '*uygulamalar kapalı.'], ['Anahtar,', '*yapılacaklar listen.'], ['Listeni bitir,', '*uygulamalar açılsın.'],
      ['Yatma saatinde', '*telefonunu kilitle.'], ['Her gün', '*serini büyüt.'], ['Kendini kaç kez', '*tuttuğunu gör.']],
    ipadBedtime: ['Yatma saatinde', '*iPad’ini kilitle.'],
    screen: ['1 kilitleyen öğe kaldı', 'Instagram, Steadlock<br>tarafından engellendi', 'Bugün tamamlandı', 'Uygulamalar açık', 'Uyku kilidi', 'gün üst üste', 'Bu hafta durdurulan'],
    foot: [['Gerçek engelleme', 'Apple Ekran Süresi ile'], ['Hesap gerekmez', 'Engellerin cihazında kalır']],
    tasks: ['Sabah sporu', 'Vitamin al', '20 sayfa oku'], morning: '7:00', evening: '19:00',
  },
  de: {
    clock: '21:41',
    head: [['Apps bleiben gesperrt,', '*bis alles erledigt ist.'], ['Deine Zeitfresser', '*bleiben zu.'], ['Deine To-do-Liste', '*ist der Schlüssel.'], ['Liste abhaken,', '*Apps sind zurück.'],
      ['*Sperr dein Handy', 'zur Schlafenszeit.'], ['Bau Serien auf,', '*die halten.'], ['Sieh, wie oft du', '*widerstanden hast.']],
    ipadBedtime: ['*Sperr dein iPad', 'zur Schlafenszeit.'],
    screen: ['Noch 1 Aufgabe offen', 'Instagram ist von<br>Steadlock gesperrt', 'Heute erledigt', 'Apps freigegeben', 'Schlafsperre', 'Tage in Folge', 'Diese Woche aufgehalten'],
    foot: [['Echte App-Sperre', 'mit Apples Bildschirmzeit'], ['Kein Konto nötig', 'Sperren bleiben auf dem Gerät']],
    tasks: ['Morgensport', 'Vitamine nehmen', '20 Seiten lesen'], morning: '7:00', evening: '19:00',
  },
  es: {
    clock: '21:41',
    head: [['Apps bloqueadas', '*hasta que termines.'], ['Las redes sociales', '*siguen cerradas.'], ['Tu lista de tareas', '*es la llave.'], ['Termina tu lista,', '*recupera tus apps.'],
      ['*Bloquea el móvil', 'al irte a dormir.'], ['Crea rachas', '*que duran.'], ['Mira cuántas veces', '*te frenaste.']],
    ipadBedtime: ['*Bloquea el iPad', 'al irte a dormir.'],
    screen: ['Queda 1 tarea', 'Instagram está<br>bloqueado por Steadlock', 'Hecho hoy', 'Apps desbloqueadas', 'Bloqueo de sueño', 'días seguidos', 'Frenadas esta semana'],
    foot: [['Bloqueo real de apps', 'con Tiempo de uso de Apple'], ['Sin crear cuenta', 'Bloqueos solo en tu dispositivo']],
    tasks: ['Hacer ejercicio', 'Tomar vitaminas', 'Leer 20 páginas'], morning: '7:00', evening: '19:00',
  },
  fr: {
    clock: '21:41',
    head: [['D’abord tes tâches,', '*ensuite tes apps.'], ['Les apps qui t’aspirent', '*restent fermées.'], ['Ta liste de tâches', '*est la clé.'], ['Finis ta liste,', '*récupère tes apps.'],
      ['*Bloque ton téléphone', 'au coucher.'], ['Construis des séries', '*qui tiennent.'], ['Vois combien de fois', '*tu as résisté.']],
    ipadBedtime: ['*Bloque ton iPad', 'au coucher.'],
    screen: ['Il reste 1 tâche', 'Instagram est<br>bloqué par Steadlock', 'Terminé aujourd’hui', 'Apps débloquées', 'Verrou du sommeil', 'jours d’affilée', 'Retenues cette semaine'],
    foot: [['Vrai blocage d’apps', 'avec Temps d’écran d’Apple'], ['Aucun compte requis', 'Tes blocages restent sur l’appareil']],
    tasks: ['Sport du matin', 'Prendre ses vitamines', 'Lire 20 pages'], morning: '7:00', evening: '19:00',
  },
};
