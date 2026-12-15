// Schema tests: runs supabase/schema.sql on PGlite (Postgres in Node) and
// checks RLS, triggers and functions with real role switching.
//   cd tool/schema_tests && npm ci && npm test
import { PGlite } from '@electric-sql/pglite';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import assert from 'node:assert/strict';

const here = path.dirname(fileURLToPath(import.meta.url));
const stubs = readFileSync(path.join(here, 'stubs.sql'), 'utf8');
const schema = readFileSync(process.env.SCHEMA_FILE ?? path.join(here, '../../supabase/schema.sql'), 'utf8');

const db = new PGlite();
await db.exec(stubs);
await db.exec(schema);

// ── helpers ──────────────────────────────────────────────────────────────
async function asRole(role, uid, fn) {
  await db.exec(`set role ${role}`);
  await db.query(`select set_config('request.jwt.claim.sub', $1, false)`, [uid ?? '']);
  try {
    return await fn();
  } finally {
    await db.exec(`reset role`);
    await db.query(`select set_config('request.jwt.claim.sub', '', false)`);
  }
}
const as = (uid, fn) => asRole('authenticated', uid, fn);
const q = async (sql, params = []) => (await db.query(sql, params)).rows;

async function denied(promise, pattern = /permission denied|row-level security|violates|not a member|not signed in|invalid|not found|cannot|only/i) {
  try {
    await promise;
  } catch (e) {
    assert.match(String(e.message), pattern, `unexpected error: ${e.message}`);
    return;
  }
  assert.fail('expected the statement to be rejected, but it succeeded');
}

let n = 0;
async function user({ email, anon = false, meta = {} } = {}) {
  n++;
  const [r] = await q(
    `insert into auth.users (email, is_anonymous, raw_user_meta_data) values ($1,$2,$3) returning id`,
    [email === undefined && !anon ? `user${n}@example.com` : email ?? null, anon, JSON.stringify(meta)],
  );
  return r.id;
}
const startChat = (me, other) => as(me, async () => (await q(`select start_chat($1) id`, [other]))[0].id);
const send = (me, conv, body) =>
  as(me, async () => (await q(`insert into messages (conversation_id, sender_id, body) values ($1,$2,$3) returning id`, [conv, me, body]))[0].id);

const tests = [];
const test = (name, fn) => tests.push([name, fn]);

// ── schema basics ────────────────────────────────────────────────────────
test('schema.sql is idempotent (can be re-run)', async () => {
  await db.exec(schema);
});

test('realtime publication includes messages, receipts, members', async () => {
  const rows = await q(`select tablename from pg_publication_tables where pubname='supabase_realtime' and schemaname='public'`);
  const names = rows.map((r) => r.tablename);
  for (const t of ['messages', 'receipts', 'members']) assert.ok(names.includes(t), `${t} missing`);
});

test('RLS is enabled on every table', async () => {
  const rows = await q(`select relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relkind='r' and not c.relrowsecurity`);
  assert.deepEqual(rows, []);
});

// ── signup trigger ───────────────────────────────────────────────────────
test('signup creates a profile from the email prefix', async () => {
  const id = await user({ email: 'maya.k@example.com' });
  const [p] = await q(`select display_name, is_guest from profiles where id=$1`, [id]);
  assert.equal(p.display_name, 'maya.k');
  assert.equal(p.is_guest, false);
});

test('signup uses display_name metadata when given', async () => {
  const id = await user({ email: 'x@example.com', meta: { display_name: '  Maya K  ' } });
  assert.equal((await q(`select display_name from profiles where id=$1`, [id]))[0].display_name, 'Maya K');
});

test('guest (anonymous) signup creates a guest profile', async () => {
  const id = await user({ anon: true, email: null });
  const [p] = await q(`select display_name, is_guest from profiles where id=$1`, [id]);
  assert.equal(p.is_guest, true);
  assert.match(p.display_name, /^Guest [0-9a-f]{4}$/);
});

test('long display names are truncated to 40 chars', async () => {
  const id = await user({ email: 'a@example.com', meta: { display_name: 'x'.repeat(200) } });
  assert.equal((await q(`select display_name from profiles where id=$1`, [id]))[0].display_name.length, 40);
});

test('upgrading a guest to a real account clears is_guest', async () => {
  const id = await user({ anon: true, email: null });
  await db.query(`update auth.users set is_anonymous=false, email='real@example.com' where id=$1`, [id]);
  assert.equal((await q(`select is_guest from profiles where id=$1`, [id]))[0].is_guest, false);
});

// ── profiles ─────────────────────────────────────────────────────────────
test('signed-in users can read profiles; anon role cannot', async () => {
  const a = await user();
  const rows = await as(a, () => q(`select id from profiles`));
  assert.ok(rows.length >= 1);
  await denied(asRole('anon', null, () => q(`select * from profiles`)));
});

test('users can rename themselves but not others, and cannot flip is_guest', async () => {
  const a = await user(), b = await user();
  await as(a, () => q(`update profiles set display_name='Renamed' where id=$1`, [a]));
  assert.equal((await q(`select display_name from profiles where id=$1`, [a]))[0].display_name, 'Renamed');

  await as(a, () => q(`update profiles set display_name='Hacked' where id=$1`, [b]));
  assert.notEqual((await q(`select display_name from profiles where id=$1`, [b]))[0].display_name, 'Hacked');

  await denied(as(a, () => q(`update profiles set is_guest=true where id=$1`, [a])));
  await denied(as(a, () => q(`update profiles set display_name='' where id=$1`, [a])));
});

// ── start_chat ───────────────────────────────────────────────────────────
test('start_chat is idempotent and symmetric', async () => {
  const a = await user(), b = await user();
  const c1 = await startChat(a, b);
  const c2 = await startChat(a, b);
  const c3 = await startChat(b, a);
  assert.equal(c1, c2);
  assert.equal(c1, c3);
  assert.equal((await q(`select count(*)::int n from members where conversation_id=$1`, [c1]))[0].n, 2);
  assert.equal((await q(`select count(*)::int n from conversations`)).length, 1);
});

test('start_chat rejects self, unknown users and signed-out callers', async () => {
  const a = await user();
  await denied(startChat(a, a));
  await denied(startChat(a, '00000000-0000-0000-0000-000000000000'));
  await denied(asRole('authenticated', null, () => q(`select start_chat($1)`, [a])), /not signed in/);
  await denied(asRole('anon', null, () => q(`select start_chat($1)`, [a])));
});

test('different pairs get different conversations', async () => {
  const a = await user(), b = await user(), c = await user();
  assert.notEqual(await startChat(a, b), await startChat(a, c));
});

// ── RLS: isolation ───────────────────────────────────────────────────────
async function trio() {
  const a = await user(), b = await user(), c = await user();
  const conv = await startChat(a, b);
  const m1 = await send(a, conv, 'hello from a');
  const m2 = await send(b, conv, 'hello from b');
  return { a, b, c, conv, m1, m2 };
}

test('members see their conversation, messages and co-members', async () => {
  const { a, b, conv } = await trio();
  for (const u of [a, b]) {
    assert.equal((await as(u, () => q(`select * from conversations where id=$1`, [conv]))).length, 1);
    assert.equal((await as(u, () => q(`select * from messages where conversation_id=$1`, [conv]))).length, 2);
    assert.equal((await as(u, () => q(`select * from members where conversation_id=$1`, [conv]))).length, 2);
  }
});

test('an outsider sees nothing of someone else\'s chat', async () => {
  const { c, conv } = await trio();
  assert.equal((await as(c, () => q(`select * from conversations where id=$1`, [conv]))).length, 0);
  assert.equal((await as(c, () => q(`select * from messages where conversation_id=$1`, [conv]))).length, 0);
  assert.equal((await as(c, () => q(`select * from members where conversation_id=$1`, [conv]))).length, 0);
  assert.equal((await as(c, () => q(`select * from my_chats()`))).length, 0);
});

test('an outsider cannot post into someone else\'s chat', async () => {
  const { c, conv } = await trio();
  await denied(as(c, () => q(`insert into messages (conversation_id, sender_id, body) values ($1,$2,'spam')`, [conv, c])));
});

test('you cannot send as another user', async () => {
  const { a, b, conv } = await trio();
  await denied(as(a, () => q(`insert into messages (conversation_id, sender_id, body) values ($1,$2,'forged')`, [conv, b])));
});

test('messages cannot be edited or deleted by clients', async () => {
  const { a, conv, m1 } = await trio();
  await denied(as(a, () => q(`update messages set body='edited' where id=$1`, [m1])));
  await denied(as(a, () => q(`delete from messages where id=$1`, [m1])));
  assert.equal((await q(`select body from messages where id=$1`, [m1]))[0].body, 'hello from a');
});

test('empty and oversized messages are rejected', async () => {
  const { a, conv } = await trio();
  await denied(send(a, conv, ''));
  await denied(send(a, conv, 'x'.repeat(4001)));
});

// ── RLS: cannot join other chats ─────────────────────────────────────────
test('an outsider cannot join a chat by inserting into members', async () => {
  const { c, conv } = await trio();
  await denied(as(c, () => q(`insert into members (conversation_id, user_id) values ($1,$2)`, [conv, c])));
});

test('an outsider cannot join by rewriting their own membership row', async () => {
  const { a, b, c, conv } = await trio();
  const own = await startChat(c, await user());
  // With and without a WHERE clause: Postgres only applies SELECT policies to the
  // new row when the statement reads columns, so the bare form is the dangerous one.
  await denied(as(c, () => q(`update members set conversation_id=$1 where user_id=$2`, [conv, c])));
  await denied(as(c, () => q(`update members set conversation_id=$1`, [conv])));
  assert.equal((await q(`select count(*)::int n from members where conversation_id=$1`, [conv]))[0].n, 2);
  assert.equal((await as(c, () => q(`select * from messages where conversation_id=$1`, [conv]))).length, 0);
  // and nobody can add themselves via a direct conversation insert either
  await denied(as(c, () => q(`insert into conversations default values`)));
  assert.ok(own && a && b);
});

test('members cannot be removed or edited by clients', async () => {
  const { a, conv } = await trio();
  await denied(as(a, () => q(`delete from members where conversation_id=$1`, [conv])));
  await denied(as(a, () => q(`update members set last_read_at=now() where conversation_id=$1`, [conv])));
});

// ── receipts ─────────────────────────────────────────────────────────────
test('clients cannot write receipts directly (no faking read)', async () => {
  const { a, b, conv, m1 } = await trio();
  await denied(as(b, () => q(`insert into receipts (message_id, user_id, status) values ($1,$2,'read')`, [m1, b])));
  await denied(as(a, () => q(`insert into receipts (message_id, user_id, status) values ($1,$2,'read')`, [m1, b])));
  assert.ok(conv);
});

test('mark_delivered then mark_read produce receipts the sender can see', async () => {
  const { a, b, conv, m1 } = await trio();
  await as(b, () => q(`select mark_delivered($1)`, [conv]));
  let r = await as(a, () => q(`select user_id, status from receipts where message_id=$1`, [m1]));
  assert.deepEqual(r, [{ user_id: b, status: 'delivered' }]);

  await as(b, () => q(`select mark_read($1)`, [conv]));
  r = await as(a, () => q(`select user_id, status from receipts where message_id=$1`, [m1]));
  assert.deepEqual(r, [{ user_id: b, status: 'read' }]);
});

test('a later mark_delivered never downgrades read', async () => {
  const { b, conv, m1 } = await trio();
  await as(b, () => q(`select mark_read($1)`, [conv]));
  await as(b, () => q(`select mark_delivered($1)`, [conv]));
  assert.equal((await q(`select status from receipts where message_id=$1 and user_id=$2`, [m1, b]))[0].status, 'read');
});

test('you never get receipts for your own messages', async () => {
  const { a, b, conv, m1, m2 } = await trio();
  await as(a, () => q(`select mark_read($1)`, [conv]));
  await as(a, () => q(`select mark_delivered()`));
  const rows = await q(`select message_id, user_id from receipts`);
  assert.ok(!rows.some((r) => r.user_id === a && r.message_id === m1), 'receipt for own message');
  assert.ok(rows.some((r) => r.user_id === a && r.message_id === m2));
  assert.ok(b);
});

test('outsiders cannot read receipts, mark_read or mark_delivered a foreign chat', async () => {
  const { a, b, c, conv, m1 } = await trio();
  await as(b, () => q(`select mark_read($1)`, [conv]));
  assert.equal((await as(c, () => q(`select * from receipts`))).length, 0);
  await denied(as(c, () => q(`select mark_read($1)`, [conv])), /not a member/);
  await as(c, () => q(`select mark_delivered($1)`, [conv]));
  assert.equal((await q(`select * from receipts where user_id=$1`, [c])).length, 0);
  assert.ok(a && m1);
});

test('signed-out callers cannot use the functions', async () => {
  const { conv } = await trio();
  await denied(asRole('anon', null, () => q(`select mark_read($1)`, [conv])));
  await denied(asRole('anon', null, () => q(`select my_chats()`)));
});

// ── my_chats and unread counts ───────────────────────────────────────────
test('my_chats shows partner, last message and unread count; mark_read clears it', async () => {
  const { a, b, conv } = await trio();
  await send(a, conv, 'second from a');
  const [rowB] = await as(b, () => q(`select * from my_chats()`));
  assert.equal(rowB.conversation_id, conv);
  assert.equal(rowB.other_id, a);
  assert.equal(rowB.last_body, 'second from a');
  assert.equal(rowB.unread, 2); // b has read nothing of a's two messages

  await as(b, () => q(`select mark_read($1)`, [conv]));
  assert.equal((await as(b, () => q(`select unread from my_chats()`)))[0].unread, 0);

  await send(a, conv, 'third');
  assert.equal((await as(b, () => q(`select unread from my_chats()`)))[0].unread, 1);
  // sender's own messages never count as unread for them
  assert.equal((await as(a, () => q(`select unread from my_chats()`)))[0].unread, 1); // b's earlier msg
});

test('my_chats only lists your own conversations, newest first', async () => {
  const a = await user(), b = await user(), c = await user();
  const ab = await startChat(a, b);
  const ac = await startChat(a, c);
  await send(a, ab, 'older');
  await new Promise((r) => setTimeout(r, 15));
  await send(a, ac, 'newer');
  const rows = await as(a, () => q(`select conversation_id from my_chats()`));
  assert.deepEqual(rows.map((r) => r.conversation_id), [ac, ab]);
  assert.equal((await as(b, () => q(`select * from my_chats()`))).length, 1);
});

test('sending a message bumps conversations.last_message_at', async () => {
  const a = await user(), b = await user();
  const conv = await startChat(a, b);
  const before = (await q(`select last_message_at t from conversations where id=$1`, [conv]))[0].t;
  await new Promise((r) => setTimeout(r, 15));
  await send(a, conv, 'ping');
  const after = (await q(`select last_message_at t from conversations where id=$1`, [conv]))[0].t;
  assert.ok(after > before);
});

// GROUP_TESTS_PLACEHOLDER

// ── run ──────────────────────────────────────────────────────────────────
let failed = 0;
for (const [name, fn] of tests) {
  try {
    await fn();
    console.log(`  ok   ${name}`);
  } catch (e) {
    failed++;
    console.log(`  FAIL ${name}\n       ${String(e.message).split('\n').join('\n       ')}`);
  }
}
console.log(`\n${tests.length - failed}/${tests.length} schema tests passed`);
process.exit(failed ? 1 : 0);
