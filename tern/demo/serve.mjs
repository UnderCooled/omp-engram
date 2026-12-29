// Serves the canned observations in `observations.json` so `tern shot` can
// render the widget without a real Engram server behind it.
//
// Every `created_at` is computed at serve time from the record's `age_ms`, so
// the widget's relative times stay the ones the data names.
//
//   bun tern/demo/serve.mjs [PORT]
//   ENGRAM_URL=http://127.0.0.1:7438 tern shot --prelude prelude.txt --out OUT tern/demo/widget.txt

import { createServer } from "node:http";
import { readFileSync } from "node:fs";

const data = JSON.parse(readFileSync(new URL("./observations.json", import.meta.url), "utf8"));
const port = Number(process.argv[2] ?? process.env.PORT ?? 7438);

// Engram stamps UTC as `2006-01-02 15:04:05.000000000`.
function stamp(ageMs) {
  const [date, time] = new Date(Date.now() - ageMs).toISOString().split("T");
  const [hms, fraction] = time.replace("Z", "").split(".");
  return `${date} ${hms}.${fraction.padEnd(9, "0")}`;
}

const rows = data.observations.map((row) => ({
  id: row.id,
  sync_id: `obs-demo${row.id}`,
  session_id: "demo:resume:1",
  type: row.type,
  title: row.title,
  content: row.content,
  project: row.project ?? data.project,
  scope: row.scope ?? "project",
  topic_key: row.topic_key,
  created_at: stamp(row.age_ms),
  updated_at: stamp(row.age_ms),
  last_seen_at: stamp(row.age_ms),
  duplicate_count: 0,
  revision_count: 1,
  review_after: null,
}));

createServer((request, response) => {
  const url = new URL(request.url ?? "/", "http://127.0.0.1");
  console.log(request.url);
  const send = (body) => {
    response.writeHead(200, { "content-type": "application/json" });
    response.end(JSON.stringify(body));
  };
  if (url.pathname === "/stats") {
    return send({
      total_sessions: 96,
      total_observations: data.total_observations,
      total_prompts: 4200,
      projects: [data.project],
    });
  }
  if (url.pathname === "/observations/recent") {
    const limit = Number(url.searchParams.get("limit") ?? rows.length);
    return send(rows.slice(0, limit));
  }
  response.writeHead(404, { "content-type": "application/json" });
  response.end("{}");
}).listen(port, "127.0.0.1", () => console.log(`engram demo on http://127.0.0.1:${port}`));
