import test from "node:test";
import assert from "node:assert/strict";
import { handleAPI } from "../lib/api.ts";
import { createHash } from "node:crypto";
import vectors from "./routes.json" with { type: "json" };

async function get(path) {
  const response = await handleAPI(new Request(`http://desk.test${path}`));
  return { status: response.status, body: await response.json() };
}

async function post(path, payload) {
  const response = await handleAPI(new Request(`http://desk.test${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload)
  }));
  return { status: response.status, body: await response.json() };
}

test("health and status expose the desk edition", async () => {
  const health = await get("/api/v1/health");
  const status = await get("/api/v1/status");
  const manifest = await get("/api/v1/manifest");
  assert.equal(health.status, 200);
  assert.equal(status.body.features.includes("quiz"), true);
  assert.equal(status.body.features.includes("digest"), true);
  assert.equal(status.body.features.length >= 30, true);
  assert.equal(manifest.body.edition, "Desk edition 05");
});

test("catalog, search and site detail stay aligned", async () => {
  const catalog = await get("/api/v1/catalog");
  const search = await get("/api/v1/search?q=detroit&kind=Factory");
  const site = await get("/api/v1/sites/packard");
  const brief = await get("/api/v1/sites/packard/brief");
  const events = await get("/api/v1/sites/central/events");
  assert.equal(catalog.body.items.length, 9);
  assert.equal(search.body.items.every((item) => item.city === "Detroit"), true);
  assert.equal(site.body.name, "Packard Automotive Plant");
  assert.equal(brief.body.siteId, "packard");
  assert.equal(events.body.items.length, 6);
});

test("featured, briefing, routes and timeline return usable research data", async () => {
  const featured = await get("/api/v1/featured");
  const briefing = await get("/api/v1/briefing?date=2026-12-23");
  const routes = await get("/api/v1/routes/detroit-loop");
  const timeline = await get("/api/v1/timeline?from=1980&to=1990");
  const digest = await get("/api/v1/digest?date=2026-12-23");
  assert.equal(featured.body.items.length, 5);
  assert.equal(typeof briefing.body.headline, "string");
  assert.equal(routes.body.siteIds.length, 3);
  assert.equal(timeline.body.items.every((item) => item.year >= 1980 && item.year <= 1990), true);
  assert.equal(digest.body.alerts.length > 0, true);
});

test("collections, facets, graph and nearby enrich the catalog", async () => {
  const collections = await get("/api/v1/collections/detroit-afterhours");
  const facets = await get("/api/v1/facets");
  const graph = await get("/api/v1/graph");
  const nearby = await get("/api/v1/sites/central/nearby");
  const compare = await get("/api/v1/compare?left=central&right=michigan");
  const region = await get("/api/v1/regions/MI");
  assert.equal(collections.body.sites.length, 4);
  assert.equal(facets.body.kinds.length >= 3, true);
  assert.equal(graph.body.nodes.length, 9);
  assert.equal(nearby.body.items[0].km >= 0, true);
  assert.equal(compare.body.sharedState, true);
  assert.equal(region.body.count, 4);
});

test("status and ETag authenticate the complete snapshot for cache revalidation", async () => {
  const { body: status } = await get("/api/v1/status");
  const url = "http://desk.test/api/v1/snapshot";
  const result = await handleAPI(new Request(url));
  const tag = result.headers.get("etag");
  const raw = await result.text();
  assert.equal(createHash("sha256").update(raw).digest("hex"), status.checksum);
  assert.equal(tag, '"' + status.checksum + '"');
  const snapshot = JSON.parse(raw);
  assert.equal(snapshot.schema, 1);
  assert.equal(snapshot.revision, status.revision);
  assert.deepEqual(snapshot.catalog, (await get("/api/v1/catalog")).body.items);
  const cached = await handleAPI(new Request(url, { headers: { "If-None-Match": tag } }));
  assert.equal(cached.status, 304);
  assert.equal(await cached.text(), "");
  const stale = await handleAPI(new Request(url, { headers: { "If-None-Match": '"older"' } }));
  assert.equal(stale.status, 200);
});

test("shared Swift fixture matches site order and rounded leg distances", async () => {
  for (const { ids, expected, km } of vectors) {
    const plan = { schema: 1, siteIds: ids };
    const check = await post("/api/v1/validate", plan);
    assert.deepEqual(check.body, { valid: true, count: ids.length, schema: 1 });
    const first = await post("/api/v1/itinerary", plan);
    assert.equal(first.status, 200);
    assert.deepEqual(first.body.siteIds, expected);
    assert.ok(Math.abs(km - first.body.km) < 0.001);
    assert.deepEqual(await post("/api/v1/itinerary", plan), first);
  }
});

test("reject unknown, duplicate, private and out-of-range configurations", async () => {
  const siteIds = ["central","michigan"];
  for (const path of ["/api/v1/validate", "/api/v1/itinerary"]) {
    for (const data of [{}, null, { schema: 1, siteIds, note: "private" }, { schema: 1, siteIds: ["central"] },
      { schema: 1, siteIds: ["central", "central"] }, { schema: 1, siteIds: ["central","mine"] },
      { schema: 1, siteIds: Array(10).fill("central") }, { schema: "1", siteIds }]) {
      const bad = await post(path, data);
      assert.equal(bad.status, 422);
      assert.equal(JSON.stringify(bad.body).includes("private"), false);
    }
    assert.equal((await post(path, { schema: 2, siteIds })).status, 409);
    assert.equal((await get(path)).status, 405);
    assert.equal((await post(path, { note: "a".repeat(1025) })).status, 413);
  }
});

test("no mutable ledger, private note routes, activity logs or remote pins", async () => {
  for (const path of ["notes","notes/preview","reports","watchlist","pulse","pulse/leaders","pins",
    "pins.json","checklist/check","searches","quiz/grade"]) {
    assert.equal((await get("/api/v1/" + path)).status, 404);
    assert.equal((await post("/api/v1/" + path, { text: "private" })).status, 405);
  }
});

test("bad versions, invalid dates and duplicate queries fail predictably", async () => {
  assert.equal((await get("/api/v2/status")).status, 404);
  for (const path of ["digest?date=2026-02-29", "briefing?date=2026-34-01", "timeline?from=1990&to=1900",
    "compare?left=central&right=central", "random?seed=1.5", "search?q=a&q=b", "status?userId=1"]) {
    assert.equal((await get("/api/v1/" + path)).status, 400);
  }
});

test("wrong media type and malformed JSON have different errors", async () => {
  const url = "http://desk.test/api/v1/validate";
  const method = "POST";
  assert.equal((await handleAPI(new Request(url, { method, body: "{" }))).status, 415);
  const headers = { "Content-Type": "application/json" };
  assert.equal((await handleAPI(new Request(url, { method, body: "{", headers }))).status, 400);
});

test("a stalled input stream times out and releases the reader", async () => {
  const slow = new ReadableStream({ start(c) { c.enqueue(new Uint8Array([123])); } });
  const result = await handleAPI(new Request("http://desk.test/api/v1/itinerary", {
    method: "POST", headers: { "Content-Type": "application/json" }, body: slow, duplex: "half"
  }), 15);
  assert.equal(result.status, 408);
  assert.equal(slow.locked, false);
});
