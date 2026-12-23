import {
  ALERTS,
  EDITION,
  GENERATED_AT,
  CHANGELOG,
  COLLECTIONS,
  DISPATCHES,
  GLOSSARY,
  METHODS,
  PROMPTS,
  READING,
  ROUTES,
  TAGS,
  allSites,
  briefById,
  catalogCards,
  collectionById,
  siteById,
  slug,
  surveyById,
  toCard
} from "./store.mjs";

export function searchSites(params) {
  const q = (params.get("q") ?? "").trim().toLowerCase();
  const kind = params.get("kind");
  const status = params.get("status");
  const state = params.get("state");
  const tag = params.get("tag");
  const tagged = tag ? new Set(TAGS.find((item) => item.id === tag)?.siteIds ?? []) : null;
  return catalogCards().filter((site) => {
    if (kind && site.kind !== kind) return false;
    if (status && site.status !== status) return false;
    if (state && site.state !== state) return false;
    if (tagged && !tagged.has(site.id)) return false;
    if (!q) return true;
    const hay = `${site.name} ${site.city} ${site.state} ${site.kind} ${site.status}`.toLowerCase();
    return hay.includes(q);
  });
}

export function regions() {
  const groups = new Map();
  for (const site of catalogCards()) {
    const list = groups.get(site.state) ?? [];
    list.push(site);
    groups.set(site.state, list);
  }
  return [...groups.entries()].map(([state, sites]) => ({
    state,
    count: sites.length,
    cities: [...new Set(sites.map((site) => site.city))],
    sites
  }));
}

export function regionByState(state) {
  return regions().find((item) => item.state.toLowerCase() === String(state).toLowerCase()) ?? null;
}

export function kinds() {
  const groups = new Map();
  for (const site of catalogCards()) {
    const list = groups.get(site.kind) ?? [];
    list.push(site.id);
    groups.set(site.kind, list);
  }
  return [...groups.entries()].map(([kind, ids]) => ({
    kind,
    slug: slug(kind),
    count: ids.length,
    siteIds: ids,
    sites: ids.map((id) => toCard(siteById(id)))
  }));
}

export function kindByName(kind) {
  const needle = slug(kind);
  return kinds().find((item) => item.slug === needle || item.kind.toLowerCase() === String(kind).toLowerCase()) ?? null;
}

export function timeline(params) {
  const from = Number(params.get("from") ?? 0);
  const to = Number(params.get("to") ?? 9999);
  const siteId = params.get("siteId");
  const events = [];
  for (const site of allSites()) {
    if (siteId && site.id !== siteId) continue;
    for (const event of site.events ?? []) {
      if (event.year >= from && event.year <= to) {
        events.push({
          siteId: site.id,
          siteName: site.name,
          year: event.year,
          title: event.title,
          detail: event.detail
        });
      }
    }
  }
  return events.sort((a, b) => a.year - b.year || a.siteName.localeCompare(b.siteName));
}

export function timelineYear(year) {
  return timeline(new URLSearchParams({ from: String(year), to: String(year) }));
}

export function featured() {
  return [
    { siteId: "central", reason: "Restored hall with a long empty chapter", weight: 5 },
    { siteId: "randall", reason: "Aerial pairs make the demolished X readable", weight: 4 },
    { siteId: "packard", reason: "Partial factory edge with a long industrial span", weight: 4 },
    { siteId: "kings", reason: "Cinema reuse with a clear street record", weight: 3 },
    { siteId: "domino", reason: "Waterfront industry rewritten as a campus", weight: 3 }
  ].map((item) => ({ ...item, site: toCard(siteById(item.siteId)) }));
}

export function briefing(date = new Date()) {
  const sites = allSites();
  const index = dayNumber(date) % sites.length;
  const site = sites[index];
  const dispatch = DISPATCHES.find((item) => item.siteId === site.id) ?? DISPATCHES[0];
  const brief = briefById(site.id);
  return {
    date: date.toISOString().slice(0, 10),
    site: toCard(site),
    prompt: dispatch.body,
    dispatchId: dispatch.id,
    headline: `Today in the archive: ${site.name}`,
    focus: brief?.focus ?? dispatch.dek,
    caution: brief?.caution ?? ""
  };
}

export function stats() {
  const sites = allSites();
  const events = sites.reduce((sum, site) => sum + (site.events?.length ?? 0), 0);
  const photos = sites.reduce((sum, site) => sum + (site.photos?.length ?? 0) + (site.aerial?.length ?? 0) + (site.satellite?.length ?? 0), 0);
  const byStatus = {};
  const byKind = {};
  const byState = {};
  for (const site of sites) {
    byStatus[site.status] = (byStatus[site.status] ?? 0) + 1;
    byKind[site.kind] = (byKind[site.kind] ?? 0) + 1;
    byState[site.state] = (byState[site.state] ?? 0) + 1;
  }
  return {
    sites: sites.length,
    events,
    photos,
    dispatches: DISPATCHES.length,
    collections: COLLECTIONS.length,
    oldestOpening: Math.min(...sites.map((site) => site.opened)),
    latestClosure: Math.max(...sites.map((site) => site.closed)),
    byStatus,
    byKind,
    byState
  };
}

export function sources() {
  return allSites().map((site) => ({
    siteId: site.id,
    name: site.name,
    sources: site.sources ?? [],
    reading: READING.filter((item) => item.siteId === site.id)
  }));
}

export function compare(leftId, rightId) {
  const left = siteById(leftId);
  const right = siteById(rightId);
  if (!left || !right) return null;
  return {
    left: toCard(left),
    right: toCard(right),
    sharedKind: left.kind === right.kind,
    sharedState: left.state === right.state,
    yearGap: Math.abs(left.closed - right.closed),
    spanDelta: Math.abs((left.closed - left.opened) - (right.closed - right.opened)),
    km: haversine(left.latitude, left.longitude, right.latitude, right.longitude),
    notes: [
      left.kind === right.kind ? "Both records share a building type." : "The building types differ.",
      left.status === right.status ? "Present status matches." : `Status differs: ${left.status} vs ${right.status}.`,
      `Closures are ${Math.abs(left.closed - right.closed)} years apart.`
    ]
  };
}

export function nearby(lat, lon, limit = 5) {
  return catalogCards()
    .map((site) => ({ ...site, km: haversine(lat, lon, site.latitude, site.longitude) }))
    .sort((a, b) => a.km - b.km)
    .slice(0, limit);
}

export function nearbySite(id, limit = 4) {
  const site = siteById(id);
  if (!site) return null;
  return nearby(site.latitude, site.longitude, limit + 1).filter((item) => item.id !== id).slice(0, limit);
}

export function layers(id) {
  const site = siteById(id);
  if (!site) return null;
  return {
    siteId: site.id,
    street: (site.photos ?? []).map(photoCard),
    aerial: (site.aerial ?? []).map(photoCard),
    satellite: (site.satellite ?? []).map(photoCard),
    counts: {
      street: site.photos?.length ?? 0,
      aerial: site.aerial?.length ?? 0,
      satellite: site.satellite?.length ?? 0
    }
  };
}

export function related(id) {
  const site = siteById(id);
  if (!site) return null;
  return {
    site: toCard(site),
    brief: briefById(id),
    survey: surveyById(id),
    dispatches: DISPATCHES.filter((item) => item.siteId === id),
    peers: catalogCards().filter((item) => item.id !== id && (item.kind === site.kind || item.state === site.state)).slice(0, 4),
    nearby: nearbySite(id, 3),
    tags: TAGS.filter((item) => item.siteIds.includes(id)).map((item) => item.label)
  };
}

export function eventsFor(id) {
  const site = siteById(id);
  if (!site) return null;
  return {
    siteId: id,
    items: (site.events ?? []).map((event) => ({ ...event, siteId: id, siteName: site.name }))
  };
}

export function sourcesFor(id) {
  const site = siteById(id);
  if (!site) return null;
  return {
    siteId: id,
    name: site.name,
    sources: site.sources ?? [],
    reading: READING.filter((item) => item.siteId === id)
  };
}

export function briefFor(id) {
  const site = siteById(id);
  const brief = briefById(id);
  if (!site || !brief) return null;
  return { ...brief, site: toCard(site), survey: surveyById(id) };
}

export function collectionDetail(id) {
  const collection = collectionById(id);
  if (!collection) return null;
  return {
    ...collection,
    sites: collection.siteIds.map((siteId) => toCard(siteById(siteId))).filter(Boolean)
  };
}

export function tagDetail(id) {
  const tag = TAGS.find((item) => item.id === id || slug(item.label) === slug(id));
  if (!tag) return null;
  return { ...tag, sites: tag.siteIds.map((siteId) => toCard(siteById(siteId))) };
}

export function glossaryTerm(term) {
  const needle = slug(term);
  return GLOSSARY.find((item) => slug(item.term) === needle) ?? null;
}

export function facets() {
  return {
    kinds: kinds().map(({ kind, count }) => ({ kind, count })),
    statuses: countBy("status"),
    states: countBy("state"),
    decades: decadeFacets(),
    tags: TAGS.map((item) => ({ id: item.id, label: item.label, count: item.siteIds.length }))
  };
}

export function randomSite(seed) {
  const sites = catalogCards();
  const index = seed != null && Number.isSafeInteger(Number(seed)) ? Math.abs(Number(seed)) % sites.length : dayNumber(new Date()) % sites.length;
  return { site: sites[index], brief: briefById(sites[index].id) };
}

export function graph() {
  const nodes = catalogCards().map((site) => ({ id: site.id, name: site.name, kind: site.kind, state: site.state }));
  const edges = [];
  for (const left of allSites()) {
    for (const right of allSites()) {
      if (left.id >= right.id) continue;
      if (left.kind === right.kind || left.state === right.state) {
        edges.push({
          from: left.id,
          to: right.id,
          reason: left.state === right.state ? "same region" : "same kind"
        });
      }
    }
  }
  return { nodes, edges };
}

export function digest(date = new Date()) {
  const today = briefing(date);
  return {
    date: today.date,
    briefing: today,
    featured: featured().slice(0, 3),
    alerts: ALERTS,
    prompt: PROMPTS[dayNumber(date) % PROMPTS.length],
    method: METHODS[dayNumber(date) % METHODS.length],
    random: randomSite(dayNumber(date)).site
  };
}

export function manifest() {
  return {
    edition: EDITION,
    generatedAt: GENERATED_AT,
    counts: stats(),
    changelog: CHANGELOG[0],
    routes: [
      "health", "status", "manifest", "snapshot", "catalog", "sites", "search", "facets",
      "featured", "random", "briefing", "digest", "dispatches", "glossary", "routes",
      "timeline", "regions", "kinds", "stats", "sources", "checklist", "quiz", "compare",
      "nearby", "layers", "collections", "alerts", "methods", "changelog", "prompts",
      "tags", "reading", "graph", "validate", "itinerary"
    ]
  };
}

export function itinerary(siteIds) {
  const ids = [...new Set((siteIds ?? []).filter((id) => siteById(id)))];
  if (ids.length < 2) return null;
  const remaining = ids.slice(1);
  const ordered = [ids[0]];
  while (remaining.length) {
    const last = siteById(ordered[ordered.length - 1]);
    remaining.sort((a, b) => {
      const left = siteById(a);
      const right = siteById(b);
      return haversine(last.latitude, last.longitude, left.latitude, left.longitude)
        - haversine(last.latitude, last.longitude, right.latitude, right.longitude);
    });
    ordered.push(remaining.shift());
  }
  const stops = ordered.map((id, index) => {
    const site = siteById(id);
    const previous = index === 0 ? null : siteById(ordered[index - 1]);
    return {
      siteId: id,
      name: site.name,
      city: site.city,
      prompt: briefById(id)?.focus ?? `Read ${site.name} as stop ${index + 1}.`,
      kmFromPrevious: previous ? haversine(previous.latitude, previous.longitude, site.latitude, site.longitude) : 0
    };
  });
  return {
    siteIds: ordered,
    stops,
    km: Math.round(stops.reduce((sum, stop) => sum + stop.kmFromPrevious, 0) * 10) / 10
  };
}


function countBy(key) {
  const groups = new Map();
  for (const site of catalogCards()) {
    groups.set(site[key], (groups.get(site[key]) ?? 0) + 1);
  }
  return [...groups.entries()].map(([value, count]) => ({ value, count }));
}

function decadeFacets() {
  const groups = new Map();
  for (const site of catalogCards()) {
    const decade = Math.floor(site.closed / 10) * 10;
    groups.set(decade, (groups.get(decade) ?? 0) + 1);
  }
  return [...groups.entries()].sort((a, b) => a[0] - b[0]).map(([decade, count]) => ({ decade, count }));
}

function photoCard(photo) {
  return { file: photo.file, year: photo.year, caption: photo.caption };
}

function dayNumber(date) {
  const start = Date.UTC(date.getUTCFullYear(), 0, 0);
  return Math.floor((Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()) - start) / 86400000);
}

function haversine(lat1, lon1, lat2, lon2) {
  const toRad = (value) => (value * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a = Math.sin(dLat / 2) ** 2 + Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) ** 2;
  return Math.round(6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a)) * 10) / 10;
}
