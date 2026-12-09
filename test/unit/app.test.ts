import request from 'supertest';
import type { DataSource } from 'typeorm';
import { createApp } from '../../src/app';
import { logger } from '../../src/logger';

logger.level = 'silent';

function buildApp(overrides: { query?: jest.Mock; shuttingDown?: boolean } = {}) {
  const repository = {
    find: jest.fn().mockResolvedValue([{ id: 1, title: 't', text: 'x', categories: [] }]),
    findOne: jest.fn().mockResolvedValue(null),
    create: jest.fn((input: object) => input),
    save: jest.fn(async (post: object) => ({ id: 10, ...post })),
  };
  const dataSource = {
    getRepository: () => repository,
    query: overrides.query ?? jest.fn().mockResolvedValue([{ 1: 1 }]),
  } as unknown as DataSource;
  const app = createApp({ dataSource, isShuttingDown: () => overrides.shuttingDown ?? false });
  return { app, repository };
}

describe('operational endpoints', () => {
  it('GET /healthz does not touch the database', async () => {
    const query = jest.fn();
    await request(buildApp({ query }).app).get('/healthz').expect(200, { status: 'ok' });
    expect(query).not.toHaveBeenCalled();
  });

  it('GET /readyz is ready when the database answers', async () => {
    await request(buildApp().app).get('/readyz').expect(200);
  });

  it('GET /readyz is not ready when the database fails', async () => {
    const query = jest.fn().mockRejectedValue(new Error('ECONNREFUSED'));
    await request(buildApp({ query }).app).get('/readyz').expect(503);
  });

  it('GET /readyz is not ready while shutting down', async () => {
    await request(buildApp({ shuttingDown: true }).app)
      .get('/readyz')
      .expect(503);
  });

  it('GET /metrics exposes Prometheus metrics', async () => {
    const res = await request(buildApp().app).get('/metrics').expect(200);
    expect(res.text).toContain('process_cpu_user_seconds_total');
  });
});

describe('posts endpoints', () => {
  it('GET /posts paginates with defaults', async () => {
    const { app, repository } = buildApp();
    await request(app).get('/posts').expect(200);
    expect(repository.find).toHaveBeenCalledWith(expect.objectContaining({ take: 20, skip: 0 }));
  });

  it('GET /posts rejects an invalid page size', async () => {
    await request(buildApp().app).get('/posts?limit=1000').expect(400);
  });

  it('GET /posts/:id returns 404 for an unknown post', async () => {
    await request(buildApp().app).get('/posts/123').expect(404, { error: 'Post not found' });
  });

  it('GET /posts/:id returns 400 for a non numeric id', async () => {
    await request(buildApp().app).get('/posts/abc').expect(400);
  });

  it('POST /posts creates a post and returns its location', async () => {
    const res = await request(buildApp().app)
      .post('/posts')
      .send({ title: 'Hello', text: 'World', categories: [{ name: 'news' }] })
      .expect(201);
    expect(res.headers.location).toBe('/posts/10');
    expect(res.body).toMatchObject({ id: 10, title: 'Hello' });
  });

  it('POST /posts validates the payload', async () => {
    const res = await request(buildApp().app).post('/posts').send({ text: 'no title' }).expect(400);
    expect(res.body.details[0].path).toBe('title');
  });

  it('POST /posts rejects malformed JSON without leaking internals', async () => {
    await request(buildApp().app)
      .post('/posts')
      .set('Content-Type', 'application/json')
      .send('{"title":')
      .expect(400);
  });

  it('returns a generic 500 for unexpected errors', async () => {
    const { app, repository } = buildApp();
    repository.find.mockRejectedValue(new Error('connection lost to 10.0.0.5'));
    const res = await request(app).get('/posts').expect(500);
    expect(res.body).toEqual({ error: 'Internal Server Error' });
  });

  it('returns 404 for unknown routes', async () => {
    await request(buildApp().app).get('/nope').expect(404);
  });

  it('sets security headers', async () => {
    const res = await request(buildApp().app).get('/healthz');
    expect(res.headers['x-content-type-options']).toBe('nosniff');
    expect(res.headers['x-powered-by']).toBeUndefined();
  });
});
