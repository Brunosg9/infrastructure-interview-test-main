/**
 * Data source used by the TypeORM CLI during development, e.g.
 *   npm run typeorm -- migration:generate src/migration/AddSomething
 * The CLI runs against the compiled output (dist/), so no TypeScript
 * runtime loader is needed.
 */
import { loadConfig } from './config';
import { createDataSource } from './data-source';

export default createDataSource(loadConfig());
