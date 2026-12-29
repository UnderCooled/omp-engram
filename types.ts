// JSON shapes returned by the Engram HTTP API, mirrored from the Go structs in
// Gentleman-Programming/engram (`internal/store`). Field names, optionality and pointer
// semantics follow the Go declarations. `state` and `pinned` are derived by the server;
// they are not stored columns.

/** `store.Observation`. */
export interface Observation {
  id: number;
  sync_id: string;
  session_id: string;
  type: string;
  title: string;
  content: string;
  tool_name?: string;
  project?: string;
  scope: string;
  org?: string;
  topic_key?: string;
  revision_count: number;
  duplicate_count: number;
  last_seen_at?: string;
  review_after?: string;
  superseded_by_sync_id?: string;
  created_at: string;
  updated_at: string;
  deleted_at?: string;
}

/** `store.SearchResult`: an observation plus its relevance rank. */
export interface SearchResult extends Observation {
  rank: number;
}

/** `store.Relation`. */
export interface Relation {
  id: number;
  sync_id: string;
  source_id: string;
  target_id: string;
  relation: string;
  reason?: string;
  evidence?: string;
  confidence?: number;
  judgment_status: string;
  marked_by_actor?: string;
  marked_by_kind?: string;
  marked_by_model?: string;
  session_id?: string;
  created_at: string;
  updated_at: string;
}

/** `store.ObservationRelations`. */
export interface ObservationRelations {
  as_source: Relation[];
  as_target: Relation[];
}

/** `store.SearchPreviewResult` plus the derived `state` and `pinned` the projection adds. */
export interface SearchPreview {
  id: number;
  sync_id: string;
  type: string;
  title: string;
  preview: string;
  truncated: boolean;
  project?: string;
  topic_key?: string;
  scope: string;
  org?: string;
  review_after?: string;
  created_at: string;
  rank: number;
  state?: string;
  pinned?: boolean;
  relations?: ObservationRelations;
}

/** `store.Prompt`. */
export interface Prompt {
  source_inbox_id?: string;
  id: number;
  sync_id: string;
  session_id: string;
  content: string;
  project?: string;
  created_at: string;
}

/** `store.Session`. */
export interface Session {
  id: string;
  project: string;
  ownership_mode?: string;
  directory: string;
  started_at: string;
  ended_at?: string;
  summary?: string;
}

/** `store.ProjectStats`. */
export interface ProjectStats {
  name: string;
  observation_count: number;
  session_count: number;
  prompt_count: number;
  directories: string[];
}

/**
 * The union of fields the rendered endpoints return. The API answers with different
 * bodies per route (`{results}`, `{context}`, `{projects, count}`, `{id, status}`, ...),
 * and the renderer reads them structurally, so one flattened view replaces per-route
 * narrowing without giving up the Go field names.
 */
export interface ToolData {
  id?: number | string;
  sync_id?: string;
  results?: SearchPreview[];
  observations?: Observation[];
  sessions?: Session[];
  prompts?: Prompt[];
  projects?: ProjectStats[];
  count?: number;
  context?: string;
  project?: string;
  status?: string;
  topic_key?: string;
  saved?: number;
  relation?: Pick<Relation, "sync_id">;
  observation?: Pick<Observation, "id">;
  observation_id?: number;
  /** `/search` answers with a bare array; every other route answers with an object. */
  data?: ToolData | ToolData[];
  error?: string;
}

/** The host tool result the renderer receives. */
export interface ToolResult {
  isError?: boolean;
  content?: ReadonlyArray<{ type?: string; text?: string }>;
  details?: ToolData;
}

/** Options shared by the compact status and expanded result renderers. */
export interface ResultRenderOptions {
  isPartial?: boolean;
  isError?: boolean;
  expanded?: boolean;
}
