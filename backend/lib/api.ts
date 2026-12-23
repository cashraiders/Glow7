import {
  ALERTS, CHANGELOG, CHECKLIST, COLLECTIONS, DISPATCHES, EDITION, GENERATED_AT,
  GLOSSARY, METHODS, PROMPTS, READING, ROUTES, TAGS, catalogCards, quizItems, siteById
} from "./store.mjs";
import {
  briefFor, briefing, collectionDetail, compare, digest, eventsFor, facets, featured, glossaryTerm,
  graph, itinerary, kindByName, kinds, layers, manifest, nearbySite, randomSite, regionByState,
  regions, related, searchSites, sources, sourcesFor, stats, tagDetail, timeline, timelineYear
} from "./query.mjs";
import { snapshotResponse, version, SCHEMA } from "./snapshot.ts";

const response = (body: unknown, status = 200, headers: Record<string,string> = {}) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store", ...headers } });

const error = (status: number, message: string, headers?: Record<string,string>) =>
  response({ error: message }, status, headers);

const items = (items: unknown[]) => ({ items });
const status = { status: "ok", edition: EDITION, generatedAt: GENERATED_AT, ...version };
const listRoutes = new Map<string, () => unknown>([
  ["health", () => status],
  ["status", () => ({ ...status, features: manifest().routes })],
  ["manifest", () => ({ ...manifest(), ...version })],
  ["catalog", () => ({ ...version, edition: EDITION, items: catalogCards() })],
  ["sites", () => items(catalogCards())],
  ["facets", facets], ["featured", () => items(featured())],
  ["dispatches", () => items(DISPATCHES)], ["glossary", () => items(GLOSSARY)],
  ["routes", () => items(ROUTES)], ["regions", () => items(regions())],
  ["kinds", () => items(kinds())], ["stats", stats], ["sources", () => items(sources())],
  ["checklist", () => items(CHECKLIST)], ["quiz", () => items(quizItems().map(({ answer, ...q }) => q))],
  ["collections", () => items(COLLECTIONS.map(({ id }) => collectionDetail(id)))],
  ["alerts", () => items(ALERTS)], ["methods", () => items(METHODS)], ["changelog", () => items(CHANGELOG)],
  ["prompts", () => items(PROMPTS)], ["tags", () => items(TAGS)], ["reading", () => items(READING)],
  ["graph", graph]
]);

const details = new Map<string, (id: string) => unknown>([
  ["sites", siteById], ["dispatches", id => DISPATCHES.find(entry => entry.id === id)],
  ["routes", id => ROUTES.find(entry => entry.id === id)], ["collections", collectionDetail],
  ["tags", tagDetail], ["glossary", glossaryTerm], ["regions", regionByState],
  ["kinds", kindByName], ["timeline", year => /^\d{4}$/.test(year)
    ? { year: Number(year), items: timelineYear(year) } : null]
]);

const sections = new Map<string, (id: string) => unknown>([
  ["related", related], ["layers", layers], ["events", eventsFor],
  ["sources", sourcesFor], ["nearby", id => items(nearbySite(id) ?? [])], ["brief", briefFor]
]);

function detail(path: string) {
  const match = /^([a-z]+)\/([-a-zA-Z0-9]+)(?:\/([a-z]+))?$/.exec(path);
  if (!match) return null;
  const [, resource, id, section] = match;
  if (!section) return details.get(resource)?.(id);
  if (resource === "sites" && siteById(id)) return sections.get(section)?.(id);
}

function get(path: string, url: URL, request: Request) {
  const params = url.searchParams;
  if (url.search.length > 256) return error(400, "Query too long.");
  const accepted: Record<string, string[]> = {
    digest: ["date"], briefing: ["date"], random: ["seed"], timeline: ["from", "to", "siteId"],
    search: ["q", "kind", "status", "state", "tag"], compare: ["left", "right"]
  };
  const names = Object.hasOwn(accepted, path) ? accepted[path] : [];
  for (const [key, value] of params) {
    if (!names.includes(key) || params.getAll(key).length > 1 || value.length > 100)
      return error(400, "Unexpected query parameter.");
  }
  if (path === "snapshot") return snapshotResponse(request);
  if (path === "digest" || path === "briefing") {
    const raw = params.get("date");
    const date = raw === null ? new Date() : new Date(raw);
    if (raw !== null && (!/^\d{4}-\d{2}-\d{2}$/.test(raw) || !Number.isFinite(date.valueOf())
        || date.toISOString().slice(0, 10) !== raw || date.getUTCFullYear() < 1900))
      return error(400, "Use a valid YYYY-MM-DD date from 1900 onwards.");
    return response(path === "digest" ? digest(date) : briefing(date));
  }
  if (path === "search") return response(items(searchSites(params)));
  if (path === "timeline") {
    const from = params.get("from") ?? "0000";
    const to = params.get("to") ?? "9999";
    if (![from,to].every(year => /^\d{4}$/.test(year)) || from > to)
      return error(400, "Use an ordered range of four-digit years.");
    return response(items(timeline(params)));
  }
  if (path === "random") {
    const seed = params.get("seed");
    if (seed !== null && !/^\d{1,9}$/.test(seed)) return error(400, "Use a 1–9 digit seed.");
    return response(randomSite(seed));
  }
  if (path === "compare") {
    const a = params.get("left");
    const b = params.get("right");
    const result = a !== b && compare(a, b);
    return result ? response(result) : error(400, "Choose two distinct public sites.");
  }
  const value = listRoutes.get(path)?.() ?? detail(path);
  return value == null ? error(404, "Unknown archive resource.") : response(value);
}

const limit = 1024;
type Plan = { schema: number; siteIds: string[] };

function isPlan(value: unknown): value is Plan {
  if (!value || typeof value !== "object" || Object.keys(value).length !== 2 ||
      !("schema" in value) || !("siteIds" in value) || !Number.isSafeInteger(value.schema)) return false;
  const ids = value.siteIds;
  return Array.isArray(ids) && ids.length >= 2 && ids.length <= 9 && new Set(ids).size === ids.length &&
    ids.every(id => typeof id === "string" && siteById(id) !== null);
}

// Never persist, echo or log the incoming body. Accept only identifiers from the public catalog.
async function plan(path: string, request: Request, timeout: number) {
  if (request.headers.get("Content-Type")?.split(";")[0].trim().toLowerCase() !== "application/json")
    return error(415, "Expected application/json.");
  if (Number(request.headers.get("Content-Length")) > limit) return error(413, "Request too large.");
  const reader = request.body?.getReader();
  if (!reader) return error(400, "Missing request.");
  let timedOut = false;
  const timer = setTimeout(() => { timedOut = true; void reader.cancel().catch(() => undefined); }, timeout);
  const buffer = Buffer.alloc(limit);
  let length = 0;
  let body: unknown;
  try {
    while (true) {
      const result = await reader.read();
      if (result.done) break;
      if (result.value.length + length > limit) {
        void reader.cancel().catch(() => undefined);
        return error(413, "Request too large.");
      }
      buffer.set(result.value, length);
      length += result.value.length;
    }
    if (timedOut || request.signal.aborted) return error(408, "Request timed out.");
    body = JSON.parse(buffer.toString("utf8", 0, length));
  } catch {
    return error(400, "Malformed JSON.");
  } finally {
    clearTimeout(timer);
    reader.releaseLock();
  }
  if (!isPlan(body)) return error(422, "Choose two to nine distinct public sites.");
  if (body.schema !== SCHEMA) return error(409, "Incompatible plan schema.");
  return response(path === "validate" ? { valid: true, count: body.siteIds.length, schema: SCHEMA }
    : itinerary(body.siteIds));
}

export async function handleAPI(request: Request, timeout = 2500): Promise<Response> {
  const url = new URL(request.url);
  const path = /^\/api\/v1\/(.+?)\/?$/.exec(url.pathname)?.[1];
  if (!path) return error(404, "Unknown API version.");
  const write = path === "validate" || path === "itinerary";
  if (write && url.search) return error(400, "Use a JSON body.");
  const method = write ? "POST" : "GET";
  if (request.method !== method) return error(405, "Unsupported method.", { Allow: method });
  try {
    return write ? await plan(path, request, timeout) : get(path, url, request);
  } catch {
    return error(500, "The archive could not complete this request.");
  }
}
