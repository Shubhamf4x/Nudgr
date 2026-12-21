const form = document.querySelector('#request');
const button = form.querySelector('button');
const statusText = document.querySelector('#status');
const email = document.querySelector('#email');
const type = document.querySelector('#type');
button.disabled = false;
form.addEventListener('submit', async event => {
  event.preventDefault();
  if (button.disabled) return;
  const address = email.value.trim();
  if (form.elements.namedItem('website').value || address.length > 254 ||
      !['delete', 'access', 'correct', 'privacy'].includes(type.value)) {
    statusText.textContent = 'Check the form and try again.';
    return;
  }
  if (!/^[a-zA-Z0-9._%+'-]+@[a-zA-Z0-9.-]+[.][a-zA-Z]{2,63}$/.test(address)) {
    statusText.textContent = 'Check your email address and try again.';
    return;
  }
  button.disabled = true;
  statusText.textContent = 'Sending…';
  const collection = 'projects/nudgr-d0911/databases/(default)/documents';
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 20000);
  try {
    const id = crypto.randomUUID().replaceAll('-', '');
    const response = await fetch('https://firestore.googleapis.com/v1/' + collection + ':commit', {
      method: 'POST', credentials: 'omit', redirect: 'error', cache: 'no-store', signal: controller.signal,
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({writes: [{
        update: {name: collection + '/privacyRequests/' + id,
          fields: {email:{stringValue:address},type:{stringValue:type.value}}},
        updateTransforms: [{fieldPath:'submitted',setToServerValue:'REQUEST_TIME'}],
        currentDocument: {exists:false}
      }]})
    });
    if (!response.ok || !(await response.json()).commitTime) throw Error();
    form.reset();
    statusText.textContent = 'Request received. Look for an email from Nudgr to verify ownership.';
    button.textContent = 'Request sent';
  } catch {
    statusText.textContent = 'We couldn’t confirm submission. Please try again later.';
    button.disabled = false;
  } finally {
    clearTimeout(timer);
  }
});
