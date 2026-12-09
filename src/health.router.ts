import { Router } from 'express';
import type { DataSource } from 'typeorm';
import { logger } from './logger';

const READINESS_DB_TIMEOUT_MS = 1_000;

export interface HealthDependencies {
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

/**
 * - /healthz (liveness): the process is up and the event loop responds.
 *   Deliberately has no dependencies, so a database outage never makes
 *   Kubernetes restart every pod.
 * - /readyz (readiness): the pod can serve traffic right now. Fails while
 *   shutting down (so it is removed from load balancing) or when the
 *   database is unreachable.
 */
export function healthRouter({ dataSource, isShuttingDown }: HealthDependencies): Router {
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
      await withTimeout(dataSource.query('SELECT 1'), READINESS_DB_TIMEOUT_MS);
      res.json({ status: 'ok' });
    } catch (err) {
      logger.warn({ err }, 'readiness check failed: database unavailable');
      res.status(503).json({ status: 'database_unavailable' });
    }
  });

  return router;
}
