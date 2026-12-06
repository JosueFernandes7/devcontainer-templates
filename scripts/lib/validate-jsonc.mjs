#!/usr/bin/env node
// Strict JSONC validator: allows comments and trailing commas (as devcontainer.json does),
// rejects everything else. The devcontainer CLI's own parser silently tolerates broken JSON.
import { readFileSync } from 'node:fs';

// Walks the text, calling onCode for every character outside strings and comments.
function scan(text, onCode) {
  let out = '';
  let i = 0;
  while (i < text.length) {
    const ch = text[i];
    const next = text[i + 1];
    if (ch === '"') {
      let j = i + 1;
      while (j < text.length && text[j] !== '"') j += text[j] === '\\' ? 2 : 1;
      out += text.slice(i, j + 1);
      i = j + 1;
    } else if (ch === '/' && next === '/') {
      while (i < text.length && text[i] !== '\n') i++;
    } else if (ch === '/' && next === '*') {
      const end = text.indexOf('*/', i + 2);
      if (end === -1) throw new SyntaxError('Unterminated block comment');
      i = end + 2;
    } else {
      out += onCode(text, i);
      i++;
    }
  }
  return out;
}

const keepChar = (text, i) => text[i];

const dropTrailingComma = (text, i) => {
  if (text[i] !== ',') return text[i];
  const rest = text.slice(i + 1).trimStart();
  return rest.startsWith('}') || rest.startsWith(']') ? '' : ',';
};

export function parseJsonc(text) {
  const withoutComments = scan(text, keepChar);
  return JSON.parse(scan(withoutComments, dropTrailingComma));
}

let failed = false;
for (const file of process.argv.slice(2)) {
  try {
    parseJsonc(readFileSync(file, 'utf8'));
  } catch (error) {
    console.error(`${file}: ${error.message}`);
    failed = true;
  }
}
process.exit(failed ? 1 : 0);
