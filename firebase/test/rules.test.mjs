// What players may and may not do. Run: cd firebase && npm install && npm test
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { readFileSync } from 'fs';
import { doc, setDoc, updateDoc, deleteDoc, getDoc, getDocs, collection, query, where, writeBatch, serverTimestamp as now, Timestamp } from 'firebase/firestore';

const env = await initializeTestEnvironment({ projectId: 'demo-monster-echo', firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'), host: '127.0.0.1', port: 8085 } });
const cache = {};
const db = u => cache[u ?? '-'] ??= (u ? env.authenticatedContext(u) : env.unauthenticatedContext()).firestore();
let pass = 0, fail = 0;
async function t(name, p, ok) {
  try { await (ok ? assertSucceeds(p) : assertFails(p)); pass++; }
  catch (e) { fail++; console.log('FAIL', name, '-', String(e.message).slice(0, 200)); }
}
const old = Timestamp.fromMillis(Date.now() - 3 * 86400e3), day = Math.floor(Date.now() / 86400000);
const admin = f => env.withSecurityRulesDisabled(c => f(c.firestore()));
const rested = u => admin(f => updateDoc(doc(f, 'members/' + u), { lastPostAt: old }));

await admin(async f => {
  for (const [uid, name] of [['alice', 'Alice'], ['bob', 'Bob'], ['carol', 'Carol'], ['leo', 'Boss'], ['bad', 'Baddie'], ['muted', 'Muted'], ['free', 'Free']]) {
    await setDoc(doc(f, 'members/' + uid), { name, createdAt: old, lastPostAt: old, agreedAt: old });
    await setDoc(doc(f, 'names/' + name.toLowerCase()), { uid, name });
  }
  await setDoc(doc(f, 'mods/leo'), { dev: true });
  await setDoc(doc(f, 'mods/free'), {});
  await setDoc(doc(f, 'bans/bad'), { by: 'leo', reason: 'slurs', at: old });
  await setDoc(doc(f, 'bans/muted'), { by: 'leo', reason: 'spam', at: old, until: Timestamp.fromMillis(Date.now() + 3600e3) });
  await setDoc(doc(f, 'bans/free'), { by: 'leo', reason: 'spam', at: old, until: old });
  await setDoc(doc(f, 'friendships/alice_bob'), { members: ['alice', 'bob'], names: { alice: 'Alice', bob: 'Bob' }, since: old });
});

// Signing up
const join = (uid, name, extra = {}, key = name.toLowerCase().replace(/[ _]/g, '')) => {
  const b = writeBatch(db(uid));
  b.set(doc(db(uid), 'names/' + key), { uid, name });
  b.set(doc(db(uid), 'members/' + uid), { name, createdAt: now(), lastPostAt: now(), agreedAt: now(), ...extra });
  return b.commit();
};
await t('join', join('dan', 'Dan_99'), true);
await t('name taken', join('eve', 'Alice'), false);
await t('name taken in other case', join('eve', 'ALICE'), false);
await t('bad name', join('eve', 'xx'), false);
await t('name with a space', join('fay', 'Fay the Great'), true);
await t('lookalike without spaces', join('eve', 'FayTheGreat'), false);
await t('lookalike with underscores', join('eve', 'fay_the great'), false);
await t('wrong key for the name', join('eve', 'Fay the Great', {}, 'fay the great'), false);
await t('two spaces', join('eve', 'Eve  Lyn'), false);
await t('space at the end', join('eve', 'Evelyn '), false);
await t('rude name with a space', join('eve', 'big bitch'), false);
await t('rude name with an underscore', join('eve', 'big_bitch'), false);
await t('staff name with spaces', join('eve', 'Echo Assistant'), false);
await t('21 letters', join('eve', 'abcdefghij abcdefghij'), false);
await t('rude name', join('eve', 'bitch'), false);
await t('staff name', join('eve', 'EchoAssistant1'), false);
await t('making yourself special', join('eve', 'Evelyn', { mod: true }), false);
await t('someone else\'s member', setDoc(doc(db('eve'), 'members/zed'), { name: 'Zed', createdAt: now(), lastPostAt: now(), agreedAt: now() }), false);
await t('member without a name entry', setDoc(doc(db('eve'), 'members/eve'), { name: 'Evelyn', createdAt: now(), lastPostAt: now(), agreedAt: now() }), false);
await t('making yourself a mod', setDoc(doc(db('alice'), 'mods/alice'), {}), false);
await t('renaming yourself', updateDoc(doc(db('alice'), 'members/alice'), { name: 'Boss' }), false);
await t('signed out reads nothing', getDoc(doc(db(null), 'members/alice')), false);
await t('listing every member', getDocs(collection(db('alice'), 'members')), false);

// Posting
const NAMES = { alice: 'Alice', bob: 'Bob', carol: 'Carol', leo: 'Boss', bad: 'Baddie', muted: 'Muted', free: 'Free' };
const post = (uid, where_, text, extra = {}, id = Math.random().toString(36).slice(2), stamp = true) => {
  const b = writeBatch(db(uid));
  b.set(doc(db(uid), `${where_}/messages/${id}`), { uid, name: NAMES[uid], text, ts: now(), ...extra });
  if (stamp) b.update(doc(db(uid), 'members/' + uid), { lastPostAt: now() });
  return b.commit();
};
await t('post', post('alice', 'channels/global', 'Hello! My Thornling is a classy assassin', {}, 'm1'), true);
await t('post again right away', post('alice', 'channels/global', 'spam'), false);
await rested('alice');
await t('post without the rate limit stamp', post('alice', 'channels/global', 'sneaky', {}, 'x', false), false);
await t('swearing', post('alice', 'channels/global', 'what the Fuck'), false);
await t('slur over two lines', post('alice', 'channels/global', 'hi\nyou nigger'), false);
await t('too long', post('alice', 'channels/global', 'a'.repeat(501)), false);
await t('empty', post('alice', 'channels/global', ''), false);
await t('as someone else', post('alice', 'channels/global', 'hi', { name: 'Boss' }), false);
await t('extra fields', post('alice', 'channels/global', 'hi', { mod: true }), false);
await t('made-up channel', post('alice', 'channels/secret', 'hi'), false);
await t('announcement by a player', post('alice', 'channels/announcements', 'hi'), false);
await t('announcement by a mod', post('leo', 'channels/announcements', 'New version!'), true);
await t('player posing as the developer', post('bob', 'channels/global', 'hi', { dev: true }), false);
await t('moderator posing as the developer', post('free', 'channels/global', 'hi', { dev: true }), false);
await rested('leo');
await t('the developer', post('leo', 'channels/global', 'hi', { dev: true }), true);
await t('banned', post('bad', 'channels/global', 'hi'), false);
await t('muted', post('muted', 'channels/global', 'hi'), false);
await t('mute is over', post('free', 'channels/global', 'sorry'), true);
await t('editing a message', updateDoc(doc(db('alice'), 'channels/global/messages/m1'), { text: 'changed' }), false);
await t('deleting someone else\'s', deleteDoc(doc(db('bob'), 'channels/global/messages/m1')), false);
await t('reading signed out', getDocs(collection(db(null), 'channels/global/messages')), false);
await t('reading', getDocs(collection(db('bob'), 'channels/global/messages')), true);

// Reports
const flag = (u, flags) => updateDoc(doc(db(u), 'channels/global/messages/m1'), { flags });
await t('flag your own', flag('alice', ['alice']), false);
await t('flag for someone else', flag('bob', ['carol']), false);
await t('three flags at once', flag('bob', ['bob', 'carol', 'dan']), false);
await t('flag', flag('bob', ['bob']), true);
await t('flag twice', flag('bob', ['bob', 'bob']), false);
await t('second person flags', flag('carol', ['bob', 'carol']), true);
await t('player clears flags', flag('dan', []), false);
await t('mod clears flags', flag('leo', []), true);
const report = (u, id, extra = {}) => setDoc(doc(db(u), 'reports/' + id), { by: u, byName: NAMES[u], path: 'channels/global/messages/m1', author: 'alice', authorName: 'Alice', text: 'Hello', reason: 'rude', at: now(), ...extra });
await t('report', report('bob', 'm1_bob'), true);
await t('report twice', report('bob', 'm1_bob'), false);
await t('report as someone else', report('bob', 'm1_carol', { by: 'carol' }), false);
await t('player reads reports', getDocs(collection(db('bob'), 'reports')), false);
await t('mod reads reports', getDocs(collection(db('leo'), 'reports')), true);
await t('mod deletes a message', deleteDoc(doc(db('leo'), 'channels/global/messages/m1')), true);
await t('player bans', setDoc(doc(db('alice'), 'bans/bob'), { by: 'alice', reason: '', at: now() }), false);
await t('mod mutes', setDoc(doc(db('leo'), 'bans/carol'), { by: 'leo', reason: 'spam', at: now(), until: Timestamp.fromMillis(Date.now() + 1e6) }), true);
await t('mod unmutes', deleteDoc(doc(db('leo'), 'bans/carol')), true);
await t('unbanning yourself', deleteDoc(doc(db('bad'), 'bans/bad')), false);
await t('seeing your own ban', getDoc(doc(db('bad'), 'bans/bad')), true);

// Friends
const ask = (a, b, extra = {}) => setDoc(doc(db(a), `friendRequests/${a}_${b}`), { from: a, to: b, fromName: NAMES[a], toName: NAMES[b], at: now(), ...extra });
const accept = (me, them) => { const m = [me, them].sort(); return setDoc(doc(db(me), 'friendships/' + m.join('_')), { members: m, names: { [me]: NAMES[me], [them]: NAMES[them] }, since: now() }); };
await t('friends without asking', accept('alice', 'carol'), false);
await t('ask', ask('alice', 'carol'), true);
await t('ask with a fake name', ask('bob', 'carol', { fromName: 'Boss' }), false);
await t('ask yourself', ask('alice', 'alice'), false);
await t('ask a friend', ask('alice', 'bob'), false);
await t('accept your own request', accept('alice', 'carol'), false);
await t('stranger reads a request', getDoc(doc(db('bob'), 'friendRequests/alice_carol')), false);
await t('accept', accept('carol', 'alice'), true);
await t('block', setDoc(doc(db('bob'), 'members/bob/blocks/carol'), { name: 'Carol' }), true);
await t('ask someone who blocked you', ask('carol', 'bob'), false);
await t('see who blocked you', getDoc(doc(db('carol'), 'members/bob/blocks/carol')), false);

// Private messages
await rested('alice');
await t('message a friend', post('alice', 'friendships/alice_bob', 'psst', {}, 'd1'), true);
await t('friend reads it', getDocs(collection(db('bob'), 'friendships/alice_bob/messages')), true);
await t('stranger reads it', getDocs(collection(db('carol'), 'friendships/alice_bob/messages')), false);
await t('mod reads private messages', getDocs(collection(db('leo'), 'friendships/alice_bob/messages')), false);
await t('stranger writes', post('carol', 'friendships/alice_bob', 'hi'), false);
await t('message a stranger', post('carol', 'friendships/bob_carol', 'hi'), false);

// Gifts
const gift = (from, to, n, extra = {}, id = `${from}_${day}_${n}`) => setDoc(doc(db(from), 'gifts/' + id), { from, to, fromName: NAMES[from], gift: '{"coins":50}', day, n, at: now(), claimed: false, ...extra });
await t('gift a friend', gift('alice', 'bob', 1), true);
await t('same slot again', gift('alice', 'bob', 1), false);
await t('sixth gift', gift('alice', 'bob', 6), false);
await t('tomorrow\'s gift', gift('alice', 'bob', 2, { day: day + 1 }, `alice_${day + 1}_2`), false);
await t('gift a stranger', gift('carol', 'bob', 1), false);
await t('huge gift', gift('alice', 'bob', 2, { gift: 'x'.repeat(2001) }), false);
await t('stranger peeks', getDoc(doc(db('carol'), `gifts/alice_${day}_1`)), false);
await t('my waiting gifts', getDocs(query(collection(db('bob'), 'gifts'), where('to', '==', 'bob'), where('claimed', '==', false))), true);
await t('everyone\'s gifts', getDocs(collection(db('bob'), 'gifts')), false);
await t('sender opens it', updateDoc(doc(db('alice'), `gifts/alice_${day}_1`), { claimed: true }), false);
await t('changing what\'s inside', updateDoc(doc(db('bob'), `gifts/alice_${day}_1`), { claimed: true, gift: '{"coins":9999}' }), false);
await t('open', updateDoc(doc(db('bob'), `gifts/alice_${day}_1`), { claimed: true }), true);
await t('open again', updateDoc(doc(db('bob'), `gifts/alice_${day}_1`), { claimed: true }), false);
await t('close it again', updateDoc(doc(db('bob'), `gifts/alice_${day}_1`), { claimed: false }), false);
await t('delete today\'s to send more', deleteDoc(doc(db('alice'), `gifts/alice_${day}_1`)), false);

// Leaving
await t('unfriend', deleteDoc(doc(db('bob'), 'friendships/alice_bob')), true);
await rested('alice');
await t('message an ex-friend', post('alice', 'friendships/alice_bob', 'hey'), false);
const bye = writeBatch(db('carol'));
bye.delete(doc(db('carol'), 'members/carol')); bye.delete(doc(db('carol'), 'names/carol'));
await t('delete your account', bye.commit(), true);
await t('delete someone\'s account', deleteDoc(doc(db('bob'), 'members/alice')), false);

console.log(`${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
