// Read-only: collects TestFlight feedback from App Store Connect into one encrypted file.
// The repo is public, so artifacts and logs are too: print counts only, never feedback.
import { createCipheriv, publicEncrypt, randomBytes, sign, constants } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';

const { KEY, KEY_ID, ISSUER } = process.env;
const b64 = o => Buffer.from(JSON.stringify(o)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const head = b64({ alg: 'ES256', kid: KEY_ID, typ: 'JWT' }) + '.' + b64({ iss: ISSUER, iat: now, exp: now + 900, aud: 'appstoreconnect-v1' });
const jwt = head + '.' + sign('sha256', Buffer.from(head), { key: KEY, dsaEncoding: 'ieee-p1363' }).toString('base64url');

async function get(url) {
  const r = await fetch(url, { headers: { Authorization: 'Bearer ' + jwt } });
  const j = await r.json();
  if (!r.ok) throw new Error(r.status + ' ' + (j.errors || []).map(e => e.code).join(','));
  return j;
}
async function all(url) {
  const data = [], included = [];
  while (url) {
    const j = await get(url);
    data.push(...j.data);
    included.push(...(j.included || []));
    url = j.links?.next;
  }
  return { data, included };
}

const api = 'https://api.appstoreconnect.apple.com/v1';
const app = (await get(api + '/apps?filter[bundleId]=app.ruforge.commaplace')).data[0];
const out = {};
for (const kind of ['betaFeedbackScreenshotSubmissions', 'betaFeedbackCrashSubmissions']) {
  const { data, included } = await all(`${api}/apps/${app.id}/${kind}?include=build&limit=200&sort=-createdDate`);
  const builds = new Map(included.map(b => [b.id, b.attributes.version]));
  out[kind] = [];
  for (const d of data) {
    const a = d.attributes;
    const item = { id: d.id, date: a.createdDate, comment: a.comment, device: a.deviceModel, os: a.osVersion,
      build: builds.get(d.relationships?.build?.data?.id), shots: [] };
    for (const s of a.screenshots || []) {
      const r = await fetch(s.url);
      if (!r.ok) throw new Error('screenshot ' + r.status);
      item.shots.push(Buffer.from(await r.arrayBuffer()).toString('base64'));
    }
    out[kind].push(item);
  }
  console.log(kind, out[kind].length, 'items,', out[kind].reduce((n, i) => n + i.shots.length, 0), 'screenshots');
}

const key = randomBytes(32), iv = randomBytes(12);
const c = createCipheriv('aes-256-gcm', key, iv);
const body = Buffer.concat([c.update(JSON.stringify(out)), c.final()]);
const wrapped = publicEncrypt({ key: readFileSync(new URL('feedback.pub.pem', import.meta.url)), oaepHash: 'sha256', padding: constants.RSA_PKCS1_OAEP_PADDING }, key);
writeFileSync('feedback.bin', Buffer.concat([wrapped, iv, c.getAuthTag(), body]));
