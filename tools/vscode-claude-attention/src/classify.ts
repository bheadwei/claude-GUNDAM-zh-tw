export type Category = 'permission' | 'question' | 'done';
export type RaiseConfig = { enabled: boolean; events: Category[] };

const BODY_TO_CATEGORY: ReadonlyMap<string, Category> = new Map([
    ['需要你確認', 'permission'],
    ['有問題要你回答', 'question'],
    ['做完了', 'done'],
]);
const ALL_EVENTS: readonly Category[] = ['permission', 'question', 'done'];
const TITLE = 'Claude Code';

export function classify(n: { title: string; body: string }): Category | null {
    if (n.title !== TITLE && !n.title.startsWith(TITLE + ' · ')) return null;
    return BODY_TO_CATEGORY.get(n.body) ?? null;
}

export function readRaiseConfig(raw: { enabled?: unknown; events?: unknown }): RaiseConfig {
    const events = Array.isArray(raw.events)
        ? ALL_EVENTS.filter((c) => (raw.events as unknown[]).includes(c))
        : [...ALL_EVENTS];
    return { enabled: typeof raw.enabled === 'boolean' ? raw.enabled : true, events };
}

export function shouldRaise(
    category: Category | null,
    config: RaiseConfig,
    state: { windowFocused: boolean }
): boolean {
    return category !== null && config.enabled && config.events.includes(category) && !state.windowFocused;
}
