import type { RequestHandler } from 'express';
import { collectDefaultMetrics, Histogram, Registry } from 'prom-client';

export const registry = new Registry();
collectDefaultMetrics({ register: registry });

const duration = new Histogram({
  name: 'http_request_duration_seconds',
  help: 'Duration of HTTP requests in seconds',
  labelNames: ['method', 'route', 'status_code'] as const,
  buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
  registers: [registry],
});

// Label by route template (/posts/:id), not raw URL, to keep cardinality low.
export const httpMetrics: RequestHandler = (req, res, next) => {
  const end = duration.startTimer();
  res.on('finish', () => {
    const route = req.route
      ? `${req.baseUrl}${req.route.path as string}`.replace(/\/$/, '') || '/'
      : 'unmatched';
    end({ method: req.method, route, status_code: String(res.statusCode) });
  });
  next();
};
