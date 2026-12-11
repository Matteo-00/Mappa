// Supabase Edge Function: gestione-attivita
//
// "Gestisci questa attività": i titolari di ristoranti, bar, hotel,
// agriturismi, botteghe e strutture sportive chiedono di gestire la loro
// scheda; gli admin approvano (sempre a mano); poi il titolare propone
// modifiche, che restano in revisione e si pubblicano da sole dopo 3 giorni
// se nessun admin decide prima.
//
// Azioni (campo "azione" del corpo JSON):
//   Utente collegato
//     richiedi          { entity_type, entity_id, nome, telefono, messaggio }
//     proponi           { entity_type, entity_id, dati }
//     proponi_evento    { entity_type, entity_id, titolo, descrizione, luogo,
//                         latitudine, longitudine, data_inizio, data_fine,
//                         image_url }  solo titolari approvati; l'evento resta
//                         in revisione e si pubblica da solo dopo 3 giorni
//   Admin
//     decidi_richiesta  { id, approva: true|false, motivo? }
//     revoca            { id }
//     decidi_modifica   { id, approva: true|false, motivo? }
//     decidi_evento     { id, approva: true|false, motivo? }
//     invita            { ids: [...] }  invito alle strutture della pagina
//                       visitgubbio.eu/reports (tabella inviti_strutture);
//                       massimo LIMITE_INVITI_GIORNO al giorno
//     benvenuto         { entity_type, entity_id, email, titolare? }
//                       email di benvenuto (da info@) al locale appena
//                       inserito; una sola volta per attività e indirizzo
//   Programma automatico (header x-import-secret)
//     pubblica_scadute
//
// Email (Resend, chiave RESEND_API_KEY tra i "Secrets" delle funzioni):
//   - agli admin (e a info@visitgubbio.eu): nuove richieste di gestione,
//     modifiche proposte ed eventi proposti dai titolari;
//   - al titolare: richiesta approvata/rifiutata, modifiche approvate,
//     rifiutate o pubblicate in automatico.
// Senza la chiave le email si saltano e tutto il resto funziona.
//
// Deploy:
//   supabase functions deploy gestione-attivita

import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";
import { importPKCS8, SignJWT } from "npm:jose@5.9.6";

const TABLES = ["ristoranti", "bar", "hotel", "luoghi"];
// Tra i "luoghi" si possono gestire solo questi tipi.
const LUOGHI_GESTIBILI = ["agriturismo", "negozio", "sport", "streetfood", "bnb", "pub", "gelateria", "drinkroom", "discoteca"];
// Campi che il titolare può cambiare (posizione, categoria, voto della
// redazione e collegamenti restano agli admin).
const CAMPI = ["nome", "descrizione", "indirizzo", "telefono", "sito_web", "tags", "image_url", "galleria", "menu"];
const MAX_FOTO = 6; // foto del locale
const MAX_MENU = 6; // foto di menu / listino prezzi
const ORE_REVISIONE = 72; // 3 giorni, per modifiche ed eventi
const FROM = "Visit Gubbio <noreply@visitgubbio.eu>";
// Dove arrivano gli avvisi per gli admin (nuove richieste di gestione).
const ADMIN_EMAIL = "info@visitgubbio.eu";
// Mittente dell'email di benvenuto ai locali: le risposte arrivano a info@.
const FROM_INFO = "Visit Gubbio <info@visitgubbio.eu>";
const APP_URL = "https://visitgubbio.eu/app";
// Inviti alle strutture: il piano gratuito di Resend manda al massimo 100
// email al giorno; con il piano Pro non c'è limite, ma per non finire
// nello spam ne mandiamo al massimo 60 al giorno.
const LIMITE_INVITI_GIORNO = 60;
const INVITI_PER_CHIAMATA = 25;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const s = (v: unknown, max: number) => String(v ?? "").trim().slice(0, max);

// ------------------------------------------------------------------ email
type Lang = "it" | "en" | "de" | "fr";
const MAILS: Record<string, Record<Lang, [string, string]>> = {
  ricevuta: {
    it: ["Abbiamo ricevuto la tua richiesta per {n}", "Grazie! Abbiamo ricevuto la tua richiesta di gestire {n} su Visit Gubbio. La verificheremo il prima possibile, di solito con una telefonata, e ti scriveremo appena sarà approvata.{m}"],
    en: ["We have received your request for {n}", "Thank you! We have received your request to manage {n} on Visit Gubbio. We will check it as soon as possible, usually with a phone call, and email you once it is approved.{m}"],
    de: ["Wir haben deine Anfrage für {n} erhalten", "Danke! Wir haben deine Anfrage zur Verwaltung von {n} bei Visit Gubbio erhalten. Wir prüfen sie so schnell wie möglich, meist mit einem Anruf, und schreiben dir, sobald sie angenommen ist.{m}"],
    fr: ["Nous avons bien reçu votre demande pour {n}", "Merci ! Nous avons bien reçu votre demande de gestion de {n} sur Visit Gubbio. Nous la vérifierons au plus vite, en général par téléphone, et vous écrirons dès qu'elle sera acceptée.{m}"],
  },
  approvata: {
    it: ["Ora gestisci {n} su Visit Gubbio", "La tua richiesta è stata approvata: da adesso puoi modificare la scheda di {n} direttamente dall'app (testi, contatti e foto). Le modifiche vengono controllate prima della pubblicazione."],
    en: ["You now manage {n} on Visit Gubbio", "Your request has been approved: you can now edit the page of {n} directly from the app (texts, contacts and photos). Changes are reviewed before they go live."],
    de: ["Du verwaltest jetzt {n} bei Visit Gubbio", "Deine Anfrage wurde angenommen: Du kannst die Seite von {n} jetzt direkt in der App bearbeiten (Texte, Kontakte und Fotos). Änderungen werden vor der Veröffentlichung geprüft."],
    fr: ["Vous gérez désormais {n} sur Visit Gubbio", "Votre demande a été acceptée : vous pouvez maintenant modifier la fiche de {n} directement depuis l'application (textes, contacts et photos). Les modifications sont vérifiées avant leur publication."],
  },
  rifiutata: {
    it: ["Richiesta per {n} non approvata", "Non abbiamo potuto approvare la tua richiesta di gestire {n}.{m} Per informazioni scrivici a info@visitgubbio.eu."],
    en: ["Request for {n} not approved", "We could not approve your request to manage {n}.{m} For more information write to info@visitgubbio.eu."],
    de: ["Anfrage für {n} nicht angenommen", "Wir konnten deine Anfrage zur Verwaltung von {n} nicht annehmen.{m} Für Informationen schreib an info@visitgubbio.eu."],
    fr: ["Demande pour {n} non acceptée", "Nous n'avons pas pu accepter votre demande de gestion de {n}.{m} Pour plus d'informations, écrivez à info@visitgubbio.eu."],
  },
  modifica_ok: {
    it: ["Modifiche pubblicate: {n}", "Le modifiche alla scheda di {n} sono state approvate e ora sono visibili a tutti nell'app."],
    en: ["Changes published: {n}", "The changes to the page of {n} have been approved and are now visible to everyone in the app."],
    de: ["Änderungen veröffentlicht: {n}", "Die Änderungen an der Seite von {n} wurden angenommen und sind jetzt für alle in der App sichtbar."],
    fr: ["Modifications publiées : {n}", "Les modifications de la fiche de {n} ont été approuvées et sont maintenant visibles par tous dans l'application."],
  },
  modifica_auto: {
    it: ["Modifiche pubblicate: {n}", "Sono passati 3 giorni dall'invio: le modifiche alla scheda di {n} sono state pubblicate e ora sono visibili a tutti nell'app."],
    en: ["Changes published: {n}", "3 days have passed since you sent them: the changes to the page of {n} have been published and are now visible to everyone in the app."],
    de: ["Änderungen veröffentlicht: {n}", "Seit dem Senden sind 3 Tage vergangen: Die Änderungen an der Seite von {n} wurden veröffentlicht und sind jetzt für alle sichtbar."],
    fr: ["Modifications publiées : {n}", "3 jours se sont écoulés depuis l'envoi : les modifications de la fiche de {n} ont été publiées et sont maintenant visibles par tous."],
  },
  modifica_no: {
    it: ["Modifiche non pubblicate: {n}", "Le ultime modifiche alla scheda di {n} non sono state approvate.{m} Puoi correggerle e inviarle di nuovo dall'app."],
    en: ["Changes not published: {n}", "The latest changes to the page of {n} were not approved.{m} You can correct them and send them again from the app."],
    de: ["Änderungen nicht veröffentlicht: {n}", "Die letzten Änderungen an der Seite von {n} wurden nicht angenommen.{m} Du kannst sie in der App korrigieren und erneut senden."],
    fr: ["Modifications non publiées : {n}", "Les dernières modifications de la fiche de {n} n'ont pas été approuvées.{m} Vous pouvez les corriger et les renvoyer depuis l'application."],
  },
  evento_ok: {
    it: ["Evento pubblicato: {n}", "Il tuo evento {n} è stato pubblicato ed è ora visibile a tutti nella sezione Eventi dell'app."],
    en: ["Event published: {n}", "Your event {n} has been published and is now visible to everyone in the Events section of the app."],
    de: ["Veranstaltung veröffentlicht: {n}", "Deine Veranstaltung {n} wurde veröffentlicht und ist jetzt für alle im Bereich Veranstaltungen der App sichtbar."],
    fr: ["Événement publié : {n}", "Votre événement {n} a été publié et il est maintenant visible par tous dans la section Événements de l'application."],
  },
  evento_no: {
    it: ["Evento non pubblicato: {n}", "Non abbiamo potuto pubblicare il tuo evento {n}.{m} Puoi correggerlo e inviarlo di nuovo dall'app."],
    en: ["Event not published: {n}", "We could not publish your event {n}.{m} You can correct it and send it again from the app."],
    de: ["Veranstaltung nicht veröffentlicht: {n}", "Wir konnten deine Veranstaltung {n} nicht veröffentlichen.{m} Du kannst sie in der App korrigieren und erneut senden."],
    fr: ["Événement non publié : {n}", "Nous n'avons pas pu publier votre événement {n}.{m} Vous pouvez le corriger et le renvoyer depuis l'application."],
  },
};
const MOTIVO: Record<Lang, string> = { it: "Motivo", en: "Reason", de: "Grund", fr: "Motif" };

function esc(t: string) {
  return t.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]!));
}

function layout(title: string, body: string) {
  return `<div style="background:#e5e1db;padding:32px 16px;font-family:-apple-system,Segoe UI,Roboto,Arial,sans-serif">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;margin:0 auto;background:#fff;border-radius:16px;overflow:hidden">
<tr><td style="background:#162b3d;padding:24px 32px;text-align:center;color:#fff;font-size:18px;font-weight:700">Visit Gubbio</td></tr>
<tr><td style="padding:32px"><h2 style="margin:0 0 12px;color:#162b3d;font-size:20px">${esc(title)}</h2>
<p style="margin:0;color:#5f5a54;font-size:14.5px;line-height:1.6">${body}</p></td></tr>
<tr><td style="padding:18px 32px;text-align:center;background:#f7f4ef;color:#8c857d;font-size:11.5px">Visit Gubbio · Scopri. Vivi. Ricorda.</td></tr></table></div>`;
}

async function sendMail(to: string[], subject: string, html: string, from = FROM): Promise<boolean> {
  const key = Deno.env.get("RESEND_API_KEY");
  const list = to.filter(Boolean);
  if (!key || list.length === 0) return false;
  try {
    const res = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({ from, to: list, subject, html }),
    });
    if (!res.ok) console.error("Resend:", res.status, await res.text());
    return res.ok;
  } catch (e) {
    console.error("Resend:", e);
    return false;
  }
}

// "il tuo ristorante", "la tua bottega"... per l'email di benvenuto.
function tuoLocale(table: string, tipo: unknown) {
  if (table === "ristoranti") return "il tuo ristorante";
  if (table === "bar") return "il tuo bar";
  if (table === "hotel") return "la tua struttura";
  switch (String(tipo)) {
    case "agriturismo": return "il tuo agriturismo";
    case "pub": return "il tuo pub";
    case "gelateria": return "la tua gelateria";
    case "drinkroom": return "la tua drink room";
    case "discoteca": return "la tua discoteca";
    case "streetfood": return "il tuo locale";
    case "bnb": return "il tuo B&B";
    case "negozio": return "la tua bottega";
    case "sport": return "il tuo impianto sportivo";
    default: return "il tuo locale";
  }
}

// Un invito per indirizzo email: se lo stesso titolare ha più strutture
// le elenchiamo tutte nella stessa email.
function elencoNomi(nomi: string[]) {
  return nomi.length === 1 ? nomi[0] : nomi.slice(0, -1).join(", ") + " e " + nomi[nomi.length - 1];
}

function mailInvito(nomi: string[], promemoria: boolean) {
  const piu = nomi.length > 1;
  const n = `<strong>${esc(nomi[0])}</strong>`;
  const inserire = piu
    ? `Ci farebbe molto piacere inserire nell'app le vostre strutture:<br>${
      nomi.map((x) => `&nbsp;&nbsp;• <strong>${esc(x)}</strong><br>`).join("")
    }Chi visita la città potrà trovarvi sulla mappa, leggere le vostre schede con foto e contatti e lasciare una recensione.`
    : `Ci farebbe molto piacere inserire anche ${n} nell'app: chi visita la città potrà trovarvi sulla mappa, leggere la vostra scheda con foto e contatti e lasciare una recensione.`;
  const intro = promemoria
    ? "vi riscriviamo nel caso il nostro messaggio precedente vi fosse sfuggito.<br><br>"
    : "";
  const body = `Buongiorno,<br><br>
${intro}siamo lo staff di <strong>Visit Gubbio</strong>: siamo di Gubbio e abbiamo creato un'app per far scoprire la nostra città a chi la visita. Dentro il turista trova tutto quello che gli serve: itinerari a piedi, parcheggi, eventi, storia e monumenti, e i posti migliori dove mangiare, bere e dormire.<br><br>
${inserire}<br><br>
Per aderire basta <strong>rispondere a questa email</strong> dicendoci che vi interessa e indicandoci un giorno e un orario in cui possiamo passare a trovarvi in struttura (se preferite, possiamo sentirci anche in videochiamata). Ci piace conoscerci di persona: vi racconteremo come funziona l'app e decideremo insieme foto, descrizione e contatti da mostrare. Al resto pensiamo noi!<br><br>
<a href="https://visitgubbio.eu" style="display:inline-block;background:#b13b2e;color:#fff;text-decoration:none;padding:12px 22px;border-radius:10px;font-weight:700">Scopri Visit Gubbio</a><br><br>
A presto, magari proprio da voi!<br>
<strong>Lo staff di Visit Gubbio</strong><br>
<a href="mailto:info@visitgubbio.eu" style="color:#b13b2e">info@visitgubbio.eu</a> · <a href="https://visitgubbio.eu" style="color:#b13b2e">visitgubbio.eu</a>
<br><br><span style="font-size:11.5px;color:#8c857d;line-height:1.5">Vi scriviamo perché il vostro indirizzo è pubblicato tra i contatti ${piu ? "delle vostre strutture" : "della vostra struttura"} negli elenchi della Regione Umbria. Se non desiderate ricevere altre comunicazioni da Visit Gubbio rispondete a questa email con "NO": non vi scriveremo più. <a href="https://visitgubbio.eu/privacy-policy.html#contatti-attivita" style="color:#8c857d">Informativa privacy</a></span>`;
  const subject = (promemoria ? "Promemoria: " : "") + (nomi.length > 3
    ? `${nomi.slice(0, 2).join(", ")} e altre ${nomi.length - 2} strutture`
    : elencoNomi(nomi)) + ", vi aspettiamo su Visit Gubbio";
  return { subject, html: layout("Vi aspettiamo su Visit Gubbio!", body) };
}

function mailBenvenuto(nome: string, titolare: string, table: string, tipo: unknown) {
  const n = `<strong>${esc(nome)}</strong>`;
  const saluto = titolare ? `Buongiorno ${esc(titolare)},` : "Buongiorno,";
  const body = `${saluto}<br><br>
siamo lo staff di <strong>Visit Gubbio</strong>, l'app che accompagna turisti e cittadini alla scoperta di Gubbio: storia, itinerari, eventi e i posti migliori dove mangiare, bere e dormire.<br><br>
Con piacere ti comunichiamo che abbiamo inserito ${tuoLocale(table, tipo)} ${n} nell'app: da oggi è visibile sulla mappa a chi visita la città, con una scheda dedicata dove gli utenti possono anche lasciare una recensione.<br><br>
Se sei il titolare, puoi anche gestire la scheda in prima persona: apri la pagina di ${n} nell'app e tocca <strong>"Gestisci questa attività"</strong>. Dopo una breve verifica potrai aggiornare descrizione, contatti e fino a 6 foto, completamente gratis.<br><br>
Se qualche informazione non è corretta, o vuoi raccontarci una novità, rispondi pure a questa email: ti ricontatteremo volentieri per qualsiasi cosa.<br><br>
<a href="${APP_URL}" style="display:inline-block;background:#b13b2e;color:#fff;text-decoration:none;padding:12px 22px;border-radius:10px;font-weight:700">Scarica l'app Visit Gubbio</a><br><br>
Grazie e buon lavoro!<br>
<strong>Lo staff di Visit Gubbio</strong><br>
<a href="mailto:info@visitgubbio.eu" style="color:#b13b2e">info@visitgubbio.eu</a> · <a href="https://visitgubbio.eu" style="color:#b13b2e">visitgubbio.eu</a>
<br><br><span style="font-size:11.5px;color:#8c857d;line-height:1.5">Hai ricevuto questo messaggio perché il tuo indirizzo è pubblicato tra i contatti della tua attività. È un messaggio unico: non ti scriveremo altro senza il tuo consenso. Per non essere più contattato o per cancellare i tuoi dati rispondi a questa email. <a href="https://visitgubbio.eu/privacy-policy.html#contatti-attivita" style="color:#8c857d">Informativa privacy</a></span>`;
  return { subject: `${nome} è su Visit Gubbio`, html: layout(`Benvenuti su Visit Gubbio!`, body) };
}

async function mailUtente(db: SupabaseClient, userId: string, email: string, kind: string, nome: string, motivo?: string | null, extraHtml = "") {
  let lang: Lang = "it";
  try {
    const { data } = await db.auth.admin.getUserById(userId);
    const l = String(data.user?.user_metadata?.lang ?? "it").slice(0, 2);
    if (["it", "en", "de", "fr"].includes(l)) lang = l as Lang;
  } catch (_) { /* si usa l'italiano */ }
  const [subj, text] = MAILS[kind][lang];
  const m = motivo ? ` ${MOTIVO[lang]}: ${motivo}.` : "";
  const fill = (t: string, html: boolean) =>
    t.replaceAll("{n}", html ? `<strong>${esc(nome)}</strong>` : nome).replaceAll("{m}", html ? esc(m) : m);
  await sendMail([email], fill(subj, false), layout(fill(subj, false), fill(text, true) + extraHtml));
}

async function mailAdmin(db: SupabaseClient, r: Record<string, string>) {
  // Tutti gli account admin, più la casella info@visitgubbio.eu.
  const { data } = await db.from("utenti").select("email").eq("ruolo", "admin");
  const to = [...new Set([ADMIN_EMAIL, ...(data ?? []).map((u) => u.email as string)])];
  const body = `Nuova richiesta di gestione per <strong>${esc(r.entity_nome)}</strong>.<br><br>
<strong>Nome:</strong> ${esc(r.nome)}<br><strong>Telefono:</strong> ${esc(r.telefono)}<br>
<strong>Email:</strong> ${esc(r.email)}<br><br><strong>Messaggio:</strong><br>${esc(r.messaggio).replaceAll("\n", "<br>")}<br><br>
Apri l'app con un account admin e tocca l'icona delle segnalazioni nella home per approvarla o rifiutarla.`;
  await sendMail(to, `Richiesta di gestione: ${r.entity_nome}`, layout("Nuova richiesta di gestione", body));
}

// ------------------------------------------------------------------ utilità
async function loadEntity(db: SupabaseClient, table: string, id: string) {
  if (!TABLES.includes(table)) throw new HttpError(400, "Tipo di attività non valido");
  const { data, error } = await db.from(table).select("*").eq("id", id).maybeSingle();
  if (error || !data) throw new HttpError(404, "Attività non trovata");
  if (table === "luoghi" && !LUOGHI_GESTIBILI.includes(String(data.tipo))) {
    throw new HttpError(400, "Questa attività non si può gestire");
  }
  return data as Record<string, unknown>;
}

function cleanDati(raw: Record<string, unknown>, supabaseUrl: string) {
  const out: Record<string, unknown> = {};
  if ("nome" in raw) {
    const v = s(raw.nome, 120);
    if (v.length < 2) throw new HttpError(400, "Il nome è troppo corto");
    out.nome = v;
  }
  if ("descrizione" in raw) out.descrizione = s(raw.descrizione, 3000);
  if ("indirizzo" in raw) out.indirizzo = s(raw.indirizzo, 200);
  if ("telefono" in raw) {
    const v = s(raw.telefono, 30);
    if (v && !/^[+0-9 ()./-]{5,30}$/.test(v)) throw new HttpError(400, "Numero di telefono non valido");
    out.telefono = v || null;
  }
  if ("sito_web" in raw) {
    let v = s(raw.sito_web, 300);
    if (v && !/^https?:\/\//i.test(v)) v = "https://" + v;
    if (v) {
      try { new URL(v); } catch (_) { throw new HttpError(400, "Indirizzo del sito non valido"); }
    }
    out.sito_web = v || null;
  }
  if ("tags" in raw) {
    const list = Array.isArray(raw.tags) ? raw.tags : [];
    out.tags = list.map((t) => s(t, 40)).filter(Boolean).slice(0, 8);
  }
  // Foto: solo immagini caricate sul nostro spazio Supabase.
  const ours = (u: unknown) => typeof u === "string" && u.startsWith(`${supabaseUrl}/storage/v1/object/public/immagini/`);
  if ("image_url" in raw) {
    if (raw.image_url && !ours(raw.image_url)) throw new HttpError(400, "Foto non valida");
    out.image_url = raw.image_url || null;
  }
  if ("galleria" in raw) {
    const list = Array.isArray(raw.galleria) ? raw.galleria : [];
    if (list.length > MAX_FOTO) throw new HttpError(400, `Massimo ${MAX_FOTO} foto`);
    out.galleria = list.map((f) => {
      const o = f as Record<string, unknown>;
      if (!ours(o?.url) || (o.thumb && !ours(o.thumb))) throw new HttpError(400, "Foto non valida");
      return { url: o.url, thumb: o.thumb || o.url };
    });
  }
  if ("menu" in raw) {
    const list = Array.isArray(raw.menu) ? raw.menu : [];
    if (list.length > MAX_MENU) throw new HttpError(400, `Massimo ${MAX_MENU} foto del menu`);
    out.menu = list.map((f) => {
      const o = f as Record<string, unknown>;
      if (!ours(o?.url) || (o.thumb && !ours(o.thumb))) throw new HttpError(400, "Foto non valida");
      return { url: o.url, thumb: o.thumb || o.url };
    });
  }
  return out;
}

async function translate(supabaseUrl: string, serviceKey: string, table: string, id: string) {
  try {
    await fetch(`${supabaseUrl}/functions/v1/translate-content`, {
      method: "POST",
      headers: { Authorization: `Bearer ${serviceKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({ entity_type: table, entity_id: id }),
    });
  } catch (e) {
    console.error("translate-content:", e);
  }
}

async function applyEdit(
  db: SupabaseClient, supabaseUrl: string, serviceKey: string,
  edit: Record<string, unknown>, stato: string,
) {
  const table = String(edit.entity_type);
  const id = String(edit.entity_id);
  const dati = cleanDati(edit.dati as Record<string, unknown>, supabaseUrl);
  const { error } = await db.from(table).update(dati).eq("id", id);
  if (error) throw error;
  await db.from("modifiche_attivita")
    .update({ stato, deciso_at: new Date().toISOString() }).eq("id", edit.id);
  const testo = ["nome", "descrizione", "indirizzo", "tags"].some((k) => k in dati);
  if (testo) await translate(supabaseUrl, serviceKey, table, id);
  const { data: u } = await db.from("utenti").select("email").eq("id", edit.user_id).maybeSingle();
  if (u?.email) {
    await mailUtente(db, String(edit.user_id), u.email, stato === "pubblicata_auto" ? "modifica_auto" : "modifica_ok",
      String(dati.nome ?? edit.entity_nome ?? ""));
  }
}

// Pubblica un evento proposto da un titolare: diventa un normale evento
// (tabella eventi) con il collegamento all'attività che lo organizza.
async function applyEvent(
  db: SupabaseClient, supabaseUrl: string, serviceKey: string,
  ev: Record<string, unknown>, stato: string,
) {
  const { data: nuovo, error } = await db.from("eventi").insert({
    titolo: ev.titolo, descrizione: ev.descrizione, luogo: ev.luogo,
    latitudine: ev.latitudine ?? 43.3519, longitudine: ev.longitudine ?? 12.5773,
    image_url: ev.image_url, data_inizio: ev.data_inizio, data_fine: ev.data_fine,
    stato: "pubblicato", fonte: "attivita",
    entity_type: ev.entity_type, entity_id: ev.entity_id, entity_nome: ev.entity_nome,
  }).select("id").single();
  if (error) throw error;
  await db.from("eventi_proposte")
    .update({ stato, evento_id: nuovo.id, deciso_at: new Date().toISOString() }).eq("id", ev.id);
  await translate(supabaseUrl, serviceKey, "eventi", String(nuovo.id));
  const { data: u } = await db.from("utenti").select("email").eq("id", ev.user_id).maybeSingle();
  if (u?.email) await mailUtente(db, String(ev.user_id), u.email, "evento_ok", String(ev.titolo ?? ""));
}

async function mailAdminEvento(db: SupabaseClient, ev: Record<string, unknown>) {
  const { data } = await db.from("utenti").select("email").eq("ruolo", "admin");
  const to = [...new Set([ADMIN_EMAIL, ...(data ?? []).map((u) => u.email as string)])];
  const quando = (v: unknown) => new Date(String(v)).toLocaleString("it-IT", { timeZone: "Europe/Rome", dateStyle: "short", timeStyle: "short" });
  const body = `<strong>${esc(String(ev.entity_nome))}</strong> propone un nuovo evento.<br><br>
<strong>${esc(String(ev.titolo))}</strong><br>${esc(quando(ev.data_inizio))} → ${esc(quando(ev.data_fine))}<br>${esc(String(ev.luogo))}<br><br>
${esc(String(ev.descrizione)).replaceAll("\n", "<br>")}<br><br>
Se nessuno decide entro 3 giorni verrà pubblicato in automatico. Apri l'app con un account admin e tocca l'icona delle segnalazioni nella home, scheda «Eventi».`;
  await sendMail(to, `Nuovo evento da approvare: ${ev.titolo}`, layout("Nuovo evento proposto", body));
}

const NOMI_CAMPI: Record<string, string> = {
  nome: "Nome", descrizione: "Descrizione", indirizzo: "Indirizzo", telefono: "Telefono",
  sito_web: "Sito web", tags: "Tag", image_url: "Foto principale", galleria: "Foto del locale", menu: "Menu / listino",
};

// Avviso a info@ (e agli admin) quando un titolare propone modifiche.
async function mailAdminModifica(db: SupabaseClient, nome: string, email: string, dati: Record<string, unknown>) {
  const { data } = await db.from("utenti").select("email").eq("ruolo", "admin");
  const to = [...new Set([ADMIN_EMAIL, ...(data ?? []).map((u) => u.email as string)])];
  const righe = Object.entries(dati).map(([k, v]) => {
    let val: string;
    if (Array.isArray(v) && (k === "galleria" || k === "menu")) val = `${v.length} foto`;
    else if (Array.isArray(v)) val = v.join(", ");
    else if (k === "image_url") val = v ? "nuova foto" : "rimossa";
    else val = String(v ?? "—");
    if (val.length > 300) val = val.slice(0, 300) + "…";
    return `<strong>${esc(NOMI_CAMPI[k] ?? k)}:</strong> ${esc(val).replaceAll("\n", "<br>")}`;
  }).join("<br>");
  const body = `Il titolare di <strong>${esc(nome)}</strong> (${esc(email)}) ha proposto delle modifiche alla scheda.<br><br>${righe}<br><br>
Se nessuno decide entro 3 giorni verranno pubblicate in automatico. Apri l'app con un account admin e tocca l'icona delle segnalazioni nella home, scheda «Modifiche».`;
  await sendMail(to, `Modifiche da controllare: ${nome}`, layout("Modifiche proposte", body));
}

// ------------------------------------------------------------------ main

// ==================================================== statistiche
// Numeri per la pagina /reports: utenti registrati (Supabase) e download
// da App Store Connect e Google Play. Le chiavi degli store stanno nei
// Secrets della funzione; se mancano quel riquadro risulta "da collegare".
const GIORNI_GRAFICO = 14;
const PLAY_PACKAGE = "it.visitgubbio.app";
const ANNO_INIZIO = 2025;

type Giorno = { data: string; n: number };

// Data (AAAA-MM-GG) in ora italiana
function giornoRoma(d: Date) {
  return d.toLocaleDateString("sv-SE", { timeZone: "Europe/Rome" });
}
function spostaGiorni(iso: string, n: number) {
  const d = new Date(iso + "T12:00:00Z");
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}
function ultimiGiorni(fine: string, quanti: number) {
  const out: string[] = [];
  for (let i = quanti - 1; i >= 0; i--) out.push(spostaGiorni(fine, -i));
  return out;
}
function giorniFa(iso: string, oggi: string) {
  return Math.round((Date.parse(oggi + "T12:00:00Z") - Date.parse(iso + "T12:00:00Z")) / 86400000);
}

async function cacheLeggi(db: SupabaseClient, store: string, chiave: string) {
  const { data } = await db.from("statistiche_cache").select("valore")
    .eq("store", store).eq("chiave", chiave).maybeSingle();
  return data ? data.valore : undefined;
}
async function cacheScrivi(db: SupabaseClient, store: string, chiave: string, valore: unknown) {
  await db.from("statistiche_cache").upsert({ store, chiave, valore, aggiornato_at: new Date().toISOString() });
}

async function statUtenti(db: SupabaseClient, oggi: string) {
  const giorni: string[] = [];
  for (let page = 1; page <= 100; page++) {
    const { data, error } = await db.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) throw error;
    for (const u of data.users) {
      if ((u as { is_anonymous?: boolean }).is_anonymous) continue;
      giorni.push(giornoRoma(new Date(u.created_at)));
    }
    if (data.users.length < 1000) break;
  }
  const conta = (n: number) => giorni.filter((g) => giorniFa(g, oggi) < n).length;
  return {
    totale: giorni.length,
    oggi: conta(1),
    ultimi7: conta(7),
    ultimi30: conta(30),
    giorni: ultimiGiorni(oggi, GIORNI_GRAFICO).map((d) => ({ data: d, n: giorni.filter((g) => g === d).length })),
  };
}

// ---------------------------------------------------- App Store Connect
// Download = prime installazioni (Product Type 1, 1F, 1T, F1): esclusi
// aggiornamenti e nuovi download dello stesso utente.
const APPLE_DOWNLOAD = new Set(["1", "1F", "1T", "F1"]);

// Ricostruisce la chiave in formato PEM pulito: nei Secrets gli a capo
// possono diventare spazi o "\n" scritti a mano.
function pemPkcs8(raw: string) {
  const corpo = raw.replace(/\\n/g, "\n").replace(/-----(BEGIN|END)[^-]*-----/g, "")
    .replace(/[^A-Za-z0-9+/=]/g, "");
  if (!corpo) throw new Error("chiave vuota");
  return "-----BEGIN PRIVATE KEY-----\n" + (corpo.match(/.{1,64}/g) ?? []).join("\n") + "\n-----END PRIVATE KEY-----";
}

async function appleToken() {
  const pem = pemPkcs8(String(Deno.env.get("APPLE_PRIVATE_KEY")));
  const key = await importPKCS8(pem, "ES256");
  return await new SignJWT({ aud: "appstoreconnect-v1" })
    .setProtectedHeader({ alg: "ES256", kid: String(Deno.env.get("APPLE_KEY_ID")), typ: "JWT" })
    .setIssuer(String(Deno.env.get("APPLE_ISSUER_ID")))
    .setIssuedAt().setExpirationTime("15m").sign(key);
}

// Unità scaricate in un report (null = report non disponibile)
async function appleReport(token: string, freq: string, data: string): Promise<number | null> {
  const q = new URLSearchParams({
    "filter[frequency]": freq, "filter[reportDate]": data, "filter[reportSubType]": "SUMMARY",
    "filter[reportType]": "SALES", "filter[vendorNumber]": String(Deno.env.get("APPLE_VENDOR_NUMBER")),
    "filter[version]": "1_0",
  });
  const res = await fetch("https://api.appstoreconnect.apple.com/v1/salesReports?" + q, {
    headers: { Authorization: `Bearer ${token}`, Accept: "application/a-gzip" },
  });
  // 404 = nessun dato per quel periodo; 410 = periodo troppo vecchio (Apple
  // tiene i report giornalieri solo per un anno)
  if (res.status === 404 || res.status === 410) { await res.body?.cancel(); return null; }
  if (!res.ok) throw new Error(`App Store ${res.status}: ${(await res.text()).slice(0, 160)}`);
  const testo = await new Response(res.body!.pipeThrough(new DecompressionStream("gzip"))).text();
  const righe = testo.split(/\r?\n/).filter(Boolean);
  const h = (righe.shift() ?? "").split("\t");
  const iU = h.indexOf("Units"), iT = h.indexOf("Product Type Identifier"), iA = h.indexOf("Apple Identifier");
  const appId = Deno.env.get("APPLE_APP_ID");
  let n = 0;
  for (const r of righe) {
    const c = r.split("\t");
    if (!APPLE_DOWNLOAD.has(c[iT])) continue;
    if (appId && iA >= 0 && c[iA] !== appId) continue;
    n += Number(c[iU]) || 0;
  }
  return n;
}

async function statApple(db: SupabaseClient, oggi: string) {
  const token = await appleToken();
  // Report di un periodo, con memoria: i periodi chiusi non cambiano più.
  const leggi = async (freq: string, data: string, chiuso: boolean): Promise<number | null> => {
    const k = `${freq}:${data}`;
    const c = await cacheLeggi(db, "ios", k);
    if (c !== undefined) return Number(c);
    const n = await appleReport(token, freq, data);
    if (n !== null) await cacheScrivi(db, "ios", k, n);
    else if (chiuso) await cacheScrivi(db, "ios", k, 0);
    return n;
  };
  const ieri = spostaGiorni(oggi, -1);
  // un giorno è "chiuso" dopo 4 giorni (prima il report può non esserci ancora)
  const giorno = async (d: string) => (await leggi("DAILY", d, giorniFa(d, oggi) > 4)) ?? 0;
  const giorniMese = (ym: string, fino: string) => {
    const out: string[] = [];
    for (let d = ym + "-01"; d.startsWith(ym) && d <= fino; d = spostaGiorni(d, 1)) out.push(d);
    return out;
  };
  const somma = async (lista: string[]) => (await Promise.all(lista.map(giorno))).reduce((a, b) => a + b, 0);
  const mese = async (ym: string) => {
    const fineMese = spostaGiorni(spostaGiorni(ym + "-01", 32).slice(0, 7) + "-01", -1);
    const n = await leggi("MONTHLY", ym, giorniFa(fineMese, oggi) > 10);
    if (n !== null) return n;
    // report del mese non ancora pronto: sommiamo i giorni (solo se recenti,
    // i giornalieri più vecchi di un anno non esistono più)
    return giorniFa(fineMese, oggi) > 40 ? 0 : await somma(giorniMese(ym, fineMese));
  };
  const annoCorr = Number(oggi.slice(0, 4));
  const meseCorr = oggi.slice(0, 7);
  let totale = 0;
  for (let y = ANNO_INIZIO; y < annoCorr; y++) {
    const n = await leggi("YEARLY", String(y), giorniFa(`${y}-12-31`, oggi) > 20);
    if (n !== null) totale += n;
    else for (let m = 1; m <= 12; m++) totale += await mese(`${y}-${String(m).padStart(2, "0")}`);
  }
  for (let m = 1; m < Number(meseCorr.slice(5)); m++) totale += await mese(`${annoCorr}-${String(m).padStart(2, "0")}`);
  totale += await somma(giorniMese(meseCorr, ieri));
  const fine = spostaGiorni(oggi, -1);
  const giorni = await Promise.all(ultimiGiorni(fine, GIORNI_GRAFICO).map(async (d) => ({ data: d, n: await giorno(d) })));
  return { totale, ultimi7: giorni.slice(-7).reduce((a, g) => a + g.n, 0), giorni };
}

// ---------------------------------------------------- Google Play
async function googleToken() {
  let sa: { private_key: string; client_email: string };
  try {
    sa = JSON.parse(String(Deno.env.get("GOOGLE_SERVICE_ACCOUNT")));
  } catch (_) {
    throw new Error("GOOGLE_SERVICE_ACCOUNT non è il contenuto del file JSON");
  }
  const key = await importPKCS8(pemPkcs8(String(sa.private_key)), "RS256");
  const jwt = await new SignJWT({ scope: "https://www.googleapis.com/auth/devstorage.read_only" })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(sa.client_email).setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt().setExpirationTime("1h").sign(key);
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }),
  });
  const j = await r.json();
  if (!r.ok) throw new Error("Google: " + (j.error_description || j.error || r.status));
  return String(j.access_token);
}

class AccessoNegato extends Error {
  constructor() {
    super("Google non ha ancora dato l'accesso ai report: dopo l'invito in Play Console possono servire fino a 48 ore");
  }
}

// Righe giornaliere di un report mensile "installs ... overview"
async function playMese(token: string, bucket: string, nome: string, colonne = ["Daily User Installs", "Daily Device Installs", "Install events"]): Promise<Giorno[]> {
  const url = `https://storage.googleapis.com/storage/v1/b/${bucket}/o/${encodeURIComponent(nome)}?alt=media`;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
  if (res.status === 404) { await res.body?.cancel(); return []; }
  if (res.status === 403) { await res.body?.cancel(); throw new AccessoNegato(); }
  if (!res.ok) throw new Error(`Google Play ${res.status}: ${(await res.text()).slice(0, 160)}`);
  const b = new Uint8Array(await res.arrayBuffer());
  const testo = new TextDecoder(b[0] === 0xff && b[1] === 0xfe ? "utf-16le" : "utf-8").decode(b);
  const righe = testo.split(/\r?\n/).filter((r) => r.trim());
  const h = (righe.shift() ?? "").split(",").map((x) => x.replace(/"/g, "").trim());
  const i = colonne.map((c) => h.indexOf(c)).find((x) => x >= 0) ?? -1;
  if (i < 0) return [];
  const iD = h.indexOf("Date");
  return righe.map((r) => {
    const c = r.split(",").map((x) => x.replace(/"/g, "").trim());
    return { data: c[iD], n: Number(c[i]) || 0 };
  });
}

async function statAndroid(db: SupabaseClient, oggi: string) {
  const bucket = String(Deno.env.get("GOOGLE_PLAY_BUCKET")).replace(/^gs:\/\//, "").replace(/\/.*$/, "");
  const token = await googleToken();
  // I report sono uno per mese: li leggiamo dal primo mese possibile a oggi
  const file: string[] = [];
  for (let d = `${ANNO_INIZIO}-01-01`; d.slice(0, 7) <= oggi.slice(0, 7); d = spostaGiorni(d.slice(0, 7) + "-01", 32)) {
    file.push(`stats/installs/installs_${PLAY_PACKAGE}_${d.slice(0, 7).replace("-", "")}_overview.csv`);
  }
  const meseCorr = oggi.slice(0, 7).replace("-", "");
  let totale = 0;
  const recenti: Giorno[] = [];
  let letti = 0, negati = 0;
  for (const nome of file) {
    const ym = (nome.match(/_(\d{6})_overview/) ?? [])[1] ?? "";
    const passato = ym < meseCorr && giorniFa(`${ym.slice(0, 4)}-${ym.slice(4)}-28`, oggi) > 10;
    const vecchio = giorniFa(`${ym.slice(0, 4)}-${ym.slice(4)}-01`, oggi) > 62;
    if (passato && vecchio) {
      const c = await cacheLeggi(db, "android", ym);
      if (c !== undefined) { totale += Number(c); letti++; continue; }
    }
    let righe: Giorno[];
    try {
      righe = await playMese(token, bucket, nome);
    } catch (e) {
      // senza il permesso di elencare i file, Google risponde 403 anche per
      // i mesi in cui il report non esiste (per esempio prima del lancio)
      if (e instanceof AccessoNegato) { negati++; continue; }
      throw e;
    }
    letti++;
    const n = righe.reduce((a, r) => a + r.n, 0);
    totale += n;
    if (passato) await cacheScrivi(db, "android", ym, n);
    if (!vecchio) recenti.push(...righe);
  }
  if (!letti && negati) throw new AccessoNegato();
  const perGiorno = new Map(recenti.map((r) => [r.data, r.n]));
  const fine = spostaGiorni(oggi, -1);
  const giorni = ultimiGiorni(fine, GIORNI_GRAFICO).map((d) => ({ data: d, n: perGiorno.get(d) ?? 0 }));
  const ultimo = recenti.map((r) => r.data).sort().pop() ?? null;

  // Arresti anomali e ANR (blocchi "l'app non risponde") degli ultimi due mesi
  let arresti = null;
  try {
    const mesi = [spostaGiorni(oggi.slice(0, 7) + "-01", -1).slice(0, 7), oggi.slice(0, 7)].map((m) => m.replace("-", ""));
    const crash: Giorno[] = [], anr: Giorno[] = [];
    for (const ym of mesi) {
      const nome = `stats/crashes/crashes_${PLAY_PACKAGE}_${ym}_overview.csv`;
      crash.push(...await playMese(token, bucket, nome, ["Daily Crashes"]));
      anr.push(...await playMese(token, bucket, nome, ["Daily ANRs"]));
    }
    const somma = (l: Giorno[], g: number) => l.filter((r) => giorniFa(r.data, oggi) <= g && giorniFa(r.data, oggi) > 0)
      .reduce((a, r) => a + r.n, 0);
    arresti = { ultimi7: somma(crash, 7), ultimi30: somma(crash, 30), anr7: somma(anr, 7) };
  } catch (e) {
    console.error("arresti anomali:", e);
  }
  return { totale, ultimi7: giorni.slice(-7).reduce((a, g) => a + g.n, 0), giorni, ultimo_dato: ultimo, arresti };
}

async function sezione<T extends object>(attiva: boolean, fn: () => Promise<T>) {
  if (!attiva) return { collegato: false };
  try {
    return { collegato: true, ...(await fn()) };
  } catch (e) {
    console.error("statistiche:", e);
    let msg = String((e as Error)?.message ?? e);
    if (/pkcs|PKCS|chiave vuota/.test(msg)) msg = "la chiave segreta non è valida: incolla di nuovo tutto il contenuto del file";
    else if (/^App Store 401/.test(msg)) msg = "Apple rifiuta la chiave: controlla APPLE_KEY_ID e APPLE_ISSUER_ID";
    else if (/^App Store 403/.test(msg)) msg = "la chiave Apple non ha l'accesso Finanza/Vendite";
    return { collegato: true, errore: msg.slice(0, 220) };
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const db = createClient(supabaseUrl, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const body = await req.json().catch(() => ({}));
    const azione = String(body?.azione ?? "");

    // -------------------------------------------- programma automatico
    if (azione === "pubblica_scadute") {
      const secret = req.headers.get("x-import-secret") ?? "";
      const { data: ok } = await db.rpc("verifica_segreto_import", { segreto: secret });
      if (ok !== true) return json({ error: "Non autorizzato" }, 403);
      const limite = new Date(Date.now() - ORE_REVISIONE * 3600 * 1000).toISOString();
      const { data: scadute } = await db.from("modifiche_attivita").select("*")
        .eq("stato", "in_revisione").lt("created_at", limite);
      let pubblicate = 0;
      for (const e of scadute ?? []) {
        // Pubblica solo se chi l'ha inviata gestisce ancora l'attività.
        const { data: g } = await db.from("gestioni_attivita").select("id")
          .eq("entity_type", e.entity_type).eq("entity_id", e.entity_id)
          .eq("user_id", e.user_id).eq("stato", "approvata").maybeSingle();
        if (!g) {
          await db.from("modifiche_attivita").update({ stato: "rifiutata", motivo: "Gestione non più attiva", deciso_at: new Date().toISOString() }).eq("id", e.id);
          continue;
        }
        try {
          await applyEdit(db, supabaseUrl, serviceKey, e, "pubblicata_auto");
          pubblicate++;
        } catch (err) {
          console.error("pubblica_scadute", e.id, err);
        }
      }
      // Eventi proposti dai titolari, scaduti i 3 giorni.
      let eventi = 0;
      const { data: evScaduti } = await db.from("eventi_proposte").select("*")
        .eq("stato", "in_revisione").lt("created_at", limite);
      for (const ev of evScaduti ?? []) {
        const { data: g } = await db.from("gestioni_attivita").select("id")
          .eq("entity_type", ev.entity_type).eq("entity_id", ev.entity_id)
          .eq("user_id", ev.user_id).eq("stato", "approvata").maybeSingle();
        if (!g || new Date(ev.data_fine) < new Date()) {
          await db.from("eventi_proposte").update({
            stato: "rifiutata", deciso_at: new Date().toISOString(),
            motivo: !g ? "Gestione non più attiva" : "Evento già concluso",
          }).eq("id", ev.id);
          continue;
        }
        try {
          await applyEvent(db, supabaseUrl, serviceKey, ev, "pubblicata_auto");
          eventi++;
        } catch (err) {
          console.error("pubblica_scadute evento", ev.id, err);
        }
      }
      return json({ pubblicate, eventi });
    }

    // -------------------------------------------- utente collegato
    const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: { user } } = await db.auth.getUser(token);
    if (!user) return json({ error: "Accedi con il tuo account" }, 401);
    const { data: me } = await db.from("utenti").select("ruolo, email").eq("id", user.id).maybeSingle();
    const isAdmin = me?.ruolo === "admin";

    if (azione === "richiedi") {
      const table = String(body.entity_type);
      const id = String(body.entity_id);
      const ent = await loadEntity(db, table, id);
      const nome = s(body.nome, 120);
      const telefono = s(body.telefono, 30);
      const messaggio = s(body.messaggio, 2000);
      if (nome.length < 3) throw new HttpError(400, "Inserisci nome e cognome");
      if (!/^[+0-9 ()./-]{6,30}$/.test(telefono)) throw new HttpError(400, "Numero di telefono non valido");
      if (messaggio.length < 50) throw new HttpError(400, "Il messaggio deve avere almeno 50 caratteri");
      const { data: taken } = await db.from("gestioni_attivita").select("user_id")
        .eq("entity_type", table).eq("entity_id", id).eq("stato", "approvata").maybeSingle();
      if (taken) {
        throw new HttpError(409, taken.user_id === user.id ? "Gestisci già questa attività" : "Questa attività ha già un gestore");
      }
      const row = {
        entity_type: table, entity_id: id, entity_nome: String(ent.nome ?? ""),
        user_id: user.id, nome, telefono, email: String(me?.email ?? user.email ?? ""), messaggio,
      };
      const { error } = await db.from("gestioni_attivita").insert(row);
      if (error) {
        if (error.code === "23505") throw new HttpError(409, "Hai già una richiesta in attesa per questa attività");
        throw error;
      }
      // Avviso agli admin (info@visitgubbio.eu) e conferma a chi ha fatto
      // la richiesta, con il riepilogo dei dati inviati.
      await mailAdmin(db, row as unknown as Record<string, string>);
      await mailUtente(db, user.id, row.email, "ricevuta", row.entity_nome, null,
        `<br><br><strong>${esc(row.nome)}</strong> · ${esc(row.telefono)}<br>${esc(row.messaggio).replaceAll("\n", "<br>")}`);
      return json({ ok: true });
    }

    if (azione === "proponi") {
      const table = String(body.entity_type);
      const id = String(body.entity_id);
      const ent = await loadEntity(db, table, id);
      const { data: g } = await db.from("gestioni_attivita").select("id")
        .eq("entity_type", table).eq("entity_id", id).eq("user_id", user.id)
        .eq("stato", "approvata").maybeSingle();
      if (!g) throw new HttpError(403, "Non gestisci questa attività");
      const raw = (body.dati ?? {}) as Record<string, unknown>;
      const dati = cleanDati(Object.fromEntries(Object.entries(raw).filter(([k]) => CAMPI.includes(k))), supabaseUrl);
      if (Object.keys(dati).length === 0) throw new HttpError(400, "Nessuna modifica");
      const precedenti = Object.fromEntries(Object.keys(dati).map((k) => [k, ent[k] ?? null]));
      // Una nuova proposta sostituisce quella ancora in revisione.
      await db.from("modifiche_attivita").delete()
        .eq("entity_type", table).eq("entity_id", id).eq("stato", "in_revisione");
      const { error } = await db.from("modifiche_attivita").insert({
        entity_type: table, entity_id: id, entity_nome: String(ent.nome ?? ""),
        user_id: user.id, dati, precedenti,
      });
      if (error) throw error;
      try {
        await mailAdminModifica(db, String(ent.nome ?? ""), String(me?.email ?? user.email ?? ""), dati);
      } catch (e) { console.error("mail modifica", e); }
      return json({ ok: true });
    }

    if (azione === "proponi_evento") {
      const table = String(body.entity_type);
      const id = String(body.entity_id);
      const ent = await loadEntity(db, table, id);
      const { data: g } = await db.from("gestioni_attivita").select("id")
        .eq("entity_type", table).eq("entity_id", id).eq("user_id", user.id)
        .eq("stato", "approvata").maybeSingle();
      if (!g) throw new HttpError(403, "Non gestisci questa attività");
      const titolo = s(body.titolo, 140);
      const descrizione = s(body.descrizione, 4000);
      const luogo = s(body.luogo, 200) || String(ent.nome ?? "");
      if (titolo.length < 3) throw new HttpError(400, "Il titolo è troppo corto");
      if (descrizione.length < 20) throw new HttpError(400, "La descrizione è troppo corta");
      const inizio = new Date(String(body.data_inizio));
      const fine = new Date(String(body.data_fine));
      if (isNaN(inizio.getTime()) || isNaN(fine.getTime())) throw new HttpError(400, "Date non valide");
      if (fine <= inizio) throw new HttpError(400, "La fine deve essere dopo l'inizio");
      if (fine < new Date()) throw new HttpError(400, "L'evento è già concluso");
      if (fine.getTime() - inizio.getTime() > 120 * 86400000) throw new HttpError(400, "L'evento può durare al massimo 120 giorni");
      const img = body.image_url;
      if (typeof img !== "string" || !img.startsWith(`${supabaseUrl}/storage/v1/object/public/immagini/`)) {
        throw new HttpError(400, "Aggiungi una foto dell'evento");
      }
      const num = (v: unknown) => (typeof v === "number" && isFinite(v) ? v : null);
      // Al massimo 5 eventi in revisione per attività.
      const { count } = await db.from("eventi_proposte").select("id", { count: "exact", head: true })
        .eq("entity_type", table).eq("entity_id", id).eq("stato", "in_revisione");
      if ((count ?? 0) >= 5) throw new HttpError(429, "Hai già 5 eventi in attesa di approvazione");
      const row = {
        entity_type: table, entity_id: id, entity_nome: String(ent.nome ?? ""), user_id: user.id,
        titolo, descrizione, luogo,
        latitudine: num(body.latitudine) ?? num(ent.latitudine), longitudine: num(body.longitudine) ?? num(ent.longitudine),
        data_inizio: inizio.toISOString(), data_fine: fine.toISOString(), image_url: img,
      };
      const { error } = await db.from("eventi_proposte").insert(row);
      if (error) throw error;
      try { await mailAdminEvento(db, row); } catch (e) { console.error("mail evento", e); }
      return json({ ok: true });
    }

    // -------------------------------------------- admin
    if (!isAdmin) return json({ error: "Solo gli amministratori" }, 403);
    const now = new Date().toISOString();

    if (azione === "statistiche") {
      const oggi = giornoRoma(new Date());
      const env = (k: string) => !!Deno.env.get(k);
      const [utenti, ios, android] = await Promise.all([
        sezione(true, () => statUtenti(db, oggi)),
        sezione(["APPLE_ISSUER_ID", "APPLE_KEY_ID", "APPLE_PRIVATE_KEY", "APPLE_VENDOR_NUMBER"].every(env),
          () => statApple(db, oggi)),
        sezione(["GOOGLE_SERVICE_ACCOUNT", "GOOGLE_PLAY_BUCKET"].every(env), () => statAndroid(db, oggi)),
      ]);
      return json({ oggi, aggiornato: new Date().toISOString(), utenti, ios, android });
    }

    if (azione === "anteprima_invito") {
      const lista = (Array.isArray(body.nomi) ? body.nomi : [body.nome])
        .map((x: unknown) => String(x ?? "").trim().slice(0, 120)).filter(Boolean).slice(0, 20);
      const m = mailInvito(lista.length ? lista : ["La vostra struttura"], body.promemoria === true);
      return json({ from: FROM_INFO, subject: m.subject, html: m.html });
    }

    if (azione === "invita") {
      const ids = (Array.isArray(body.ids) ? body.ids : []).map(String).slice(0, INVITI_PER_CHIAMATA);
      if (!ids.length) throw new HttpError(400, "Nessuna struttura scelta");
      const key = Deno.env.get("RESEND_API_KEY");
      if (!key) throw new HttpError(500, "Email non configurate (RESEND_API_KEY)");
      // Quante ne sono già partite oggi (ora italiana)?
      const adesso = new Date();
      const roma = new Date(adesso.toLocaleString("en-US", { timeZone: "Europe/Rome" }));
      const scarto = roma.getTime() - adesso.getTime(); // fuso di Roma rispetto al server
      roma.setHours(0, 0, 0, 0);
      const inizio = new Date(roma.getTime() - scarto).toISOString(); // mezzanotte italiana
      // Gli inviti si contano per email (un titolare con più strutture riceve una sola email)
      const { data: oggiRighe } = await db.from("inviti_strutture").select("email")
        .gte("ultima_inviata_at", inizio);
      const giaOggi = new Set((oggiRighe ?? []).map((r) => String(r.email).toLowerCase())).size;
      const restano = Math.max(0, LIMITE_INVITI_GIORNO - giaOggi);
      if (restano === 0) return json({ inviate: 0, limite_raggiunto: true, oggi: giaOggi, limite: LIMITE_INVITI_GIORNO });
      const { data: scelte, error } = await db.from("inviti_strutture").select("email").in("id", ids);
      if (error) throw error;
      const indirizzi = [...new Set((scelte ?? []).map((r) => String(r.email).trim().toLowerCase()))]
        .filter((e) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e));
      if (!indirizzi.length) return json({ inviate: 0, oggi: giaOggi, limite: LIMITE_INVITI_GIORNO });
      // Tutte le strutture con quegli indirizzi (anche quelle non selezionate)
      const { data: tutte, error: e2 } = await db.from("inviti_strutture").select("*").in("email", indirizzi);
      if (e2) throw e2;
      const gruppi = new Map<string, Array<Record<string, any>>>();
      for (const r of tutte ?? []) {
        const k = String(r.email).trim().toLowerCase();
        if (!gruppi.has(k)) gruppi.set(k, []);
        gruppi.get(k)!.push(r);
      }
      const daInviare: Array<{ email: string; righe: Array<Record<string, any>> }> = [];
      for (const k of indirizzi) {
        const g = gruppi.get(k) ?? [];
        // se una delle strutture ha detto NO o ha già risposto, quell'indirizzo non si scrive più
        if (g.some((r) => r.stato === "non_contattare" || r.stato === "risposto")) continue;
        const righe = g.filter((r) => ["da_inviare", "inviata"].includes(r.stato))
          .sort((x, y) => String(x.nome).localeCompare(String(y.nome), "it"));
        if (righe.length) daInviare.push({ email: k, righe });
      }
      const lotto = daInviare.slice(0, restano);
      if (!lotto.length) return json({ inviate: 0, oggi: giaOggi, limite: LIMITE_INVITI_GIORNO });
      const emails = lotto.map((g) => {
        const m = mailInvito(g.righe.map((r) => String(r.nome)), g.righe.some((r) => (r.invii ?? 0) > 0));
        return {
          from: FROM_INFO, to: [g.email], subject: m.subject, html: m.html,
          headers: { "List-Unsubscribe": "<mailto:info@visitgubbio.eu?subject=NO>" },
        };
      });
      const res = await fetch("https://api.resend.com/emails/batch", {
        method: "POST",
        headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
        body: JSON.stringify(emails),
      });
      if (!res.ok) {
        const t = await res.text();
        console.error("Resend batch:", res.status, t);
        throw new HttpError(502, res.status === 429 ? "Troppe email: riprova tra un minuto" : "Invio non riuscito: " + t.slice(0, 200));
      }
      let strutture = 0;
      for (const g of lotto) {
        for (const r of g.righe) {
          strutture++;
          await db.from("inviti_strutture").update({
            stato: "inviata", invii: (r.invii ?? 0) + 1, ultima_inviata_at: now,
            prima_inviata_at: r.prima_inviata_at ?? now,
          }).eq("id", r.id);
        }
      }
      return json({
        inviate: lotto.length, strutture, oggi: giaOggi + lotto.length, limite: LIMITE_INVITI_GIORNO,
        limite_raggiunto: giaOggi + lotto.length >= LIMITE_INVITI_GIORNO && daInviare.length > lotto.length,
      });
    }

    if (azione === "benvenuto") {
      const table = String(body.entity_type);
      const id = String(body.entity_id);
      const ent = await loadEntity(db, table, id);
      const email = s(body.email, 200).toLowerCase();
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new HttpError(400, "Email non valida");
      const titolare = s(body.titolare, 120);
      // Una sola email per attività e indirizzo.
      const { data: gia } = await db.from("benvenuti_attivita").select("id")
        .eq("entity_type", table).eq("entity_id", id).eq("email", email).maybeSingle();
      if (gia) return json({ ok: true, inviata: false, motivo: "già inviata" });
      const nome = String(ent.nome ?? "");
      const m = mailBenvenuto(nome, titolare, table, ent.tipo);
      const ok = await sendMail([email], m.subject, m.html, FROM_INFO);
      if (!ok) throw new HttpError(502, "Email non inviata, riprova più tardi");
      await db.from("benvenuti_attivita").insert({
        entity_type: table, entity_id: id, entity_nome: nome, email, titolare: titolare || null, inviata_da: user.id,
      });
      return json({ ok: true, inviata: true });
    }

    if (azione === "decidi_richiesta") {
      const { data: r } = await db.from("gestioni_attivita").select("*").eq("id", body.id).maybeSingle();
      if (!r || r.stato !== "in_attesa") throw new HttpError(404, "Richiesta non trovata o già decisa");
      const approva = body.approva === true;
      const motivo = s(body.motivo, 500) || null;
      const { error } = await db.from("gestioni_attivita")
        .update({ stato: approva ? "approvata" : "rifiutata", motivo, deciso_at: now }).eq("id", r.id);
      if (error) {
        if (error.code === "23505") throw new HttpError(409, "Questa attività ha già un gestore approvato");
        throw error;
      }
      await mailUtente(db, r.user_id, r.email, approva ? "approvata" : "rifiutata", r.entity_nome ?? "", motivo);
      return json({ ok: true });
    }

    if (azione === "revoca") {
      const { error } = await db.from("gestioni_attivita")
        .update({ stato: "revocata", deciso_at: now }).eq("id", body.id).eq("stato", "approvata");
      if (error) throw error;
      return json({ ok: true });
    }

    if (azione === "decidi_modifica") {
      const { data: e } = await db.from("modifiche_attivita").select("*").eq("id", body.id).maybeSingle();
      if (!e || e.stato !== "in_revisione") throw new HttpError(404, "Modifica non trovata o già decisa");
      if (body.approva === true) {
        await applyEdit(db, supabaseUrl, serviceKey, e, "approvata");
      } else {
        const motivo = s(body.motivo, 500) || null;
        await db.from("modifiche_attivita").update({ stato: "rifiutata", motivo, deciso_at: now }).eq("id", e.id);
        const { data: u } = await db.from("utenti").select("email").eq("id", e.user_id).maybeSingle();
        if (u?.email) await mailUtente(db, e.user_id, u.email, "modifica_no", e.entity_nome ?? "", motivo);
      }
      return json({ ok: true });
    }

    if (azione === "decidi_evento") {
      const { data: ev } = await db.from("eventi_proposte").select("*").eq("id", body.id).maybeSingle();
      if (!ev || ev.stato !== "in_revisione") throw new HttpError(404, "Evento non trovato o già deciso");
      if (body.approva === true) {
        await applyEvent(db, supabaseUrl, serviceKey, ev, "approvata");
      } else {
        const motivo = s(body.motivo, 500) || null;
        await db.from("eventi_proposte").update({ stato: "rifiutata", motivo, deciso_at: now }).eq("id", ev.id);
        const { data: u } = await db.from("utenti").select("email").eq("id", ev.user_id).maybeSingle();
        if (u?.email) await mailUtente(db, ev.user_id, u.email, "evento_no", ev.titolo ?? "", motivo);
      }
      return json({ ok: true });
    }

    return json({ error: "Azione sconosciuta" }, 400);
  } catch (e) {
    if (e instanceof HttpError) return json({ error: e.message }, e.status);
    console.error("gestione-attivita:", e);
    return json({ error: String((e as Error)?.message ?? e) }, 500);
  }
});
