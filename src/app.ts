import express, { type Express } from 'express';
import helmet from 'helmet';
import { pinoHttp } from 'pino-http';
import type { DataSource } from 'typeorm';
import { errorHandler } from './errors';
import { healthRouter } from './health.router';
import { logger } from './logger';
import { httpMetrics, registry } from './metrics';
import { postsRouter } from './posts/posts.router';

export interface AppDeps {
  dataSource: DataSource;
  isShuttingDown: () => boolean;
}

export function createApp({ dataSource, isShuttingDown }: AppDeps): Express {
  const app = express();

  app.use(helmet());

  // Internal endpoints first: not logged, not measured, not routed by the gateway.
  app.use(healthRouter({ dataSource, isShuttingDown }));
  app.get('/metrics', async (_req, res) => {
    res.type(registry.contentType).send(await registry.metrics());
  });

  app.use(
    pinoHttp({
      logger,
      serializers: {
        req: (req: { id: unknown; method: string; url: string }) => ({
          id: req.id,
          method: req.method,
          url: req.url,
        }),
        res: (res: { statusCode: number }) => ({ statusCode: res.statusCode }),
      },
      customLogLevel: (_req, res, err) =>
        err || res.statusCode >= 500 ? 'error' : res.statusCode >= 400 ? 'warn' : 'info',
    }),
  );
  app.use(httpMetrics);
  app.use(express.json({ limit: '100kb' }));

  app.use('/posts', postsRouter(dataSource));

  app.use((_req, res) => {
    res.status(404).json({ error: 'Not Found' });
  });
  app.use(errorHandler);

  return app;
}
