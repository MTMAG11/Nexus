/* A theme is only a starting point: a colour set, artwork, fonts and shapes that suit each other. Everything in it can be changed alone. */
(function () {
  const fonts = {
    nunito: ['Nunito', '"Nunito",sans-serif', 'Soft and round', 1], bricolage: ['Bricolage', '"Bricolage",sans-serif', 'A little quirky', 1], fraunces: ['Fraunces', '"Fraunces",serif', 'Storybook serif', 1.02, 340, 420], space: ['Space Grotesk', '"Space Grotesk",sans-serif', 'Technical and clean', .97],
    classic: ['Classic', 'ui-serif,"New York","Iowan Old Style",Georgia,serif', 'Quiet book serif', 1], system: ['System', '-apple-system,"Segoe UI",system-ui,sans-serif', 'What your computer uses', .98], pixel: ['Pixelify', '"Pixelify",sans-serif', 'Arcade', 1.05]
  };
  const base = {
    popup: { theme: 'popup', name: 'Pop-up', about: 'A paper world that opens like a book', tags: 'paper colorful friendly light', colors: 'daybreak', set: 'popup', head: 'nunito', text: 'nunito', shape: 'soft', names: 'below', nav: 'side', tone: 'quiet', back: { kind: 'plain' } },
    nocturne: { theme: 'nocturne', name: 'Nocturne', about: 'One garden after dark', tags: 'night garden flowers dark calm nature', colors: 'moss', set: 'garden', head: 'fraunces', text: 'fraunces', shape: 'soft', names: 'below', nav: 'side', tone: 'art', back: { kind: 'plain' } },
    marbled: { theme: 'marbled', name: 'Marbled', about: 'Ink on water, brushed with gold', tags: 'ink gold swirl classic elegant light', colors: 'endpaper', set: 'marble', head: 'classic', text: 'system', shape: 'square', names: 'below', nav: 'slim', tone: 'quiet', back: { kind: 'plain' } }
  };
  const common = { size: 'm', side: 'right', sched: 'on', air: 'roomy', covers: {}, custom: {}, motion: null, speed: 1, grades: true };
  Object.values(base).forEach(b => { for (const k in common) if (!(k in b)) b[k] = common[k]; });
  const order = ['chem', 'lit', 'geo', 'hist', 'fr', 'cs', 'pe', 'band'];   // which class gets which picture unless somebody chooses
  // Invented examples, so that a gallery of hundreds can be tried before there is one.
  const heads = ['nunito', 'bricolage', 'fraunces', 'space', 'classic'], shapes = ['soft', 'round', 'square', 'arch'], navs = ['side', 'slim', 'float', 'top'];
  const samples = () => { const out = []; Object.entries(Stage.sets).forEach(([set, S], a) => S.order.forEach((sc, i) => Object.values(Colors).forEach((c, j) => { const n = a * 72 + i * 9 + j; out.push({ ...base.popup, theme: 'sample-' + n, sample: true, name: `${c.name} ${S.scenes[sc].name.toLowerCase()}`, about: 'Sample', tags: `${c.tags} ${S.scenes[sc].tags} ${S.name}`, set, lead: i, colors: c.id, head: heads[(n * 7) % 5], text: ['nunito', 'system', 'fraunces', 'space', 'system'][(n * 7) % 5], shape: shapes[(n * 5) % 4], nav: navs[(n * 3 + i) % 4], tone: n % 3 ? 'quiet' : 'art', key: (n * 97) % 216 }); }))); return out.sort((x, y) => x.key - y.key); };
  window.Looks = { fonts, base, order, samples };
})();
