/**
 * The AI pages' words that only the app needs, in the app's six languages,
 * merged over the site's own (utils/translations) by ai.ts: the site speaks
 * of a browser and a downloaded model, the app of this iPhone and Apple's
 * model.
 *
 * - `toolsAi`: the site's own keys, replaced. The line under the cloud button
 *   (`cloudConsent`) names the AI provider: App Review 5.1.2(i).
 * - `appAi`: why Apple's model can't run (`local_<state>`, ai.ts).
 */
export const aiMessages: Record<string, Record<string, Record<string, string>>> = {
  en: {
    appAi: {
      local_notEnabled: "Turn on Apple Intelligence in the Settings app to use it.",
      local_notReady: "Apple Intelligence is still getting its model ready. Try again in a little while.",
      local_notEligible: "This iPhone can't run Apple Intelligence (it needs an iPhone 15 Pro or newer).",
      local_unavailable: "Apple's on-device model can't run right now.",
    },
    toolsAi: {
      localPro3: "Apple's own model, already on your iPhone: nothing to download",
      localDownloaded: "Works offline",
      localCon2: "Needs Apple Intelligence (iPhone 15 Pro or newer)",
      privateDownloaded: "Runs on this iPhone, nothing to download",
      cloudConsent: "Only the anonymized excerpts shown below, sent to WhatsAnalyze's server and our AI provider (OpenAI or Anthropic) to write the reading. We don't store them, and the provider doesn't train on them. The reading on this iPhone sends nothing.",
      error_not_subscribed: "Pro couldn't be confirmed. In Settings, tap Restore purchases, or unlock again with your email from the website.",
      error_offline: "You're offline. The cloud AI needs the internet; the reading on this iPhone works without.",
      error_cloud: "The cloud AI is unavailable right now. Please try again in a minute.",
    },
  },
  de: {
    appAi: {
      local_notEnabled: "Schalte Apple Intelligence in der Einstellungen-App ein, um es zu nutzen.",
      local_notReady: "Apple Intelligence bereitet sein Modell noch vor. Versuch es gleich noch einmal.",
      local_notEligible: "Dieses iPhone kann Apple Intelligence nicht ausführen (es braucht ein iPhone 15 Pro oder neuer).",
      local_unavailable: "Apples Modell auf dem Gerät kann gerade nicht laufen.",
    },
    toolsAi: {
      localPro3: "Apples eigenes Modell, schon auf deinem iPhone: nichts herunterzuladen",
      localDownloaded: "Funktioniert offline",
      localCon2: "Braucht Apple Intelligence (iPhone 15 Pro oder neuer)",
      privateDownloaded: "Läuft auf diesem iPhone, nichts herunterzuladen",
      cloudConsent: "Nur die anonymisierten Auszüge unten, an den Server von WhatsAnalyze und unseren KI-Anbieter (OpenAI oder Anthropic), um die Auswertung zu schreiben. Wir speichern sie nicht, und der Anbieter trainiert nicht damit. Die Auswertung auf dem iPhone sendet nichts.",
      error_not_subscribed: "Pro konnte nicht bestätigt werden. Tippe in den Einstellungen auf „Käufe wiederherstellen“ oder schalte Pro noch einmal mit deiner E-Mail von der Website frei.",
      error_offline: "Du bist offline. Die Cloud-KI braucht Internet; die Auswertung auf dem iPhone geht auch ohne.",
      error_cloud: "Die Cloud-KI ist gerade nicht erreichbar. Bitte versuch es in einer Minute noch einmal.",
    },
  },
  es: {
    appAi: {
      local_notEnabled: "Activa Apple Intelligence en la app Ajustes para usarlo.",
      local_notReady: "Apple Intelligence aún está preparando su modelo. Vuelve a intentarlo en un rato.",
      local_notEligible: "Este iPhone no puede usar Apple Intelligence (necesita un iPhone 15 Pro o posterior).",
      local_unavailable: "El modelo de Apple en el dispositivo no puede funcionar ahora mismo.",
    },
    toolsAi: {
      localPro3: "El propio modelo de Apple, ya en tu iPhone: nada que descargar",
      localDownloaded: "Funciona sin conexión",
      localCon2: "Necesita Apple Intelligence (iPhone 15 Pro o posterior)",
      privateDownloaded: "Funciona en este iPhone, sin descargas",
      cloudConsent: "Solo los fragmentos anonimizados de abajo, enviados al servidor de WhatsAnalyze y a nuestro proveedor de IA (OpenAI o Anthropic) para escribir el análisis. No los guardamos y el proveedor no entrena con ellos. El análisis en este iPhone no envía nada.",
      error_not_subscribed: "No se pudo confirmar Pro. En Ajustes, toca Restaurar compras, o desbloquéalo de nuevo con tu e-mail de la web.",
      error_offline: "Estás sin conexión. La IA en la nube necesita internet; el análisis en este iPhone funciona sin ella.",
      error_cloud: "La IA en la nube no está disponible ahora mismo. Inténtalo de nuevo en un minuto.",
    },
  },
  fr: {
    appAi: {
      local_notEnabled: "Active Apple Intelligence dans l'app Réglages pour l'utiliser.",
      local_notReady: "Apple Intelligence prépare encore son modèle. Réessaie dans un petit moment.",
      local_notEligible: "Cet iPhone ne peut pas utiliser Apple Intelligence (il faut un iPhone 15 Pro ou plus récent).",
      local_unavailable: "Le modèle d'Apple sur l'appareil ne peut pas fonctionner pour le moment.",
    },
    toolsAi: {
      localPro3: "Le modèle d'Apple, déjà sur ton iPhone : rien à télécharger",
      localDownloaded: "Fonctionne hors ligne",
      localCon2: "Nécessite Apple Intelligence (iPhone 15 Pro ou plus récent)",
      privateDownloaded: "Sur cet iPhone, rien à télécharger",
      cloudConsent: "Uniquement les extraits anonymisés ci-dessous, envoyés au serveur de WhatsAnalyze et à notre fournisseur d'IA (OpenAI ou Anthropic) pour écrire l'analyse. Nous ne les conservons pas, et le fournisseur ne s'en sert pas pour s'entraîner. L'analyse sur cet iPhone n'envoie rien.",
      error_not_subscribed: "Pro n'a pas pu être confirmé. Dans Réglages, touche Restaurer les achats, ou débloque-le à nouveau avec ton e-mail du site.",
      error_offline: "Tu es hors ligne. L'IA dans le cloud a besoin d'internet ; l'analyse sur cet iPhone fonctionne sans.",
      error_cloud: "L'IA dans le cloud n'est pas disponible pour le moment. Réessaie dans une minute.",
    },
  },
  pt: {
    appAi: {
      local_notEnabled: "Ative o Apple Intelligence no app Ajustes para usar.",
      local_notReady: "O Apple Intelligence ainda está preparando o modelo. Tente de novo daqui a pouco.",
      local_notEligible: "Este iPhone não roda o Apple Intelligence (precisa de um iPhone 15 Pro ou mais recente).",
      local_unavailable: "O modelo da Apple no aparelho não pode rodar agora.",
    },
    toolsAi: {
      localPro3: "O próprio modelo da Apple, já no seu iPhone: nada para baixar",
      localDownloaded: "Funciona offline",
      localCon2: "Precisa do Apple Intelligence (iPhone 15 Pro ou mais recente)",
      privateDownloaded: "Roda neste iPhone, nada para baixar",
      cloudConsent: "Só os trechos anonimizados abaixo, enviados ao servidor do WhatsAnalyze e ao nosso provedor de IA (OpenAI ou Anthropic) para escrever a análise. Não os guardamos, e o provedor não treina com eles. A análise neste iPhone não envia nada.",
      error_not_subscribed: "Não foi possível confirmar o Pro. Em Ajustes, toque em Restaurar compras, ou desbloqueie de novo com seu e-mail do site.",
      error_offline: "Você está offline. A IA na nuvem precisa de internet; a análise neste iPhone funciona sem.",
      error_cloud: "A IA na nuvem não está disponível agora. Tente de novo em um minuto.",
    },
  },
  it: {
    appAi: {
      local_notEnabled: "Attiva Apple Intelligence nell'app Impostazioni per usarlo.",
      local_notReady: "Apple Intelligence sta ancora preparando il suo modello. Riprova tra poco.",
      local_notEligible: "Questo iPhone non può usare Apple Intelligence (serve un iPhone 15 Pro o successivo).",
      local_unavailable: "Il modello di Apple sul dispositivo non può funzionare in questo momento.",
    },
    toolsAi: {
      localPro3: "Il modello di Apple, già sul tuo iPhone: niente da scaricare",
      localDownloaded: "Funziona offline",
      localCon2: "Richiede Apple Intelligence (iPhone 15 Pro o successivo)",
      privateDownloaded: "Funziona su questo iPhone, niente da scaricare",
      cloudConsent: "Solo gli estratti anonimizzati qui sotto, inviati al server di WhatsAnalyze e al nostro fornitore di IA (OpenAI o Anthropic) per scrivere l'analisi. Non li conserviamo, e il fornitore non li usa per l'addestramento. L'analisi su questo iPhone non invia nulla.",
      error_not_subscribed: "Non è stato possibile confermare Pro. In Impostazioni, tocca Ripristina acquisti, oppure sbloccalo di nuovo con la tua e-mail del sito.",
      error_offline: "Sei offline. L'IA nel cloud ha bisogno di internet; l'analisi su questo iPhone funziona anche senza.",
      error_cloud: "L'IA nel cloud non è disponibile al momento. Riprova tra un minuto.",
    },
  },
};
