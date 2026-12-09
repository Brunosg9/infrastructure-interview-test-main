import 'reflect-metadata';
import { createApp } from './app';
import { loadConfig } from './config';
import { createDataSource } from './data-source';
import { logger } from './logger';

async function main(): Promise<void> {
  const config = loadConfig();
  const db = createDataSource(config);
  await db.initialize(); // fail fast if the DB is unreachable

  let shuttingDown = false;
  const app = createApp({ dataSource: db, isShuttingDown: () => shuttingDown });

  const server = app.listen(config.PORT, (err?: Error) => {
    if (err) {
      logger.fatal({ err }, 'failed to bind HTTP port');
      process.exit(1);
    }
    logger.info({ port: config.PORT }, 'posts-api listening');
  });

  // Must be longer than the proxy idle timeout to avoid sporadic 502s.
  server.keepAliveTimeout = 65_000;
  server.headersTimeout = 66_000;

  const shutdown = (signal: NodeJS.Signals): void => {
    if (shuttingDown) return;
    shuttingDown = true;
    logger.info({ signal }, 'shutting down');

    const timer = setTimeout(() => {
      logger.error('shutdown timed out');
      process.exit(1);
    }, config.SHUTDOWN_TIMEOUT_MS);
    timer.unref();

    server.close((closeErr) => {
      db.destroy()
        .catch((err: unknown) => logger.error({ err }, 'error closing database pool'))
        .finally(() => {
          logger.info('shutdown complete');
          process.exit(closeErr ? 1 : 0);
        });
    });
    server.closeIdleConnections();
  };

  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}

main().catch((err: unknown) => {
  logger.fatal({ err }, 'failed to start');
  process.exit(1);
});
