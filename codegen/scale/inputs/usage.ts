/**
 * Records which rules and config entries were applied. A typo, or a field renamed in newer
 * metadata, would otherwise drop a check silently; the generator fails on anything left unused.
 */
export class UsageTracker {
  private readonly used = new Set<unknown>();

  /** Marks `entry` as used and returns it. */
  use<T>(entry: T): T {
    this.used.add(entry);
    return entry;
  }

  has(entry: unknown): boolean {
    return this.used.has(entry);
  }
}
