/** @jsxImportSource @oh-my-pi/pi-tui */
/**
 * Tern's native drawing for Engram's tools.
 *
 * A `rows` object draws only in a plain terminal — Tern shows the generic tool
 * card for it. pi-tui nodes draw in both, so `index.ts` returns these while
 * `nativeRendering()` is true and keeps the rows text otherwise.
 */
import type { JSXNode } from "@oh-my-pi/pi-tui";
import type { ResultRenderOptions, ToolResult } from "./types.ts";
import { compactResultStatus, compactToolArg, humanToolName, resultBodyText } from "./memory-tool-chrome.ts";

function toolHead(toolName: string): string {
  return `🧠 ${humanToolName(toolName)}`;
}

export function renderCallNode(toolName: string, args: Record<string, unknown> = {}): JSXNode {
  const arg = compactToolArg(toolName, args);
  return <card head={toolHead(toolName)} meta={arg || undefined} />;
}

export function renderResultNode(
  toolName: string,
  result: ToolResult | undefined,
  options: ResultRenderOptions = {},
  callerStatus?: string,
): JSXNode {
  const status = compactResultStatus(toolName, result, options);
  const meta = callerStatus ? `${status} · caller: ${callerStatus}` : status;
  const tone = options.isError ? "error" : "neutral";
  if (!options.expanded || options.isPartial) {
    return <card head={toolHead(toolName)} meta={meta} tone={tone} />;
  }
  return (
    <card head={toolHead(toolName)} meta={meta} tone={tone}>
      <md text={resultBodyText(result)} />
    </card>
  );
}
