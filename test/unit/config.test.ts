import { loadConfig } from '../../src/config';

const validEnv = {
  DB_HOST: 'db',
  DB_USER: 'posts',
  DB_PASSWORD: 's3cret',
  DB_NAME: 'posts',
};

describe('loadConfig', () => {
  it('applies production-safe defaults', () => {
    const config = loadConfig(validEnv);
    expect(config).toMatchObject({
      NODE_ENV: 'production',
      PORT: 3000,
      DB_PORT: 3306,
      DB_POOL_SIZE: 10,
      LOG_LEVEL: 'info',
    });
  });

  it('coerces numeric variables', () => {
    expect(loadConfig({ ...validEnv, PORT: '8080', DB_POOL_SIZE: '25' })).toMatchObject({
      PORT: 8080,
      DB_POOL_SIZE: 25,
    });
  });

  it('fails fast listing every missing variable', () => {
    expect(() => loadConfig({})).toThrow(/DB_HOST.*DB_USER.*DB_PASSWORD.*DB_NAME/);
  });

  it('never includes secret values in error messages', () => {
    let message = '';
    try {
      loadConfig({ ...validEnv, PORT: 'not-a-port', DB_PASSWORD: 'super-secret' });
    } catch (err) {
      message = (err as Error).message;
    }
    expect(message).toContain('PORT');
    expect(message).not.toContain('super-secret');
  });
});
