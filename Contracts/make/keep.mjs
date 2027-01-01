// Makes Contracts/keep-vectors.json: names of bookmarks, and which values are taken. Run by hand: node Contracts/make/keep.mjs
import { readFileSync, writeFileSync } from 'node:fs'; import vm from 'node:vm';
for (const f of ['util', 'sync', 'keepsync']) vm.runInThisContext(readFileSync(new URL(`../../NexusExtension/src/core/${f}.js`, import.meta.url), 'utf8'));
const K = globalThis.NexusKeepSync, mark = (o) => ({ key: 'me:mark/' + 'a1'.repeat(16), field: 'mark', value: o });
const names = ['https://demo.schoology.com/page/1', 'folder/1001/77', 'https://demo.schoology.com/page/é-日本', ''].map((of) => ({ of, name: K.name(of) }));
const values = [
  [{ key: 'me:note/a/123', field: 'text', value: 'Ask about the lab' }, true], [{ key: 'me:note/c/1001', field: 'text', value: '' }, true], [{ key: 'me:note/x/1', field: 'text', value: 'no' }, false],
  [{ key: 'me:note/d/5', field: 'from', value: [5, 0, 'ext-1'] }, true], [{ key: 'me:note/d/5', field: 'from', value: 'x' }, false], [{ key: 'me:note/a/1', field: 'text', value: 7 }, false], [{ key: 'me:note/a/1', field: 'text', value: 'x'.repeat(20001) }, false],
  [mark({ title: 'Guide', url: 'https://demo.schoology.com/page/1' }), true], [mark(null), true], [mark({ title: 'Folder', url: '', folder: '77', course: '1001' }), true], [mark({ title: 'Nothing', url: '' }), false], [mark({ url: 'https://demo.schoology.com/' }), false],
  [{ key: 'me:gpa/1001', field: 'setup', value: { level: 'ap', credits: 0.5 } }, true], [{ key: 'me:gpa/1001', field: 'setup', value: null }, true], [{ key: 'me:gpa/1001', field: 'setup', value: 'A' }, false], [{ key: 'me:gpa/1001', field: 'letter', value: 'A' }, false],
  [{ key: 'me:prefs', field: 'sections', value: { pinned: ['updates'], order: [] } }, true], [{ key: 'me:other', field: 'x', value: 1 }, false],
].map(([w, valid]) => { const v = { ...w, at: [1000, 0, 'ext-1'] }; if (K.isValid(v) !== valid) throw new Error(JSON.stringify(v).slice(0, 200)); return { value: v, valid }; });
writeFileSync(new URL('../keep-vectors.json', import.meta.url), JSON.stringify({ names, values }, null, 1) + '\n');
