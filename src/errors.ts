import type { ErrorRequestHandler } from 'express';
import { ZodError } from 'zod';
import { logger } from './logger';

export class HttpError extends Error {
  constructor(
    public readonly status: number,
    message: string,
  ) {
    super(message);
    this.name = 'HttpError';
  }
}

interface ErrorWithStatus {
  status?: unknown;
  expose?: unknown;
  message?: unknown;
}

export const errorHandler: ErrorRequestHandler = (err: unknown, req, res, next) => {
  if (res.headersSent) {
    next(err);
    return;
  }

  if (err instanceof ZodError) {
    res.status(400).json({
      error: 'Bad Request',
      details: err.issues.map((i) => ({ path: i.path.join('.'), message: i.message })),
    });
    return;
  }

  if (err instanceof HttpError) {
    res.status(err.status).json({ error: err.message });
    return;
  }

  // Express/body-parser errors (invalid JSON, payload too large).
  const { status, expose, message } = (err ?? {}) as ErrorWithStatus;
  if (typeof status === 'number' && status >= 400 && status < 500) {
    res
      .status(status)
      .json({ error: expose === true && typeof message === 'string' ? message : 'Bad Request' });
    return;
  }

  (req.log ?? logger).error({ err }, 'unhandled error');
  res.status(500).json({ error: 'Internal Server Error' });
};
