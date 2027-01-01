#!/usr/bin/env node
// Streams one prepared answer in the format Ollama uses, so a demo needs no key, account or model.
// Usage: node scripts/demo/answer-server.mjs [port]
import { createServer } from 'node:http';

const port = Number(process.argv[2] ?? 11499);
const ANSWER = `با سلام،
جلسهٔ فردا ساعت ۱۰ برگزار می‌شود. لطفاً فایل‌ها را تا امشب ارسال بفرمایید.
سپاسگزارم.`;
const FIRST_WORD_MS = 900;
const WORD_MS = 75;

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

createServer(async (request, response) => {
  if (request.url?.endsWith('/api/tags')) {
    response.writeHead(200, { 'content-type': 'application/json' });
    response.end(JSON.stringify({ models: [{ name: 'demo' }] }));
    return;
  }
  if (!request.url?.endsWith('/chat/completions')) {
    response.writeHead(404).end();
    return;
  }
  request.resume();
  response.writeHead(200, { 'content-type': 'text/event-stream' });
  const send = (data) => response.write(`data: ${JSON.stringify(data)}\n\n`);
  await wait(FIRST_WORD_MS);
  for (const word of ANSWER.match(/\S+\s*/g) ?? []) {
    send({ choices: [{ index: 0, delta: { content: word }, finish_reason: null }] });
    await wait(WORD_MS);
  }
  send({ choices: [{ index: 0, delta: {}, finish_reason: 'stop' }] });
  response.end('data: [DONE]\n\n');
}).listen(port, '127.0.0.1', () => console.log(`Prepared answer at http://127.0.0.1:${port}/v1`));
