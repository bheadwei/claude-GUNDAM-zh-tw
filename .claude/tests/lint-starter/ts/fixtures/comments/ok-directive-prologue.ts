'use client';
'頂層字串不算';

export async function save(sql: (s: TemplateStringsArray) => void): Promise<void> {
  'use server';
  sql`select 1`;
}

export function strict(): void {
  'use strict';
}
