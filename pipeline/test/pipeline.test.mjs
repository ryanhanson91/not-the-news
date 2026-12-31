import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, cp, readFile, readdir } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { condense, parseFeed, parseCSV, congressFor, autoTags, clean } from '../lib/util.mjs';
import { upsert, retire, validate, readJSON } from '../lib/feed.mjs';
import * as FR from '../sources/federalRegister.mjs';
import * as CG from '../sources/congress.mjs';
import * as VV from '../sources/voteview.mjs';
import * as FC from '../sources/factcheck.mjs';
import * as VI from '../sources/viral.mjs';
import { nextNth, updateMeet } from '../sources/local.mjs';
import { updateHist } from '../sources/treasury.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, '..', '..');

test('text helpers', () => {
  assert.equal(condense('One. Two! Three? Four.', 2), 'One. Two!');
  assert.ok(condense('word '.repeat(200), 3, 50).endsWith('…'));
  assert.equal(clean('A &amp; B <b>C</b> NO<INF>X</INF>'), 'A & B C NOX');
  assert.equal(congressFor('2026-12-30'), 119);
  assert.equal(congressFor('2027-01-02'), 119);
  assert.equal(congressFor('2027-01-03'), 120);
  assert.deepEqual(autoTags('School lunch nutrition rules for children').sort(), ['food', 'parent']);
});

test('RSS, Atom and CSV parsing', () => {
  const rss = `<rss><channel><item><title><![CDATA[Senate passes bill]]></title><link>https://x.com/a</link><pubDate>Tue, 29 Dec 2026 10:00:00 GMT</pubDate><description>Hi &amp; bye</description></item></channel></rss>`;
  const atom = `<feed><entry><title>House votes</title><link href="https://y.com/b"/><updated>2026-12-29T12:00:00Z</updated></entry></feed>`;
  assert.equal(parseFeed(rss)[0].title, 'Senate passes bill');
  assert.equal(parseFeed(rss)[0].summary, 'Hi & bye');
  assert.equal(parseFeed(atom)[0].link, 'https://y.com/b');
  const rows = parseCSV('a,b\n1,"x, ""y"""\n2,z\n');
  assert.deepEqual(rows, [{ a: '1', b: 'x, "y"' }, { a: '2', b: 'z' }]);
});

const FRDOC = { title: 'Child Nutrition Programs; Extension of Comment Period', agency_names: ['Agriculture Department', 'Food and Nutrition Service'], comments_close_on: '2027-02-02', html_url: 'https://www.federalregister.gov/documents/2026/12/04/2026-24643/child-nutrition', page_views: { count: 30000 }, abstract: 'USDA proposes changes. Schools would serve more whole foods. Third sentence.', document_number: '2026-24643', significant: true };

test('Federal Register items', () => {
  const it = FR.toItem(FRDOC, 'c');
  assert.equal(it.id, 'fr-2026-24643');
  assert.equal(it.h, 'Child Nutrition Programs');
  assert.equal(it.d, '2027-02-02');
  assert.equal(it.v, 30000);
  assert.equal(FR.docNumber({ u: FRDOC.html_url }), '2026-24643');
  assert.equal(FR.worthAdding({ title: 'Airworthiness Directives; Boeing', page_views: { count: 5000 } }), false);
  assert.equal(FR.worthAdding({ title: 'Something', significant: true }), true);
  // An existing hand-written card keeps its headline and gains fresh views and date.
  const items = [{ id: 'c1', lvl: 'fed', k: 'c', h: 'School lunch rules are being rewritten', u: FRDOC.html_url, v: 1, d: '2027-01-04' }];
  const r = upsert(items, [it], { keyOf: x => x.lvl === 'fed' ? x.k + FR.docNumber(x) : null, own: ['v', 'd'] });
  assert.deepEqual(r, { added: 0, updated: 1 });
  assert.equal(items[0].h, 'School lunch rules are being rewritten');
  assert.equal(items[0].v, 30000);
  assert.equal(items[0].d, '2027-02-02');
});

test('Congress floor and law items', () => {
  const b = { type: 'HRES', number: '1696', title: 'Amending the Rules of the House', latestAction: { actionDate: '2026-12-15', text: 'On motion to suspend the rules and agree to the resolution, as amended Failed by the Yeas and Nays: (2/3 required): 220 - 202 (Roll no. 362).' } };
  const f = CG.floorItem(b, 119);
  assert.equal(f.k, 'f');
  assert.match(f.h, /^Failed on the floor/);
  assert.equal(f.u, 'https://www.congress.gov/bill/119th-congress/house-resolution/1696');
  assert.equal(CG.floorItem({ ...b, title: 'A resolution designating National Chemistry Week', latestAction: { actionDate: '2026-12-10', text: 'agreed to without amendment by Unanimous Consent' } }, 119), null);
  const l = CG.lawItem({ type: 'HR', number: '1520', title: 'Further Continuing Appropriations Act, 2027', laws: [{ number: '119-163' }], latestAction: { actionDate: '2026-12-12' } }, 119);
  assert.equal(l.id, 'law-119-163');
  assert.equal(CG.lawKey(l), '119-163');
  assert.equal(CG.lawKey({ k: 'l', t: 'Stopgap (P.L. 119-163)' }), '119-163');
});

test('Voteview members and averages', () => {
  const csv = 'congress,chamber,state_abbrev,district_code,party_code,bioname,bioguide_id,nominate_dim1,nominate_number_of_votes\n' +
    '119,House,MN,1,200,"FINSTAD, Brad",F000475,0.5,600\n119,House,MN,5,100,"OMAR, Ilhan",O000173,-0.6,590\n119,House,MN,3,100,"MORRISON, Kelly",M001234,-0.3,40\n119,President,USA,0,200,"TRUMP, Donald John",T000000,0.403,10\n';
  const r = VV.chamberRows(csv, 'H');
  assert.equal(r.members.length, 3);
  assert.deepEqual(r.members[0], ['F000475', 'FINSTAD, Brad', 'MN', 1, 'R', 0.5, 600]);
  assert.deepEqual(r.pres, ['TRUMP, Donald John', 0.403]);
  const s = VV.summary(r.members);
  assert.equal(s.n, 2); // the member with 40 votes is left out
  assert.equal(s.gap, 1.1);
});

test('Fact-check verdicts', () => {
  assert.equal(FC.verdict('Pants on Fire!'), 'False');
  assert.equal(FC.verdict('Missing context'), 'Miscaptioned');
  assert.equal(FC.verdict('True'), null);
  assert.equal(FC.verdict('Mostly True'), null);
  const d = FC.toDebunk({ text: 'Claim', claimant: 'A post on X', claimDate: '2026-12-20T00:00:00Z', claimReview: [{ url: 'https://leadstories.com/x', textualRating: 'False', title: 'No such report exists.', publisher: { name: 'Lead Stories' }, reviewDate: '2026-12-21T00:00:00Z' }] });
  assert.equal(d.r, 'False');
  assert.equal(d.d, '2026-12-21');
  assert.equal(d.by, 'Lead Stories');
});

test('Viral clustering needs breadth across leans', () => {
  const h = (outlet, lean, title) => ({ outlet, lean, title, link: 'https://x/' + outlet });
  const heads = [
    h('A', 'L', 'Senate bans senators from relationships with staff'), h('B', 'C', 'Senate unanimously bans relationships with staff members'),
    h('C', 'R', 'Senators ban relationships with staff in unanimous vote'), h('D', 'L', 'Senate staff relationships banned by senators'),
    h('E', 'L', 'Totally unrelated story about weather forecasts'),
  ];
  const cs = VI.cluster(heads);
  const v = cs.filter(VI.isViral);
  assert.equal(v.length, 1);
  assert.equal(v[0].outlets.length, 4);
});

test('Meeting dates', () => {
  assert.equal(nextNth('2026-12-30', 1, [2, 4]), '2027-01-11');
  assert.equal(nextNth('2026-12-14', 1, [2, 4]), '2026-12-14');
  const m = updateMeet([{ b: 'City council', next: '2026-12-28' }], { schedules: [{ b: 'City council', weekday: 1, nth: [2, 4] }] }, {}, '2026-12-30');
  assert.equal(m[0].next, '2027-01-11');
});

test('Debt history adds a year once', () => {
  const h = updateHist([[2025, 38.4]], { date: '2026-12-16', tot: 40.9e12 });
  assert.deepEqual(h.at(-1), [2026, 40.9]);
  assert.equal(updateHist(h, { date: '2026-12-17', tot: 41e12 }).length, 2);
});

test('Retiring moves items out, never loses them', () => {
  const items = [{ id: 'a', k: 'c', d: '2026-12-20', i: 3 }, { id: 'b', k: 'c', d: '2027-01-20', i: 3 }, { id: 'c', k: 'p', d: '2026-12-01', i: 2, pin: 1 }];
  const { live, gone } = retire(items, '2026-12-30');
  assert.deepEqual(live.map(x => x.id), ['b', 'c']);
  assert.deepEqual(gone.map(x => x.id), ['a']);
  assert.equal(gone[0].retired, '2026-12-30');
});

test('The shipped seed feed passes validation', async () => {
  const f = await readJSON(join(ROOT, 'web', 'api', 'feed.json'));
  assert.deepEqual(validate(f), []);
  assert.ok(validate({ ...f, items: f.items.slice(0, 3) }).some(p => /near-empty/.test(p)));
});

// End to end: every network call answered from fixtures; nothing is lost and the result validates.
test('A full offline run publishes a valid feed and archives what aged out', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'ntn-'));
  await cp(join(ROOT, 'web', 'api', 'feed.json'), join(dir, 'feed.json'));
  const before = await readJSON(join(dir, 'feed.json'));
  const { stdout } = await promisify(execFile)(process.execPath, ['--import', join(HERE, 'fake-fetch.mjs'), join(HERE, '..', 'run.mjs'), '--all'], { env: { ...process.env, NTN_API_DIR: dir, ANTHROPIC_API_KEY: '', GOOGLE_FACTCHECK_KEY: 'test', OPENSTATES_API_KEY: '' } });
  assert.match(stdout, /published:/);
  const after = await readJSON(join(dir, 'feed.json'));
  assert.deepEqual(validate(after), []);
  const arch = await readJSON(join(dir, 'archive', 'items.json'), []);
  const all = new Set([...after.items.map(x => x.id), ...arch.map(x => x.id)]);
  for (const it of before.items) assert.ok(all.has(it.id), `lost ${it.id}`);
  assert.ok(after.items.some(x => x.id === 'fr-2027-00001'), 'new significant rule added');
  assert.ok(after.debunk.some(x => x.by === 'PolitiFact'), 'new debunk added');
  assert.equal(after.debt.tot, 41000000000000);
  assert.ok((await readdir(join(dir, 'archive', 'days'))).length === 1);
  const status = JSON.parse(await readFile(join(dir, 'status.json'), 'utf8'));
  assert.equal(status.fr.ok, true);
});
