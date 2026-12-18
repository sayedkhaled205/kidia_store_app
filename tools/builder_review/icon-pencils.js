// App Icon has its own HTML preview outside the shared Flutter phone.
(() => {
  const choose = document.getElementById('choose');
  const css = document.createElement('style');
  css.textContent = [
    '.icon-edit {position:relative}',
    '.icon-edit .edit-image {position:absolute;inset:0 0 auto auto;width:29px;min-height:29px;height:29px;',
    'padding:5px;display:grid;place-items:center;background:#258772;color:white;border-radius:6px;',
    'box-shadow:0 1px 4px #173c3530;opacity:0;transition:opacity .1s}',
    '.icon-edit:hover .edit-image,.icon-edit:focus-within .edit-image {opacity:1}',
    '.icon-edit:hover {outline:1px solid #258772}',
    '@media(hover:none){.icon-edit .edit-image{opacity:1}}'
  ].join('');
  document.head.appendChild(css);
  for (const box of document.querySelectorAll('.artwork,.sample')) {
    const edit = document.createElement('button');
    edit.type = 'button';
    edit.className = 'edit-image';
    edit.title = 'Edit app icon';
    edit.setAttribute('aria-label', 'Edit ' + box.querySelector('img').alt);
    edit.innerHTML = '<svg viewBox="0 0 24 24" width="17" height="17" fill="currentColor" aria-hidden="true"><path d="M3 17.2V21h3.8L18 9.8 14.2 6 3 17.2ZM20.7 7a1 1 0 0 0 0-1.4l-2.3-2.3a1 1 0 0 0-1.4 0l-1.7 1.6 3.8 3.8L20.7 7Z"/></svg>';
    edit.addEventListener('click', () => choose.click());
    box.classList.add('icon-edit');
    box.appendChild(edit);
  }
})();
