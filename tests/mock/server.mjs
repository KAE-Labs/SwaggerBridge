// Mock API for the integration tests. No dependencies: node tests/mock/server.mjs [port]
// Serves OpenAPI documents under /specs/, /key/ and /basic/ and the API they describe under /api and /auth.
import http from "node:http";

const port = Number(process.argv[2] ?? 8099);
const TOTAL = 45;
const rows = Array.from({ length: TOTAL }, (_, i) => ({ id: i + 1, name: `row ${i + 1}` }));
const int = { type: "integer" };
const q = (name, schema = int, extra = {}) => ({ name, in: "query", schema, ...extra });
const ok = (schema) => ({ 200: { description: "OK", content: { "application/json": { schema } } } });
const list = { type: "array", items: { $ref: "#/components/schemas/Row" } };
const envelope = (props) => ({ type: "object", properties: props });
const get = (operationId, parameters, schema) => ({ get: { operationId, parameters, responses: ok(schema) } });

const paths = {
  "/page": get("listPage", [q("page"), q("per_page")], list),
  "/offset": get("listOffset", [q("offset"), q("limit")], list),
  "/cursor": get("listCursor", [q("cursor", { type: "string" })], envelope({ data: list, next_cursor: { type: "string" } })),
  "/stripe": get("listStripe", [q("starting_after"), q("limit")], envelope({ data: list, has_more: { type: "boolean" } })),
  "/link": get("listLink", [], list),
  "/nextbody": get("listNextBody", [], envelope({ results: list, next: { type: "string" } })),
  "/wrapped": get("listWrapped", [q("cursor", { type: "string" }), q("rows"), q("offset")], envelope({ status: { type: "string" }, message: { $ref: "#/components/schemas/Page" } })),
  "/wrapped-next": get("listWrappedNext", [], envelope({ data: { $ref: "#/components/schemas/Page" } })),
  "/ignores-page": get("listIgnoresPage", [q("page"), q("per_page")], list),
  "/evil-link": get("listEvilLink", [], list),
  "/ambiguous": get("listAmbiguous", [q("page"), q("per_page"), q("cursor")], envelope({ status: { type: "string" } })),
  "/sparse": get("listSparse", [], list),
  "/order": get("getOrder", [], envelope({ id: int, items: list })),
  "/empty": get("getEmpty", [], list),
  "/bad": get("getBad", [], list),
  "/text": get("getText", [], list),
  "/echo/{id}": {
    parameters: [{ name: "id", in: "path", required: true, schema: { type: "string" } }],
    get: {
      operationId: "echo",
      parameters: [
        q("flag", { type: "boolean" }),
        { $ref: "#/components/parameters/Since" },
        q("tags", { type: "array", items: { type: "string" } }),
        q("csv", { type: "array", items: { type: "string" } }, { explode: false }),
        { name: "X-Version", in: "header", schema: { type: "string" } },
        q("kind", { type: "string", enum: ["a", "b"] }, { required: true }),
      ],
      responses: ok({ type: "object" }),
    },
    post: { operationId: "createEcho", responses: ok({ type: "object" }) },
  },
};
const components = {
  schemas: {
    Row: { type: "object", properties: { id: int, name: { type: "string" }, parent: { $ref: "#/components/schemas/Row" } } },
    Rows: list,
    Page: envelope({ total: int, items: { $ref: "#/components/schemas/Rows" } }),
  },
  parameters: { Since: q("since", { type: "string", format: "date" }) },
};
const spec = (serverUrl, p, schemes = {}) => ({
  openapi: "3.0.3", info: { title: "Mock", version: "1" },
  servers: [{ url: serverUrl }], paths: p, components: { ...components, securitySchemes: schemes },
});
const whoami = { "/whoami": get("whoami", [], list) };

const specs = {
  "main.json": spec("/api", paths),
  "header.json": spec("/auth/header", whoami, { k: { type: "apiKey", in: "header", name: "X-Api-Key" } }),
  "query.json": spec("/auth/query", whoami, { k: { type: "apiKey", in: "query", name: "token" } }),
  "bearer.json": spec("/auth/bearer", whoami, { k: { type: "http", scheme: "bearer" } }),
  "basic.json": spec("/auth/basic", whoami, { k: { type: "http", scheme: "basic" } }),
  "v2.json": {
    swagger: "2.0", info: { title: "Mock v2", version: "1" }, basePath: "/api",
    paths: {
      "/page": { get: { operationId: "listPage", parameters: [{ name: "page", in: "query", type: "integer" }, { name: "per_page", in: "query", type: "integer" }],
        responses: { 200: { description: "OK", schema: { type: "array", items: { $ref: "#/definitions/Row" } } } } } },
      "/echo/{id}": { get: { operationId: "echo", parameters: [{ name: "id", in: "path", required: true, type: "string" }, { name: "csv", in: "query", type: "array", items: { type: "string" } }],
        responses: { 200: { description: "OK", schema: { type: "object" } } } } },
    },
    definitions: { Row: components.schemas.Row },
  },
};

const authorized = {
  header: (r) => r.headers["x-api-key"] === "s3cret",
  query: (r, u) => u.searchParams.get("token") === "s3cret",
  bearer: (r) => r.headers.authorization === "Bearer s3cret",
  basic: (r) => r.headers.authorization === "Basic " + Buffer.from("user:pass").toString("base64"),
};

const server = http.createServer((req, res) => {
  const url = new URL(req.url, `http://localhost:${port}`);
  const num = (k, d) => Number(url.searchParams.get(k) ?? d);
  const send = (body, headers = {}, status = 200) => {
    res.writeHead(status, { "content-type": "application/json", ...headers });
    res.end(JSON.stringify(body));
  };
  const slice = (from, size) => rows.slice(from, from + size);
  if (process.env.MOCK_LOG) console.log(req.method, req.url);

  // The same documents are served under three prefixes so that tests can give each its own credential.
  const doc = url.pathname.match(/^\/(?:specs|key|basic)\/([\w.]+)$/)?.[1];
  if (doc === "openapi.yaml") { res.writeHead(200, { "content-type": "text/yaml" }); return res.end("openapi: 3.0.3\npaths: {}\n"); }
  if (specs[doc]) return send(specs[doc]);

  const auth = url.pathname.match(/^\/auth\/(\w+)\/whoami$/);
  if (auth) return authorized[auth[1]]?.(req, url) ? send([{ ok: true }]) : send({ message: "bad credentials" }, {}, 401);

  const page = num("page", 1);
  switch (url.pathname) {
    // Caps the page size at 20 whatever the client asks for, as many real APIs do.
    case "/api/page": { const n = Math.min(num("per_page", 20), 20); return send(slice((page - 1) * n, n)); }
    case "/api/offset": return send(slice(num("offset", 0), Math.min(num("limit", 20), 20)));
    case "/api/cursor": { const c = num("cursor", 0); return send({ data: slice(c, 20), next_cursor: c + 20 < TOTAL ? String(c + 20) : "" }); }
    case "/api/stripe": { const a = num("starting_after", 0); return send({ data: slice(a, 20), has_more: a + 20 < TOTAL }); }
    case "/api/link": return send(slice((page - 1) * 20, 20), page * 20 < TOTAL
      ? { link: `<http://localhost:${port}/api/link?page=${page + 1}&s=a,b>; rel="next", <http://localhost:${port}/api/link?page=3>; rel="last"` } : { link: `<http://localhost:${port}/api/link?page=1>; rel="first"` });
    case "/api/nextbody": return send({ count: TOTAL, next: page * 20 < TOTAL ? `http://localhost:${port}/api/nextbody?page=${page + 1}` : null, results: slice((page - 1) * 20, 20) });
    // Crossref style: the rows are one level further down.
    case "/api/wrapped": return send({ status: "ok", message: { total: TOTAL, items: slice(num("offset", 0), Math.min(num("rows", 20), 20)) } });
    case "/api/wrapped-next": return send({ data: { next: page * 20 < TOTAL ? `/api/wrapped-next?page=${page + 1}` : null, items: slice((page - 1) * 20, 20) } });
    case "/api/ignores-page": return send(slice(0, 20));
    case "/api/evil-link": return send(slice(0, 5), { link: `<http://127.0.0.1:${port}/api/evil-link>; rel="next"` });
    case "/api/sparse": return send([{ id: 1 }, { id: 2, extra: "x" }]);
    case "/api/order": return send({ id: 7, items: slice(0, 3) });
    case "/api/empty": res.writeHead(204); return res.end();
    case "/api/bad": return send({ message: "limit is too large" }, {}, 400);
    case "/api/text": res.writeHead(200, { "content-type": "text/plain" }); return res.end("hello");
  }
  if (url.pathname.startsWith("/api/echo/")) return send({ rawUrl: req.url, id: decodeURIComponent(url.pathname.slice(10)), version: req.headers["x-version"] ?? null, accept: req.headers.accept ?? null });
  send({ message: "not found" }, {}, 404);
});
server.listen(port, () => console.log(`mock API on http://localhost:${port}`));
