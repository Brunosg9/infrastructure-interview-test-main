import { Router } from 'express';
import type { DataSource } from 'typeorm';
import { logger } from './logger';

const DB_CHECK_TIMEOUT_MS = 1_000;

export interface HealthDeps {
  dataSource: Pick<DataSource, 'query'>;
  isShuttingDown: () => boolean;
}

function withTimeout<T>(promise: Promise<T>, ms: number): Promise<T> {
  let timer: NodeJS.Timeout | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error(`timed out after ${ms}ms`)), ms);
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

// /healthz: process is alive (no DB check, so a DB outage doesn't restart pods).
// /readyz: pod can take traffic (DB reachable and not shutting down).
export function healthRouter({ dataSource, isShuttingDown }: HealthDeps): Router {
  const router = Router();

  router.get('/healthz', (_req, res) => {
    res.json({ status: 'ok' });
  });

  router.get('/readyz', async (_req, res) => {
    if (isShuttingDown()) {
      res.status(503).json({ status: 'shutting_down' });
      return;
    }
    try {
      await withTimeout(dataSource.query('SELECT 1'), DB_CHECK_TIMEOUT_MS);
      res.json({ status: 'ok' });
    } catch (err) {
      logger.warn({ err }, 'readiness check failed');
      res.status(503).json({ status: 'database_unavailable' });
    }
  });

  return router;
}
