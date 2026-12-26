// Builds the one release the parity tests open.
import type { TestProject } from 'vitest/node';
import { provideReleases } from '../support/releases.ts';

export default (project: TestProject) => provideReleases(project, ['original']);
