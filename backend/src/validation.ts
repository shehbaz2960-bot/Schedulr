export class ApiError extends Error {
  constructor(public status: number, message: string) { super(message); }
}
export function id(value: unknown): string {
  if (typeof value !== 'string' || !/^[1-9]\d{0,19}$/.test(value) || BigInt(value) > 18446744073709551615n) throw new ApiError(400, 'Invalid ID');
  return value;
}
function object(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new ApiError(400, 'Expected JSON object');
  return value as Record<string, unknown>;
}
function label(value: unknown, max: number): string {
  if (typeof value !== 'string' || !value.trim() || [...value.trim()].length > max) throw new ApiError(400, `Name must contain 1–${max} characters`);
  return value.trim();
}
function integer(value: unknown, key: string, min: number, max: number): number {
  if (typeof value !== 'number' || !Number.isInteger(value) || value < min || value > max) throw new ApiError(400, `${key} must be an integer from ${min} to ${max}`);
  return value;
}
export function scenarioName(value: unknown): string {
  const name = label(object(value).name, 120);
  if (name.toLowerCase() === 'current workspace') throw new ApiError(400, 'Reserved workspace name');
  return name;
}
export function processInput(value: unknown) {
  const b = object(value);
  return {name: label(b.name, 255), arrivalTime: integer(b.arrivalTime, 'arrivalTime', 0, 10000), burstTime: integer(b.burstTime, 'burstTime', 1, 2000), priority: integer(b.priority, 'priority', 1, 10000)};
}
export function workloadLimit(count: number, total: number): void {
  if (count > 200 || total > 2000) throw new ApiError(400, 'Maximum 200 processes and 2000 ms combined burst time');
}
export function preferencesInput(value: unknown) {
  const b = object(value);
  if (typeof b.theme !== 'string' || !['system','light','dark'].includes(b.theme)) throw new ApiError(400,'Invalid theme');
  if (typeof b.playbackSpeed !== 'number' || ![0.5,1,2,4].includes(b.playbackSpeed)) throw new ApiError(400,'Invalid playback speed');
  if (typeof b.timelineMode !== 'string' || !['live','full'].includes(b.timelineMode)) throw new ApiError(400,'Invalid timeline mode');
  return {theme:b.theme, playbackSpeed:b.playbackSpeed, timelineMode:b.timelineMode};
}
