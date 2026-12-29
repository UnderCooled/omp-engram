// Minimal JSON reporter for `node --test`. Node ships spec, dot, tap, junit and lcov
// reporters but no JSON one, and the suite has no reporter dependency to add.
//
//   node --test --test-reporter=./test/reporter-json.mjs test/*.test.mjs
//
// Emits one JSON document: { tests: [{ name, file, line, status, duration_ms, error }] }.
const TEST_EVENTS = new Set(["test:pass", "test:fail", "test:skip", "test:todo"]);

export default async function* jsonReporter(source) {
  const tests = [];
  for await (const event of source) {
    if (!TEST_EVENTS.has(event.type)) continue;
    const data = event.data ?? {};
    tests.push({
      name: data.name,
      file: data.file,
      line: data.line,
      status: event.type.slice("test:".length),
      duration_ms: data.details?.duration_ms,
      error: data.details?.error?.message,
    });
  }
  yield JSON.stringify({ tests }, null, 2);
}
