/**
 * Applies pending database migrations and exits.
 * Runs as a Kubernetes Job before a release is rolled out, so application
 * pods never alter the schema and never race each other doing so.
 */
import { loadConfig } from './config';
import { createDataSource } from './data-source';
import { logger } from './logger';

async function main(): Promise<void> {
  const dataSource = createDataSource(loadConfig());
  await dataSource.initialize();
  try {
    const applied = await dataSource.runMigrations({ transaction: 'each' });
    logger.info({ migrations: applied.map((m) => m.name) }, `applied ${applied.length} migration(s)`);
  } finally {
    await dataSource.destroy();
  }
}

main().catch((err: unknown) => {
  logger.fatal({ err }, 'migration failed');
  process.exitCode = 1;
});
