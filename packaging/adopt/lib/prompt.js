'use strict';
// prompt.js — the one place this package asks a question.
//
// Only `update-bootstrap` uses it. `init` NEVER reads stdin: a plan presents the
// decisions, flags make them, the apply executes exactly that, and
// tests/contract/test_adopt_rules.sh pins that bin/logicloom.js, lib/apply.js and
// lib/claude-md.js contain no prompt. That is why this lives in its own file.

// A yes/no prompt, only when a person is at the terminal. Anything else — a pipe,
// CI, an agent without a pty — gets no prompt and the safe default (no), with the
// flag that would say yes named in the report.
//
// CTRL-C is a "no" that ALSO says "stop": the returned function carries a
// `cancelled` flag the caller reads after every answer. Without it a Ctrl-C was
// indistinguishable from typing n, and the run went on to the next question and
// to a success exit. The flag is how update-bootstrap.js turns it into a
// non-zero exit with a message. (readline swallows SIGINT when it has a listener
// and puts the terminal in raw mode, so the signal is never delivered to the
// process: the 'SIGINT' event is the only place a Ctrl-C can be seen.)
function ttyAsk() {
  if (!(process.stdin.isTTY && process.stdout.isTTY)) return null;
  return makeAsk(process.stdin, process.stdout);
}

function makeAsk(input, output) {
  const readline = require('node:readline');
  const ask = (question) => new Promise((resolve) => {
    const rl = readline.createInterface({ input, output });
    let settled = false;
    const settle = (v) => { if (!settled) { settled = true; resolve(v); } };
    rl.question(`\n  ${question} [y/N] `, (ans) => { settle(/^\s*y(es)?\s*$/i.test(ans)); rl.close(); });
    rl.on('SIGINT', () => { ask.cancelled = true; settle(false); output.write('\n'); rl.close(); });
    rl.on('close', () => settle(false)); // end of input with no answer is a no
  });
  ask.cancelled = false;
  return ask;
}

module.exports = { ttyAsk, makeAsk };
