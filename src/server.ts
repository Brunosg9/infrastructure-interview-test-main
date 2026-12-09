import 'reflect-metadata';
import { createApp } from './app';
import { loadConfig } from './config';
import { createDataSource } from './data-source';
import { logger } from './logger';

async function main(): Promise<void> {
  const config = loadConfig();
  const dataSource = createDataSource(config);

  // Fail fast: if the database is unreachable at startup the process exits
  // with a non-zero code and Kubernetes restarts it with back-off.
  await dataSource.initialize();

  let shuttingDown = false;
  const app = createApp({ dataSource, isShuttingDown: () => shuttingDown });

  const server = app.listen(config.PORT, (err?: Error) => {
    if (err) {
      logger.fatal({ err }, 'failed to bind HTTP port');
      process.exit(1);
    }
    logger.info({ port: config.PORT }, 'posts-api listening');
  });

  // Keep-alive must outlive the idle timeout of the proxy in front of us,
  // otherwise the proxy may reuse a connection we just closed (sporadic 502s).
  server.keepAliveTimeout = 65_000;
  server.headersTimeout = 66_000;

  const shutdown = (signal: NodeJS.Signals): void => {
    if (shuttingDown) return;
    shuttingDown = true;
    logger.info({ signal }, 'shutdown started: draining in-flight requests');

    const forceExit = setTimeout(() => {
      logger.error('shutdown timed out, forcing exit');
      process.exit(1);
    }, config.SHUTDOWN_TIMEOUT_MS);
    forceExit.unref();

    server.close((closeErr) => {
      dataSource
        .destroy()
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
