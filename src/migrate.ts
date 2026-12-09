// Runs pending migrations and exits (Kubernetes Job before each release).
import { loadConfig } from './config';
import { createDataSource } from './data-source';
import { logger } from './logger';

async function main(): Promise<void> {
  const db = createDataSource(loadConfig());
  await db.initialize();
  try {
    const applied = await db.runMigrations({ transaction: 'each' });
    logger.info({ migrations: applied.map((m) => m.name) }, `applied ${applied.length} migration(s)`);
  } finally {
    await db.destroy();
  }
}

main().catch((err: unknown) => {
  logger.fatal({ err }, 'migration failed');
  process.exitCode = 1;
});
