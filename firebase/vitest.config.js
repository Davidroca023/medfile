import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['test/**/*.test.js'],
    // Los tests comparten el mismo emulador: se ejecutan uno tras otro.
    fileParallelism: false,
    testTimeout: 15000,
    hookTimeout: 30000,
  },
});
