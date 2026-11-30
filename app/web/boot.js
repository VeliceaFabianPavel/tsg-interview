// Removes the start-up placeholder once Flutter has drawn its first frame.
// A separate file (not inline) so the Content-Security-Policy can forbid
// inline scripts entirely.
window.addEventListener('flutter-first-frame', () => {
  document.querySelector('.boot')?.remove();
});
