'use strict';

const API = 'https://api.guerrillamail.com/ajax.php';
const RELEASE_API = 'https://api.github.com/repos/vincenzo-afk/GHOSTHUB/releases/latest';
const STORAGE_KEY = 'ghosthub.inbox';
const POLL_MS = 12000;
const MAX_RECENT = 5;

const $ = (id) => document.getElementById(id);

/** Current inbox: { user, address, token }. */
let inbox = null;
/** Saved inboxes, including the current one. The last used comes first. */
let recent = [];
let messages = [];
let openId = null;
let busy = false;
let loading = false;
const readIds = new Set();
const deletedIds = new Set();

/* ---------- Mail service ---------- */

async function call(params) {
  const response = await fetch(`${API}?${new URLSearchParams(params)}`, {
    credentials: 'omit',
    signal: AbortSignal.timeout(15000),
  });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response.json();
}

async function claim(user) {
  const data = await call({ f: 'set_email_user', email_user: user, lang: 'en' });
  if (!data.email_addr || !data.sid_token) throw new Error('Invalid response');
  return { user, address: data.email_addr, token: data.sid_token };
}

/** Sends a request for `target`, renewing its session once if it expired. */
async function callInbox(target, params, isValid) {
  let data = await call({ ...params, sid_token: target.token });
  if (isValid(data)) return data;
  target.token = (await claim(target.user)).token;
  save();
  data = await call({ ...params, sid_token: target.token });
  if (isValid(data)) return data;
  throw new Error('Not available');
}

/* ---------- Helpers ---------- */

function randomUser() {
  const chars = 'abcdefghijklmnopqrstuvwxyz234567'; // 32, so no modulo bias
  return Array.from(crypto.getRandomValues(new Uint8Array(16)), (n) => chars[n % 32]).join('');
}

function save() {
  try {
    if (recent.length) localStorage.setItem(STORAGE_KEY, JSON.stringify(recent));
    else localStorage.removeItem(STORAGE_KEY);
  } catch { /* Private mode: the inboxes last until the page closes. */ }
}

function restore() {
  try {
    // Earlier versions stored a single inbox instead of a list.
    return [JSON.parse(localStorage.getItem(STORAGE_KEY))].flat()
      .filter((saved) => saved && saved.user && saved.address && saved.token)
      .slice(0, MAX_RECENT);
  } catch {
    return [];
  }
}

/** Decodes entities without running or loading anything in the input. */
function decode(html) {
  return new DOMParser().parseFromString(String(html ?? ''), 'text/html').documentElement.textContent;
}

function formatTime(seconds) {
  const date = new Date(seconds * 1000);
  const sameDay = date.toDateString() === new Date().toDateString();
  return date.toLocaleString([], sameDay ? { timeStyle: 'short' } : { dateStyle: 'medium', timeStyle: 'short' });
}

/** Finds a verification code close to a word that announces one. */
function findCode(text) {
  const source = text.slice(0, 4000);
  const keywords = [...source.matchAll(/\b(?:codes?|otp|pin|passcode|password|verification|verify|one[- ]time|2fa)\b/gi)];
  const pattern = /(?<![\w.,#/$€£₹+&=:%@-])(\d{3}[ -]\d{3}|\d{4,8}|(?=[A-Z0-9]*\d)(?=[A-Z0-9]*[A-Z])[A-Z0-9]{5,8})(?![\w/%@-]|[.,:]\d)/g;
  let best = null;
  let bestDistance = 121;
  for (const match of source.matchAll(pattern)) {
    if (/^(?:19|20)\d\d$/.test(match[0])) continue;
    for (const keyword of keywords) {
      const after = match.index - (keyword.index + keyword[0].length);
      const distance = after >= 0 ? after : (keyword.index - match.index - match[0].length) * 2;
      if (distance >= 0 && distance < bestDistance) {
        bestDistance = distance;
        best = match[0].replace(/[ -]/g, '');
      }
    }
  }
  return best;
}

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

function button(text, onClick, className = 'button') {
  const node = element('button', className, text);
  node.type = 'button';
  node.addEventListener('click', () => onClick(node));
  return node;
}

/** Offers desktop notifications where the browser supports asking for them. */
function updateNotifyButton() {
  $('notify').hidden = !('Notification' in window) || Notification.permission !== 'default';
}

function notify(added) {
  if (!document.hidden || !('Notification' in window) || Notification.permission !== 'granted') return;
  try {
    const single = added.length === 1;
    const notification = new Notification(single ? added[0].subject : `${added.length} new messages`, {
      body: single ? added[0].from : inbox.address,
      icon: 'assets/icon.png',
      tag: 'ghosthub',
    });
    notification.onclick = () => {
      window.focus();
      notification.close();
    };
  } catch { /* Mobile browsers only allow these from a service worker. */ }
}

function showError(text) {
  $('error').textContent = text ?? '';
  $('error').hidden = !text;
}

async function copy(text, node) {
  try {
    await navigator.clipboard.writeText(text);
  } catch {
    showError('Your browser blocked copying. Select the text and copy it by hand.');
    return;
  }
  $('status').textContent = `${text} copied`;
  if (node.dataset.label) return;
  node.dataset.label = node.textContent;
  node.textContent = 'Copied';
  setTimeout(() => {
    node.textContent = node.dataset.label;
    delete node.dataset.label;
  }, 1500);
}

/* ---------- Inbox ---------- */

function activate(next) {
  inbox = next;
  recent = [next, ...recent.filter((other) => other.address !== next.address)].slice(0, MAX_RECENT);
  save();
  $('recent').replaceChildren(...recent.map((item) => new Option(item.address, item.address)));
  $('recent-row').hidden = recent.length < 2;
  messages = [];
  openId = null;
  readIds.clear();
  deletedIds.clear();
  $('address').textContent = next.address;
  $('start').hidden = true;
  $('panel').hidden = false;
  $('reader').replaceChildren(element('p', 'empty', 'Select a message to read it.'));
  renderList();
  refresh();
}

async function create(user) {
  if (busy) return;
  busy = true;
  const buttons = [$('create'), $('new'), ...document.querySelectorAll('[data-choose]')];
  buttons.forEach((node) => { node.disabled = true; });
  showError();
  try {
    activate(await claim(user));
  } catch {
    showError('Could not create an address. Check your connection and try again.');
  } finally {
    busy = false;
    buttons.forEach((node) => { node.disabled = false; });
  }
}

/** Forgets the address here and ends its session on the server. */
function forget() {
  const old = inbox;
  if (!old || busy || !confirm(`Delete ${old.address} and its messages from this browser?`)) return;
  recent = recent.filter((other) => other !== old);
  showError();
  if (recent.length) {
    activate(recent[0]);
  } else {
    inbox = null;
    messages = [];
    openId = null;
    save();
    renderList();
    $('panel').hidden = true;
    $('start').hidden = false;
    $('create').focus();
  }
  call({ f: 'forget_me', email_addr: old.address, sid_token: old.token }).catch(() => {});
}

async function refresh({ silent = false } = {}) {
  if (!inbox || loading) return;
  const target = inbox;
  loading = true;
  try {
    const data = await callInbox(target, { f: 'get_email_list', offset: '0' }, (d) => Array.isArray(d.list));
    if (target !== inbox) return;
    const known = new Set(messages.map((message) => message.id));
    const next = data.list
      // The service adds an undated greeting to every inbox.
      .filter((item) => Number(item.mail_timestamp) > 0 && !deletedIds.has(String(item.mail_id)))
      .map((item) => ({
        id: String(item.mail_id),
        from: decode(item.mail_from),
        subject: decode(item.mail_subject) || '(No subject)',
        excerpt: decode(item.mail_excerpt),
        time: Number(item.mail_timestamp),
        read: String(item.mail_read) === '1' || readIds.has(String(item.mail_id)),
      }))
      .sort((a, b) => b.time - a.time);
    const added = next.filter((message) => !known.has(message.id) && !message.read);
    if (added.length) {
      $('status').textContent = added.length === 1 ? '1 new message' : `${added.length} new messages`;
      notify(added);
    }
    if (JSON.stringify(next) !== JSON.stringify(messages)) {
      messages = next;
      renderList();
    }
    showError();
  } catch {
    if (target === inbox && !silent) showError('Could not check for mail. Trying again shortly.');
  } finally {
    loading = false;
    // The inbox changed while this request was running.
    if (inbox && target !== inbox) refresh();
  }
}

function renderList() {
  const unread = messages.filter((message) => !message.read).length;
  document.title = (unread ? `(${unread}) ` : '') + 'Ghosthub: temporary email in your browser';
  $('count').textContent = messages.length ? `(${messages.length})` : '';
  $('empty').hidden = messages.length > 0;

  const focused = document.activeElement?.dataset?.id;
  $('messages').replaceChildren(...messages.map((message) => {
    const row = element('li', message.read ? '' : 'unread');
    const item = button('', () => open(message), 'item');
    item.dataset.id = message.id;
    if (message.id === openId) item.setAttribute('aria-current', 'true');
    item.append(
      element('span', 'from', message.from),
      element('span', 'subject', message.subject),
      element('span', 'meta', formatTime(message.time)),
    );
    if (!message.read) item.append(element('span', 'visually-hidden', 'Unread'));
    row.append(item);
    return row;
  }));
  if (focused) document.querySelector(`.item[data-id="${CSS.escape(focused)}"]`)?.focus();
}

async function open(message) {
  const target = inbox;
  openId = message.id;
  message.read = true;
  readIds.add(message.id);
  renderList();

  const reader = $('reader');
  reader.replaceChildren(element('p', 'empty', 'Loading...'));
  reader.focus({ preventScroll: true });
  if (reader.getBoundingClientRect().top > window.innerHeight * 0.7) reader.scrollIntoView();

  let data;
  try {
    data = await callInbox(target, { f: 'fetch_email', email_id: message.id }, (d) => 'mail_id' in d);
  } catch {
    if (target === inbox && openId === message.id) {
      reader.replaceChildren(
        element('p', '', 'Could not load this message. It may have expired.'),
        button('Try again', () => open(message)),
      );
    }
    return;
  }
  if (target === inbox && openId === message.id) renderMessage(message, String(data.mail_body ?? ''));
}

function renderMessage(message, html) {
  const body = new DOMParser().parseFromString(html, 'text/html');
  body.querySelectorAll('script, style, title').forEach((node) => node.remove());
  const code = findCode(`${message.subject}\n${body.documentElement.textContent}`);

  const frame = element('iframe');
  frame.title = 'Message content';
  frame.referrerPolicy = 'no-referrer';
  // No scripts, no forms and no access to this page; links open in a new tab.
  frame.setAttribute('sandbox', 'allow-popups allow-popups-to-escape-sandbox');
  frame.srcdoc = messageDocument(html, false);

  const actions = element('div', 'actions');
  if (code) actions.append(button(`Copy code ${code}`, (node) => copy(code, node), 'button primary code'));
  if (/<img\b|background/i.test(html)) {
    actions.append(button('Show images', (node) => {
      frame.srcdoc = messageDocument(html, true);
      node.remove();
    }));
  }
  actions.append(
    button('Save as file', () => saveFile(message, html)),
    button('Delete', () => remove(message)),
  );

  $('reader').replaceChildren(
    element('h3', '', message.subject),
    element('p', 'meta', `${message.from}, ${formatTime(message.time)}`),
    actions,
    frame,
  );
}

/** Downloads the message as a page that loads nothing from the internet. */
function saveFile(message, html) {
  const heading = element('header');
  heading.append(
    element('h1', '', message.subject),
    element('p', '', `From ${message.from} to ${inbox.address}, ${new Date(message.time * 1000).toLocaleString()}`),
    element('hr'),
  );
  const link = element('a');
  link.href = URL.createObjectURL(new Blob([messageDocument(html, false, heading.outerHTML)], { type: 'text/html' }));
  const name = message.subject.replace(/[^\p{L}\p{N} _-]/gu, '').trim().slice(0, 60);
  link.download = `${name || 'message'}.html`;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 60000);
}

function messageDocument(html, allowImages, heading = '') {
  const parsed = new DOMParser().parseFromString(html, 'text/html');
  parsed.querySelectorAll('script, meta, base, link, iframe, frame, object, embed').forEach((node) => node.remove());
  if (!allowImages) stripRemoteContent(parsed);
  const images = allowImages ? 'https: data:' : 'data:';
  return `<!DOCTYPE html><html><head><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src ${images}; form-action 'none'">
<meta name="referrer" content="no-referrer"><base target="_blank">
<style>body{margin:16px;font:16px/1.5 system-ui,sans-serif;color:#000;background:#fff;overflow-wrap:anywhere}img{max-width:100%;height:auto}pre{white-space:pre-wrap;font:inherit}a{color:#000}</style>
</head><body>${heading}${parsed.head.innerHTML}${parsed.body.innerHTML}</body></html>`;
}

/** Removes remote images up front; the policy above is the second barrier. */
function stripRemoteContent(parsed) {
  const withoutUrls = (css) => css.replace(/@import[^;]*;?/gi, '').replace(/url\([^)]*\)?/gi, 'none');
  parsed.querySelectorAll('*').forEach((node) => {
    for (const name of ['src', 'srcset', 'background', 'poster']) {
      if (!/^\s*data:/i.test(node.getAttribute(name) ?? 'data:')) node.removeAttribute(name);
    }
    if (node.hasAttribute('style')) node.setAttribute('style', withoutUrls(node.getAttribute('style')));
    if (node.localName === 'style') node.textContent = withoutUrls(node.textContent);
  });
}

async function remove(message) {
  const target = inbox;
  deletedIds.add(message.id);
  messages = messages.filter((other) => other.id !== message.id);
  openId = null;
  $('reader').replaceChildren(element('p', 'empty', 'Message deleted.'));
  renderList();
  try {
    await callInbox(target, { f: 'del_email', 'email_ids[]': message.id }, (d) => 'deleted_ids' in d);
  } catch {
    if (target !== inbox) return;
    deletedIds.delete(message.id);
    showError('The message could not be deleted.');
    refresh({ silent: true });
  }
}

/* ---------- Page ---------- */

$('create').addEventListener('click', () => create(randomUser()));
$('new').addEventListener('click', () => create(randomUser()));
$('copy').addEventListener('click', (event) => copy(inbox.address, event.currentTarget));
$('forget').addEventListener('click', forget);
$('recent').addEventListener('change', () => {
  const next = recent.find((item) => item.address === $('recent').value);
  showError();
  if (next && next !== inbox) activate(next);
});
$('refresh').addEventListener('click', () => refresh());
$('notify').addEventListener('click', async () => {
  await Notification.requestPermission();
  updateNotifyButton();
});
updateNotifyButton();
document.querySelectorAll('[data-choose]').forEach((node) => {
  node.addEventListener('click', () => $('choose').showModal());
});
$('choose-cancel').addEventListener('click', () => $('choose').close());
$('choose-form').addEventListener('submit', () => {
  create($('name').value.toLowerCase());
  $('choose-form').reset();
});

setInterval(() => {
  // A hidden page only keeps checking when it can notify about new mail.
  const canNotify = 'Notification' in window && Notification.permission === 'granted';
  if (!document.hidden || canNotify) refresh({ silent: true });
}, POLL_MS);
document.addEventListener('visibilitychange', () => {
  if (!document.hidden) refresh({ silent: true });
});

recent = restore();
if (recent.length) activate(recent[0]);

// The download link works without this; it only adds the version and size.
fetch(RELEASE_API)
  .then((response) => (response.ok ? response.json() : null))
  .then((release) => {
    const apk = release?.assets?.find((asset) => asset.name === 'GhostHub.apk');
    if (!apk) return;
    const size = Math.round(apk.size / 1048576);
    $('release').textContent = `Version ${release.tag_name.replace(/^v/, '')}, ${size} MB, for Android 6.0 or newer. Android may ask you to allow installs from your browser.`;
  })
  .catch(() => {});
