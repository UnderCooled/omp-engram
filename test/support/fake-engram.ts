// Stand-in for the Go `engram` binary. One compiled binary serves every fixture: the
// behaviour is selected by FAKE_* environment variables, so a fixture never compiles its
// own 160 MB executable. Compiled with `bun build --compile`, it is a real executable, so
// the plugin spawns it exactly as it spawns the Go binary.
import { appendFileSync, readFileSync, writeSync } from "node:fs";
import { createServer } from "node:http";
import { resolve } from "node:path";

const env = process.env;
const record = (line: string) => {
  if (env.FAKE_LOG) appendFileSync(env.FAKE_LOG, line + "\n");
};
const args = process.argv.slice(2);
const command = args[0];
const syntheticServePath = resolve("serve");
const isServe = command === "serve" || command === syntheticServePath;
const contract = () => {
  const parsed = JSON.parse(env.FAKE_CONTRACT ? readFileSync(env.FAKE_CONTRACT, "utf8") : "{}");
  parsed.instance_id = env.FAKE_CONTRACT_IDENTITY ?? "0".repeat(32);
  return JSON.stringify(parsed);
};

if (env.FAKE_OWNED === "1") {
  record(JSON.stringify({ args, tokenShape: /^[a-f0-9]{64}$/.test(env.ENGRAM_TOKEN ?? "") }));
  if (!args.includes("--session-owned")) process.exit(3);
  const server = createServer(async (request, response) => {
    record(JSON.stringify({
      path: request.url,
      method: request.method,
      authorized: request.headers.authorization === "Bearer " + (env.ENGRAM_TOKEN ?? ""),
    }));
    if (request.headers.authorization !== "Bearer " + (env.ENGRAM_TOKEN ?? "")) {
      response.writeHead(401);
      response.end("{}");
      return;
    }
    let body = "";
    for await (const chunk of request) body += chunk;
    if (request.url === "/observations") {
      request.socket.destroy();
      return;
    }
    response.setHeader("content-type", "application/json");
    if (request.url === "/runtime-contract") {
      response.end(contract());
      return;
    }
    response.end(JSON.stringify(
      request.url?.startsWith("/project/current") ? { project: "owned-project" }
        : request.url === "/sessions" ? { id: JSON.parse(body).id, status: "created" }
          : request.url?.startsWith("/observations/save-result") ? { id: 1, status: "committed" }
            : {},
    ));
  });
  server.listen(0, "127.0.0.1", () => {
    const address = server.address();
    const port = typeof address === "object" && address ? address.port : 0;
    const ready: Record<string, unknown> = {
      protocol: "engram-session-owned-v1",
      endpoint: "http://127.0.0.1:" + port,
      pid: process.pid,
      instance_id: "0".repeat(32),
    };
    if (env.FAKE_BAD === "unknown") ready.extra = true;
    if (env.FAKE_BAD === "foreign") ready.endpoint = "http://example.com:7437";
    if (env.FAKE_BAD === "oversize") ready.extra = "x".repeat(2048);
    if (env.FAKE_BAD === "exit") process.exit(7);
    setTimeout(() => process.stdout.write(JSON.stringify(ready) + "\n"), Number(env.FAKE_READY_MS ?? 0));
  });
  process.stdin.resume();
  process.stdin.on("end", () => {
    record(JSON.stringify({ eof: true }));
    server.close(() => process.exit(0));
  });
  setTimeout(() => process.exit(9), 15000).unref();
} else {
  record("invoke=" + JSON.stringify(args));
  if (command === "instance-id" || command === resolve("instance-id")) {
    if (env.FAKE_INSTANCE_ID === "fail") {
      writeSync(2, 'Error: unknown command "instance-id" for "engram"\n');
      process.exit(1);
    }
    // Synchronous: process.exit() can truncate a buffered stdout write.
    writeSync(1, "0".repeat(32) + "\n");
    process.exit(0);
  }
  if (env.FAKE_CLI_VERSION !== undefined && (command === "version" || command === resolve("version"))) {
    writeSync(1, env.FAKE_CLI_VERSION + "\n");
    process.exit(0);
  }
  if (command === "run" && args[1] === "-d") {
    if (env.FAKE_DAEMON !== "1") process.exit(1);
    const { spawn } = await import("node:child_process");
    const child = spawn(process.execPath, ["serve"], {
      detached: true,
      stdio: "ignore",
      env: { ...env, FAKE_DAEMON_CHILD: "1" },
    });
    child.unref();
    setTimeout(() => process.exit(0), Number(env.FAKE_READY_MS ?? 0) + 100);
  }
  if (args.includes("sync") || args.includes("--import")) {
    record("sync --import");
    process.exit(0);
  }
  if (isServe) {
    record(env.FAKE_DAEMON_CHILD === "1" ? "daemon-server" : "serve");
    record("autosync=" + (env.ENGRAM_CLOUD_AUTOSYNC ?? "<unset>"));
    if (env.FAKE_EXIT !== undefined) process.exit(Number(env.FAKE_EXIT));
    const port = Number(env.FAKE_PORT ?? 0);
    const readyAfterMs = Number(env.FAKE_READY_MS ?? 0);
    const server = createServer(async (request, response) => {
      if (request.url === "/runtime-contract") {
        response.end(contract());
        return;
      }
      if (request.url === "/sessions") {
        let body = "";
        for await (const chunk of request) body += chunk;
        response.writeHead(201, { "content-type": "application/json" });
        response.end(JSON.stringify({ id: JSON.parse(body).id, status: "created" }));
        return;
      }
      if (request.url?.startsWith("/project/current")) {
        response.writeHead(200, { "content-type": "application/json" });
        response.end(JSON.stringify({ project: "fake-project" }));
        return;
      }
      response.writeHead(200, { "content-type": "application/json" });
      response.end(JSON.stringify({ instance_id: "00000000000000000000000000000000" }));
    });
    let bindAttempts = 0;
    const listen = () => server.listen(port, "127.0.0.1");
    server.on("error", (error: NodeJS.ErrnoException) => {
      if (error.code !== "EADDRINUSE" || bindAttempts >= 40) throw error;
      bindAttempts += 1;
      setTimeout(listen, 25);
    });
    setTimeout(() => {
      listen();
      // Never outlive the test run, even if the parent forgets this detached child.
      setTimeout(() => {
        server.close();
        process.exit(0);
      }, 5000);
    }, readyAfterMs);
  }
}
