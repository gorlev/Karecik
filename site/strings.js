// The English lines that scripts put together. The rest of the English copy lives in index.html,
// so the page reads without scripts. Other languages load from lang/.
KARECIK.en = {
  live: {
    aimKeys: 'Arrow keys move, Shift and arrows resize, Return captures, Esc cancels', aimTouch: 'Drag over the picture and let go',
    taken: 'Got it. It is in the library further down, too.', hidden: 'Hidden', show: 'Show again', hide: 'Hide Sensitive Info',
    found: n => `${n} found. Check the result before you share it.`, one: 'Or press them one by one.',
    pin: 'Pin', unpin: 'Unpin', save: 'Save', close: 'Close', yours: 'Your capture', noWords: 'No text in this one', card: 'Your capture. Drag it anywhere.',
    count: n => n === 1 ? '1 capture' : `${n} captures`, file: 'karecik-capture',
    net: (n, x) => x ? `So far: ${n} files, ${x} of them from elsewhere.` : `So far: ${n} files, all from this site.`,
    did: { 1: 'Same area again', 2: 'Copied: Hello', 3: 'The whole screen', 4: 'Just this area', 5: 'One window', 6: 'The page, top to bottom', 7: 'Recording' }
  }
};
