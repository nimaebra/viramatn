import {
  fillTemplate,
  getMessages,
  type ExtensionSettings
} from '../../../packages/core/src/index.ts';
import { sendRequest, startRefinement } from '../shared/client.ts';
import { applyDocumentAppearance, type PublicSettings } from '../shared/messages.ts';
import { updateSettings } from '../shared/storage.ts';
import { Card } from '../ui/card.ts';
import { button, el, icon } from '../ui/dom.ts';
import { EditingSession } from '../ui/session.ts';

const app = document.getElementById('app')!;
const DRAFT_KEY = 'viramatn_popup_draft';

let settings: PublicSettings;
let host = '';
let card: Card | null = null;

const t = () => getMessages(settings.language);

async function saveDraft(text: string): Promise<void> {
  // Kept in memory only, so closing the popup by accident does not lose the text.
  await chrome.storage.session.set({ [DRAFT_KEY]: text });
}

function header(): HTMLElement {
  return el(
    'header',
    'popup-header',
    el('span', 'mark', icon('mark', 14, 2.4)),
    el('h1', '', t().appName),
    button('page-button quiet', () => void chrome.runtime.openOptionsPage(), t().actions.openSettings)
  );
}

function siteToggle(): HTMLElement | null {
  if (!host) return null;
  const isOff = (list: string[]) => list.some((h) => h.toLowerCase() === host);
  const input = el('input');
  input.type = 'checkbox';
  input.checked = settings.showFloatingBadge && !isOff(settings.disabledHosts);
  input.addEventListener('change', () => {
    const isOn = input.checked;
    void updateSettings((current: ExtensionSettings) => {
      const others = current.disabledHosts.filter((h) => h.toLowerCase() !== host);
      // Turning it on here must also work when the button is off everywhere.
      return isOn
        ? { disabledHosts: others, showFloatingBadge: true }
        : { disabledHosts: [...others, host] };
    });
  });
  return el('label', 'switch-row', el('span', '', fillTemplate(t().popup.siteToggle, { host })), input);
}

function showEditor(text: string): void {
  card?.dispose();
  card = null;
  const field = el('textarea', 'draft');
  field.value = text;
  field.placeholder = t().popup.placeholder;
  field.dir = 'auto';
  field.setAttribute('aria-label', t().card.newText);
  const check = button('page-button primary', () => showCard(field.value), t().popup.check);
  const update = () => {
    check.disabled = !field.value.trim();
    void saveDraft(field.value);
  };
  field.addEventListener('input', update);
  field.addEventListener('keydown', (event) => {
    if (event.key === 'Enter' && (event.metaKey || event.ctrlKey) && field.value.trim()) {
      event.preventDefault();
      showCard(field.value);
    }
  });
  check.disabled = !text.trim();

  const problem = el('p', 'problem');
  problem.setAttribute('role', 'alert');
  const editPage = button(
    'page-button wide',
    async () => {
      if (await sendRequest<boolean>({ type: 'OPEN_ON_ACTIVE_TAB' })) window.close();
      else problem.textContent = t().popup.noField;
    },
    t().popup.editField
  );
  app.replaceChildren(
    ...[header(), host ? editPage : null, problem, field, check, siteToggle()].filter((n) => n !== null)
  );
  field.focus();
}

function showCard(text: string): void {
  const session = new EditingSession(text, settings, startRefinement, () => card?.update());
  card = new Card(session, false, {
    apply: () => {},
    copy: () =>
      navigator.clipboard.writeText(session.result).then(
        () => true,
        () => false
      ),
    close: () => {
      session.dispose();
      showEditor(text);
    },
    openSettings: () => void chrome.runtime.openOptionsPage(),
    setOfflineOnly: (value) => {
      void sendRequest({ type: 'SET_OFFLINE_ONLY', value });
      session.setOfflineOnly(value);
      settings = session.settings;
    },
    usedPrompt: (prompt) => void sendRequest({ type: 'ADD_RECENT_PROMPT', prompt })
  });
  app.replaceChildren(header(), card.root);
  card.root.focus();
  if (settings.autoRunAI && session.canUseAI) session.run();
}

document.addEventListener('keydown', (event) => {
  if (card?.handleKey(event)) event.preventDefault();
});

async function start(): Promise<void> {
  const [loaded, stored, tabs] = await Promise.all([
    sendRequest<PublicSettings>({ type: 'GET_SETTINGS' }),
    chrome.storage.session.get(DRAFT_KEY),
    chrome.tabs.query({ active: true, currentWindow: true })
  ]);
  if (!loaded) return;
  settings = loaded;
  applyDocumentAppearance(settings.language, settings.theme);
  try {
    const url = new URL(tabs[0]?.url ?? '');
    if (url.protocol.startsWith('http')) host = url.hostname.toLowerCase();
  } catch {
    // Not a web page.
  }
  showEditor(String(stored[DRAFT_KEY] ?? ''));
}

void start();
