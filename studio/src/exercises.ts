import type { Exercise } from './exercise';

const files = import.meta.glob<Exercise>('../../exercises/*.ts', { eager: true, import: 'default' });

/** Every exercise in the exercises folder, by file name. */
export const EXERCISES = new Map(
  Object.entries(files).map(([path, exercise]) => [path.split('/').at(-1)!.replace('.ts', ''), exercise]),
);
