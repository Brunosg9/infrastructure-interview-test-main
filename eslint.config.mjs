import eslint from '@eslint/js';
import prettier from 'eslint-config-prettier';
import tseslint from 'typescript-eslint';

export default tseslint.config(
  { ignores: ['dist/', 'coverage/', 'node_modules/', 'charts/', 'terraform/', '*.config.js'] },
  eslint.configs.recommended,
  ...tseslint.configs.recommended,
  {
    // k6 scripts run in the k6 JavaScript runtime, which provides these globals.
    files: ['tests/load/**/*.js'],
    languageOptions: {
      sourceType: 'module',
      globals: { __ENV: 'readonly', __VU: 'readonly', __ITER: 'readonly' },
    },
  },
  prettier,
);
