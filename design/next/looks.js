/* What a look is made of. Plain data: colours, names from lists, numbers. */
(function () {
  // Eight inks each. "ink" prints the words, "bone" is the lightest, the rest are the covers' colours.
  const inks = {
    textbook: { name: 'Textbook', ink: '#1c2344', bone: '#f6eedd', hot: '#e8472f', sun: '#f6bb2e', leaf: '#1f8763', sea: '#3b76c9', rose: '#f5aeb8', air: '#a8d3e8', mint: '#bfe0c4', clay: '#f08a5b' },
    orchard: { name: 'Orchard', ink: '#33202b', bone: '#f5ead9', hot: '#b8433a', sun: '#e2a33a', leaf: '#5f7138', sea: '#7a4a6b', rose: '#e9b7a0', air: '#cbd3a6', mint: '#dcd9a8', clay: '#d98452' },
    pool: { name: 'Pool', ink: '#0f3350', bone: '#eef6f2', hot: '#ff6b57', sun: '#ffd166', leaf: '#0e8f97', sea: '#1c6dc0', rose: '#ffc4b5', air: '#9adbe6', mint: '#b9ebd9', clay: '#5cb8dd' },
    sherbet: { name: 'Sherbet', ink: '#40265c', bone: '#fff3ec', hot: '#ef5d8f', sun: '#ffc75f', leaf: '#5aa98b', sea: '#8a6fd1', rose: '#ffc2d1', air: '#cdbdf2', mint: '#c6ecd9', clay: '#ff9f7a' },
    newsprint: { name: 'Newsprint', ink: '#1a1a1a', bone: '#f3f1ec', hot: '#d8321f', sun: '#c9c4b8', leaf: '#4a4a48', sea: '#6d6b66', rose: '#e4dfd4', air: '#d5d1c7', mint: '#dedace', clay: '#b9b3a5' },
    chalk: { name: 'Chalkboard', ink: '#1d3a34', bone: '#f2efdf', hot: '#e07a5f', sun: '#f0cf74', leaf: '#3f7d63', sea: '#4f8a8b', rose: '#efc0a8', air: '#b7d4c4', mint: '#cfe0b8', clay: '#e3a873' }
  };
  // Which ink goes where on a cover: its own colour, then three to print with.
  const plates = [['sun', 'hot', 'rose', 'ink'], ['rose', 'hot', 'sun', 'ink'], ['air', 'sea', 'hot', 'ink'], ['bone', 'leaf', 'sun', 'ink'], ['ink', 'hot', 'air', 'sun'], ['mint', 'leaf', 'sun', 'ink'], ['bone', 'sea', 'rose', 'hot'], ['clay', 'hot', 'sun', 'ink']];
  const faces = { bricolage: ['Grotesque', '"Bricolage"'], fraunces: ['Storybook', '"Fraunces"'], nunito: ['Rounded', '"Nunito"'], space: ['Technical', '"Space Grotesk"'], pixel: ['Pixel', '"Pixelify"'], system: ['System', '-apple-system,"SF Pro Text","Segoe UI",sans-serif'] };
  const pages = { white: 'Plain', tint: 'Tinted', grid: 'Squared', rules: 'Ruled', dark: 'Lights off' };
  const base = {
    nexus: { look: 'nexus', inks: 'textbook', face: 'bricolage', page: 'white', size: 'm', names: 'on', rail: 'labels', shape: 'soft', grades: true, back: null, fade: 80, covers: {} },
    nocturne: { look: 'nocturne', inks: 'moss', face: 'fraunces', page: 'dark', size: 'm', names: 'under', rail: 'labels', shape: 'soft', grades: true, back: null, fade: 80, covers: {} }
  };
  window.Looks = { inks, plates, faces, pages, base, scenes: { chem: 'mushrooms', lit: 'moonflower', geo: 'moth', hist: 'moon', fr: 'poppies', cs: 'ferns', pe: 'foxgloves', band: 'pond' }, plateOf: { chem: 0, lit: 1, geo: 2, hist: 3, fr: 4, cs: 5, pe: 6, band: 7 } };
})();
