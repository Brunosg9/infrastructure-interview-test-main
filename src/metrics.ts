import type { RequestHandler } from 'express';
import { collectDefaultMetrics, Histogram, Registry } from 'prom-client';

export const registry = new Registry();
collectDefaultMetrics({ register: registry });

const httpRequestDuration = new Histogram({
  name: 'http_request_duration_seconds',
  help: 'Duration of HTTP requests in seconds',
  labelNames: ['method', 'route', 'status_code'] as const,
  buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
  registers: [registry],
});

/**
 * Records request latency per route template (e.g. `/posts/:id`), never per
 * raw URL, to keep label cardinality bounded.
 */
export const httpMetrics: RequestHandler = (req, res, next) => {
  const stopTimer = httpRequestDuration.startTimer();
  res.on('finish', () => {
    const route = req.route
      ? `${req.baseUrl}${req.route.path as string}`.replace(/\/$/, '') || '/'
      : 'unmatched';
    stopTimer({ method: req.method, route, status_code: String(res.statusCode) });
  });
  next();
};
