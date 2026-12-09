import 'reflect-metadata';
import { DataSource } from 'typeorm';
import type { Config } from './config';
import { Category } from './entity/Category';
import { Post } from './entity/Post';
import { InitialSchema1733616000000 } from './migration/1733616000000-InitialSchema';

/**
 * Entities and migrations are registered explicitly (no file globs) so the
 * same configuration works for compiled JavaScript, ts-node and tests.
 */
export function createDataSource(config: Config): DataSource {
  return new DataSource({
    type: 'mysql',
    host: config.DB_HOST,
    port: config.DB_PORT,
    username: config.DB_USER,
    password: config.DB_PASSWORD,
    database: config.DB_NAME,
    charset: 'utf8mb4_unicode_ci',
    poolSize: config.DB_POOL_SIZE,
    connectTimeout: config.DB_CONNECT_TIMEOUT_MS,
    entities: [Post, Category],
    migrations: [InitialSchema1733616000000],
    // Schema changes only happen through reviewed, versioned migrations.
    synchronize: false,
    migrationsRun: false,
    logging: ['error', 'warn', 'migration'],
  });
}
