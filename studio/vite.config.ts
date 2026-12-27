import { defineConfig } from 'vite';

// The figures' files are served from models/. Exercises live one folder up, at the root of the repo.
export default defineConfig({
  publicDir: 'models',
  // Dependencies load as they are, so several renders can run at once without sharing a cache.
  optimizeDeps: { noDiscovery: true },
  server: { fs: { allow: ['..'] } },
});
