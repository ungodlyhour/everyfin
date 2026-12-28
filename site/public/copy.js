// Copies the address of the plugin with one press. Without this, one press on the address still marks all of it.
(() => {
  const address = document.getElementById('catalogue');
  if (!navigator.clipboard) {
    return;
  }

  const button = Object.assign(document.createElement('button'), { type: 'button', textContent: 'Copy' });
  button.setAttribute('aria-describedby', address.id);
  const said = Object.assign(document.createElement('span'), { className: 'unseen' });
  said.setAttribute('role', 'status');
  let back;
  button.addEventListener('click', async () => {
    const isCopied = await navigator.clipboard.writeText(address.textContent).then(() => true, () => false);
    if (!isCopied) {
      getSelection().selectAllChildren(address);
    }

    button.textContent = isCopied ? 'Copied' : 'Marked';
    said.textContent = isCopied ? 'The address is copied.' : 'The address is marked. You can copy it now.';
    clearTimeout(back);
    back = setTimeout(() => {
      button.textContent = 'Copy';
      said.textContent = '';
    }, 4000);
  });
  address.after(button, said);
})();
