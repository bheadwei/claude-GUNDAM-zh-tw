async function save(): Promise<void> {
  await Promise.resolve();
}

export async function run(): Promise<void> {
  await save();
  console.error('failed');
  console.warn('slow');
}
