import { pathToFileURL } from "node:url";
import http from "node:http";
import { handleAPI } from "./api.ts";

export function listenToDesk(port = Number(process.env.PORT ?? 8877)) {
  return http.createServer({ requestTimeout: 5000 }, async (req, res) => {
    try {
      const url = new URL(req.url ?? "/", "http://127.0.0.1");
      const method = req.method ?? "GET";
      const request = new Request(url, {
        method, headers: req.headers, duplex: "half",
        body: method === "POST" ? req : undefined
      });
      const result = await handleAPI(request);
      res.writeHead(result.status, Object.fromEntries(result.headers));
      res.end(Buffer.from(await result.arrayBuffer()));
    } catch {
      res.writeHead(400, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ error: "Bad request." }));
    }
  }).listen(port, "127.0.0.1");
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  listenToDesk();
}
