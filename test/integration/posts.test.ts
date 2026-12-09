/**
 * Integration tests against a real MariaDB. Requires the DB_* variables
 * (see .env.example); `docker compose run --rm test` provides them.
 */
import request from 'supertest';
import type { DataSource } from 'typeorm';
import { createApp } from '../../src/app';
import { loadConfig } from '../../src/config';
import { createDataSource } from '../../src/data-source';
import { logger } from '../../src/logger';

logger.level = 'silent';

let dataSource: DataSource;
let app: ReturnType<typeof createApp>;

beforeAll(async () => {
  dataSource = createDataSource(loadConfig());
  await dataSource.initialize();
  await dataSource.dropDatabase();
  await dataSource.runMigrations();
  app = createApp({ dataSource, isShuttingDown: () => false });
});

afterAll(async () => {
  await dataSource?.destroy();
});

describe('database schema', () => {
  it('migrations are in sync with the entities', async () => {
    const pending = await dataSource.driver.createSchemaBuilder().log();
    expect(pending.upQueries.map((q) => q.query)).toEqual([]);
  });

  it('migrations can be reverted and re-applied', async () => {
    await dataSource.undoLastMigration();
    await dataSource.runMigrations();
    expect(await dataSource.showMigrations()).toBe(false);
  });
});

describe('posts API', () => {
  it('creates, reads and lists posts with categories', async () => {
    const created = await request(app)
      .post('/posts')
      .send({ title: 'Olá, mundo 🌍', text: 'UTF-8 everywhere', categories: [{ name: 'intl' }] })
      .expect(201);

    const fetched = await request(app).get(created.headers.location).expect(200);
    expect(fetched.body).toMatchObject({
      title: 'Olá, mundo 🌍',
      categories: [{ name: 'intl' }],
    });

    const list = await request(app).get('/posts?limit=1').expect(200);
    expect(list.body).toHaveLength(1);
    expect(list.body[0].categories).toHaveLength(1);
  });

  it('paginates results', async () => {
    for (let i = 0; i < 3; i++) {
      await request(app)
        .post('/posts')
        .send({ title: `p${i}`, text: 'x' })
        .expect(201);
    }
    const page = await request(app).get('/posts?limit=2&offset=2').expect(200);
    expect(page.body).toHaveLength(2);
  });

  it('returns 404 for a missing post', async () => {
    await request(app).get('/posts/999999').expect(404);
  });

  it('reports ready when the database is reachable', async () => {
    await request(app).get('/readyz').expect(200);
  });
});
