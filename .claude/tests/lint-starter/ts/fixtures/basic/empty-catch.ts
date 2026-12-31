export function parse(text: string): void {
  try {
    JSON.parse(text);
  } catch {}
}
