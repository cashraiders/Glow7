import archive from "../data/archive.json" with { type: "json" };
import orbit from "../data/orbit.json" with { type: "json" };
import desk from "../data/desk.json" with { type: "json" };


const surveys = new Map(orbit.map((item) => [item.id, item]));

export const EDITION = "Desk edition 05";
export const GENERATED_AT = "2026-12-23T10:00:00Z";
export const COLLECTIONS = desk.collections;
export const ALERTS = desk.alerts;
export const BRIEFS = desk.briefs;
export const METHODS = desk.methods;
export const CHANGELOG = desk.changelog;
export const PROMPTS = desk.prompts;
export const TAGS = desk.tags;
export const READING = desk.reading;
export const SURVEYS = desk.surveys;

export function allSites() {
  return archive.map((site) => attachSurvey(site));
}

export function siteById(id) {
  const site = archive.find((item) => item.id === id);
  return site ? attachSurvey(site) : null;
}


export function briefById(id) {
  return BRIEFS.find((item) => item.siteId === id) ?? null;
}

export function surveyById(id) {
  return SURVEYS.find((item) => item.siteId === id) ?? null;
}

export function collectionById(id) {
  return COLLECTIONS.find((item) => item.id === id) ?? null;
}

export function slug(value) {
  return String(value).trim().toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
}

export function catalogCards() {
  return allSites().map(toCard);
}

export function toCard(site) {
  return {
    id: site.id,
    name: site.name,
    city: site.city,
    state: site.state,
    kind: site.kind,
    status: site.status,
    opened: site.opened,
    closed: site.closed,
    span: Math.max(site.closed - site.opened, 0),
    photoCount: (site.photos?.length ?? 0) + (site.aerial?.length ?? 0) + (site.satellite?.length ?? 0),
    eventCount: site.events?.length ?? 0,
    latitude: site.latitude,
    longitude: site.longitude
  };
}

function attachSurvey(site) {
  const survey = surveys.get(site.id);
  return {
    ...site,
    aerial: survey?.aerial ?? [],
    satellite: survey?.photos ?? []
  };
}

export const DISPATCHES = [
  {
    id: "dispatch-central-return",
    siteId: "central",
    title: "The hall is receiving visitors again",
    dek: "Use the restored waiting room as a reference, then compare it with the 2009 photographs.",
    body: "Stand under the arches and look for the same window rhythm that appears in the empty-hall frames. Note which public rooms are open and which remain behind glass. Record one detail that survived the restoration and one that did not.",
    tone: "return",
    published: "2026-11-02"
  },
  {
    id: "dispatch-randall-footprint",
    siteId: "randall",
    title: "Read the X from above",
    dek: "Randall Park is easier to understand from aerial pairs than from the street.",
    body: "Open the 2011 aerial, then the 2025 view. Trace the original X of the mall against the later roofs. Mark where parking rows used to run and where new buildings ignore that grid.",
    tone: "survey",
    published: "2026-10-18"
  },
  {
    id: "dispatch-packard-edge",
    siteId: "packard",
    title: "Walk the remaining Packard edge",
    dek: "Partial factories need a slow perimeter before any interior story.",
    body: "Start at the oldest dated photograph, then move to the latest aerial. Write down which bays still stand, which are open to weather, and which streets now cut through the former plant.",
    tone: "field",
    published: "2026-09-27"
  },
  {
    id: "dispatch-kings-revival",
    siteId: "kings",
    title: "Kings as a working theatre",
    dek: "A restored cinema is still a closed chapter of its first life.",
    body: "Compare the 2015 street view with the current entrance. Note marquee lettering, lobby access and any surviving ticket-era details. Keep the first closure year in the timeline even though the building is busy again.",
    tone: "return",
    published: "2026-09-04"
  },
  {
    id: "dispatch-metrocenter-clearance",
    siteId: "metrocenter",
    title: "Metrocenter after clearance",
    dek: "Demolished malls leave a street pattern that photographs can still prove.",
    body: "Use satellite frames to locate the former ring road. Then check street photographs for leftover signs, pads or transit stops. A cleared site is still an archive record.",
    tone: "survey",
    published: "2026-08-21"
  },
  {
    id: "dispatch-domino-campus",
    siteId: "domino",
    title: "Sugar refinery to waterfront campus",
    dek: "Industrial reuse often keeps the silhouette and replaces the work.",
    body: "Find the refinery massing in the earliest photograph. Compare it with the later campus view. Record which chimney, wall or dock line still organizes the site.",
    tone: "return",
    published: "2026-08-03"
  },
  {
    id: "dispatch-michigan-garage",
    siteId: "michigan",
    title: "A theatre that became a garage",
    dek: "Adaptive reuse can hide the auditorium without erasing the facade.",
    body: "Photograph the street elevation first. Then look for ramps, clearance bars or parking lights that reveal the later use. Keep both identities on the record.",
    tone: "field",
    published: "2026-07-16"
  },
  {
    id: "dispatch-northland-courts",
    siteId: "northland",
    title: "Northland as a partial mall",
    dek: "Partly standing centres need a court-by-court reading.",
    body: "Walk the remaining concourse if it is open, or study the photo set if it is not. Separate occupied fragments from sealed wings. Note which anchors are gone.",
    tone: "field",
    published: "2026-06-29"
  },
  {
    id: "dispatch-astrodome-shell",
    siteId: "astrodome",
    title: "The Astrodome shell",
    dek: "A closed stadium can remain intact while its public life has ended.",
    body: "Start with the 1965 opening frame, then the later exterior. Record whether the dome, ramps and parking ring are still legible. Treat the site as closed even if the structure still dominates the block.",
    tone: "survey",
    published: "2026-06-08"
  }
];

export const GLOSSARY = [
  { term: "Anchor", meaning: "A large store or venue that drew visitors through the rest of a mall." },
  { term: "Adaptive reuse", meaning: "A later use that keeps the building while changing its original purpose." },
  { term: "Clearance", meaning: "Demolition that removes most above-ground fabric and leaves pads, roads or soil." },
  { term: "Concourse", meaning: "The main interior street of a mall, station or public hall." },
  { term: "Dead mall", meaning: "A shopping centre that has lost most tenants, traffic or both." },
  { term: "Partial survival", meaning: "A site where some structures remain while others are gone or sealed." },
  { term: "Photo pair", meaning: "Two dated views of the same place used to study change." },
  { term: "Satellite year", meaning: "An orbital image year that can confirm demolition or new roofs." }
];

export const ROUTES = [
  {
    id: "detroit-loop",
    title: "Detroit after-hours loop",
    summary: "Station, theatre and factory in one research day.",
    siteIds: ["central", "michigan", "packard"],
    stops: [
      { siteId: "central", prompt: "Begin in the waiting room and match one arch to a historic photograph." },
      { siteId: "michigan", prompt: "Read the facade, then look for evidence of the later garage use." },
      { siteId: "packard", prompt: "Close with the remaining plant edge and a current aerial." }
    ]
  },
  {
    id: "brooklyn-reuse",
    title: "Brooklyn reuse pair",
    summary: "A theatre and a refinery that both came back in new form.",
    siteIds: ["kings", "domino"],
    stops: [
      { siteId: "kings", prompt: "Compare the restored entrance with the 2015 street frame." },
      { siteId: "domino", prompt: "Trace the industrial silhouette against the waterfront campus." }
    ]
  },
  {
    id: "mall-endings",
    title: "Three mall endings",
    summary: "Demolished, partly standing and fully cleared shopping centres.",
    siteIds: ["randall", "northland", "metrocenter"],
    stops: [
      { siteId: "randall", prompt: "Use aerial pairs to recover the original X." },
      { siteId: "northland", prompt: "Separate remaining courts from missing anchors." },
      { siteId: "metrocenter", prompt: "Find the former ring road after clearance." }
    ]
  }
];

export const CHECKLIST = [
  { id: "arrive", title: "Arrive with a dated frame", detail: "Open one historic photograph before you look at the present site." },
  { id: "edge", title: "Walk or trace the edge", detail: "Note streets, fences and surviving walls before studying decoration." },
  { id: "pair", title: "Make one photo pair", detail: "Match a current view to a known year, even if the angle is imperfect." },
  { id: "status", title: "Name the present status", detail: "Closed, partly standing, demolished or reused." },
  { id: "note", title: "Write one observation", detail: "Keep it factual: what remains, what changed, what is uncertain." }
];

export function quizItems() {
  return allSites().map((site, index) => ({
    id: `quiz-${site.id}`,
    siteId: site.id,
    prompt: `In which year did ${site.name} close for its original use?`,
    choices: uniqueYears(site.closed, index),
    answer: site.closed
  }));
}

function uniqueYears(answer, seed) {
  const pool = [answer, answer - 7, answer + 5, answer - 13];
  const rotated = pool.map((_, i) => pool[(i + seed) % pool.length]);
  return [...new Set(rotated)].slice(0, 4);
}
