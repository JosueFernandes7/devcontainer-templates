// devcontainer-template: base config
// Copied by .devcontainer/lint-bootstrap.sh because the project had no ESLint config.
// It now belongs to the project: edit freely (add React/Nest plugins, rules, etc.).
import js from '@eslint/js';
import { defineConfig, globalIgnores } from 'eslint/config';
import eslintConfigPrettier from 'eslint-config-prettier';
import globals from 'globals';
import tseslint from 'typescript-eslint';

export default defineConfig(
  globalIgnores(['dist', 'build', 'coverage', 'node_modules', '.next']),
  js.configs.recommended,
  tseslint.configs.recommended,
  {
    languageOptions: {
      globals: { ...globals.node, ...globals.browser },
    },
  },
  eslintConfigPrettier,
);
