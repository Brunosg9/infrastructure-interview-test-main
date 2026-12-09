import type { ErrorRequestHandler } from 'express';
import { ZodError } from 'zod';
import { logger } from './logger';

/** An error whose message is safe to return to the client. */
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

/**
 * Central error handler: maps known errors to 4xx responses and hides the
 * details of unexpected errors (which are logged) behind a generic 500.
 */
export const errorHandler: ErrorRequestHandler = (err: unknown, req, res, next) => {
  if (res.headersSent) {
    next(err);
    return;
  }

  if (err instanceof ZodError) {
    res.status(400).json({
      error: 'Bad Request',
      details: err.issues.map((issue) => ({ path: issue.path.join('.'), message: issue.message })),
    });
    return;
  }

  if (err instanceof HttpError) {
    res.status(err.status).json({ error: err.message });
    return;
  }

  // Errors raised by Express/body-parser carry an HTTP status (e.g. malformed JSON, payload too large).
  const { status, expose, message } = (err ?? {}) as ErrorWithStatus;
  if (typeof status === 'number' && status >= 400 && status < 500) {
    res
      .status(status)
      .json({ error: expose === true && typeof message === 'string' ? message : 'Bad Request' });
    return;
  }

  // req.log is attached by pino-http; fall back to the root logger for routes mounted before it.
  (req.log ?? logger).error({ err }, 'unhandled error');
  res.status(500).json({ error: 'Internal Server Error' });
};
