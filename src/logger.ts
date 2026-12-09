import pino from 'pino';

/**
 * Structured JSON logger. Logs go to stdout and are collected by the
 * cluster's log pipeline; the application never writes log files.
 */
export const logger = pino({
  level: process.env.LOG_LEVEL ?? 'info',
  base: { service: 'posts-api' },
  timestamp: pino.stdTimeFunctions.isoTime,
  redact: ['req.headers.authorization', 'req.headers.cookie', 'res.headers["set-cookie"]'],
});
