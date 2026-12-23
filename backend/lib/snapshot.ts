import { createHash } from "node:crypto";
import {
  ALERTS, CHANGELOG, CHECKLIST, COLLECTIONS, DISPATCHES, EDITION, GENERATED_AT,
  GLOSSARY, METHODS, PROMPTS, READING, ROUTES, TAGS, catalogCards, quizItems
} from "./store.mjs";
import { featured, graph, kinds, layers, regions, related, stats, timeline } from "./query.mjs";

// A revision represents a complete immutable set of presets for a specific bundled catalog.
// The app can stage a newer revision while keeping its current session consistent.
export const SCHEMA = 1;
export const REVISION = 1;
const catalog = catalogCards();
const snapshot = {
  schema: SCHEMA, revision: REVISION, edition: EDITION, generatedAt: GENERATED_AT,
  catalog, featured: featured(), dispatches: DISPATCHES, stats: stats(), glossary: GLOSSARY,
  routes: ROUTES, checklist: CHECKLIST, quiz: quizItems().map(({ answer, ...question }) => question),
  timeline: timeline(new URLSearchParams()), regions: regions(), kinds: kinds(),
  collections: COLLECTIONS, alerts: ALERTS, methods: METHODS, changelog: CHANGELOG,
  prompts: PROMPTS, tags: TAGS, reading: READING, graph: graph(),
  related: Object.fromEntries(catalog.map(({ id }) => [id, related(id)])),
  layers: Object.fromEntries(catalog.map(({ id }) => [id, layers(id)]))
};

export const contents = JSON.stringify(snapshot);
export const checksum = createHash("sha256").update(contents).digest("hex");
export const version = { schema: SCHEMA, revision: REVISION, checksum };

export function snapshotResponse(request: Request): Response {
  const etag = '"' + checksum + '"';
  const headers = { "Content-Type": "application/json", "Cache-Control": "no-cache", ETag: etag };
  if (request.headers.get("If-None-Match") === etag) {
    return new Response(null, { status: 304, headers });
  }
  return new Response(contents, { headers });
}
