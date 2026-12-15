import { initializeApp } from 'https://www.gstatic.com/firebasejs/10.14.1/firebase-app.js';
import { getAuth, onAuthStateChanged, signInWithEmailAndPassword, signOut } from 'https://www.gstatic.com/firebasejs/10.14.1/firebase-auth.js';
import { getFirestore, collection, doc, getDoc, getDocs, limit, query, setDoc } from 'https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js';

const ADMIN_EMAILS = new Set(['angelbarbozareyes29@gmail.com']);

const firebaseConfig = {
  apiKey: 'AIzaSyBxOVzA6IxP1fiwcvXmQw6Hs-C_1mreFh4',
  authDomain: 'garabu-a20b5.firebaseapp.com',
  projectId: 'garabu-a20b5',
  storageBucket: 'garabu-a20b5.firebasestorage.app',
  messagingSenderId: '759265755482',
  appId: '1:759265755482:web:e0064e0a175ddac1093363',
};

const CONTEST_THEMES = [
  { id: 'gala', label: 'Gala de Noche' },
  { id: 'halloween', label: 'Disfraces & Halloween' },
  { id: 'beach', label: 'Día de Playa' },
  { id: 'cozy_winter', label: 'Invierno Acogedor' },
  { id: 'fantasy', label: 'Fantasía Mágica' },
  { id: 'retro', label: 'Retro Urbano' },
  { id: 'spring', label: 'Primavera Floral' },
  { id: 'pajama', label: 'Fiesta de Pijamas' },
];

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);

const el = (id) => document.getElementById(id);
const loginView = el('login-view');
const dashboardView = el('dashboard-view');
const loginError = el('login-error');

let allUsers = [];
let contestConfig = { mode: 'auto', overrideThemeId: 'gala', customThemeTitle: null, prizeCoins: 5000 };
let selectedThemeId = 'gala';

function currentWeekId() {
  const now = new Date();
  const monday = new Date(now);
  const diff = (now.getDay() + 6) % 7;
  monday.setDate(now.getDate() - diff);
  const y = monday.getFullYear();
  const m = String(monday.getMonth() + 1).padStart(2, '0');
  const d = String(monday.getDate()).padStart(2, '0');
  return `${y}-W${m}${d}`;
}

function isAutoOpenNow() {
  const now = new Date();
  const day = now.getDay(); // 0=Dom, 1=Lun
  const h = now.getHours();
  if (day === 0 && h >= 19) return false;
  if (day === 1 && h < 7) return false;
  return true;
}

// Tabs
document.querySelectorAll('.tab').forEach((btn) => {
  btn.addEventListener('click', () => {
    document.querySelectorAll('.tab').forEach((b) => b.classList.remove('active'));
    btn.classList.add('active');
    const target = btn.dataset.tab;
    el('tab-users').classList.toggle('hidden', target !== 'users');
    el('tab-contests').classList.toggle('hidden', target !== 'contests');
  });
});

// Login
el('login-form').addEventListener('submit', async (e) => {
  e.preventDefault();
  loginError.classList.add('hidden');
  const email = el('email-input').value.trim();
  const password = el('password-input').value;
  el('login-btn').disabled = true;
  try {
    const cred = await signInWithEmailAndPassword(auth, email, password);
    if (!ADMIN_EMAILS.has((cred.user.email || '').toLowerCase())) {
      await signOut(auth);
      throw new Error('Esta cuenta no tiene permisos de administrador.');
    }
  } catch (err) {
    loginError.textContent = err.message || 'No se pudo iniciar sesión.';
    loginError.classList.remove('hidden');
  } finally {
    el('login-btn').disabled = false;
  }
});

el('logout-btn').addEventListener('click', () => signOut(auth));
el('refresh-all-btn').addEventListener('click', () => loadAll());
el('user-search').addEventListener('input', () => renderUsers());

onAuthStateChanged(auth, async (user) => {
  if (user && ADMIN_EMAILS.has((user.email || '').toLowerCase())) {
    loginView.classList.add('hidden');
    dashboardView.classList.remove('hidden');
    el('admin-email-label').textContent = user.email;
    renderThemeChips();
    await loadAll();
  } else {
    dashboardView.classList.add('hidden');
    loginView.classList.remove('hidden');
  }
});

async function loadAll() {
  await Promise.all([loadUsers(), loadContest()]);
}

async function loadUsers() {
  el('users-error').classList.add('hidden');
  el('users-count').textContent = 'Cargando...';
  try {
    const snap = await getDocs(query(collection(db, 'users'), limit(500)));
    allUsers = snap.docs
      .map((d) => ({ id: d.id, ...d.data() }))
      .sort((a, b) => String(b.createdAt || '').localeCompare(String(a.createdAt || '')));
    renderUsers();
  } catch (err) {
    el('users-error').textContent = `Error leyendo usuarios: ${err.message}`;
    el('users-error').classList.remove('hidden');
  }
}

function escapeHtml(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function formatDate(iso) {
  if (!iso) return '—';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '—';
  return `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(2, '0')}/${d.getFullYear()}`;
}

function renderUsers() {
  const q = el('user-search').value.trim().toLowerCase();
  const filtered = q
    ? allUsers.filter((u) =>
        String(u.name || '').toLowerCase().includes(q) ||
        String(u.email || '').toLowerCase().includes(q) ||
        String(u.id || '').toLowerCase().includes(q))
    : allUsers;

  el('users-count').textContent = `Mostrando ${filtered.length} de ${allUsers.length} usuarios`;
  el('users-tbody').innerHTML = filtered.map((u) => `
    <tr>
      <td><strong>${escapeHtml(u.name || 'Sin nombre')}</strong></td>
      <td>${escapeHtml(u.email || '—')}</td>
      <td>${escapeHtml(u.age ?? '—')}</td>
      <td><span class="pill ${u.coupleId ? 'ok' : ''}">${u.coupleId ? 'Con sala' : 'Sin sala'}</span></td>
      <td>${formatDate(u.createdAt)}</td>
      <td><code>${escapeHtml(u.id)}</code></td>
    </tr>
  `).join('');
}

function renderThemeChips() {
  const host = el('theme-chips');
  host.innerHTML = CONTEST_THEMES.map((t) => `
    <button type="button" class="chip ${selectedThemeId === t.id ? 'selected' : ''}" data-theme="${t.id}">
      ${escapeHtml(t.label)}
    </button>
  `).join('');
  host.querySelectorAll('.chip').forEach((btn) => {
    btn.addEventListener('click', () => {
      selectedThemeId = btn.dataset.theme;
      renderThemeChips();
    });
  });
}

async function loadContest() {
  const ref = doc(db, 'admin_config', 'contest');
  const snap = await getDoc(ref);
  contestConfig = snap.exists()
    ? snap.data()
    : { mode: 'auto', overrideThemeId: 'gala', customThemeTitle: null, prizeCoins: 5000 };

  selectedThemeId = contestConfig.overrideThemeId || 'gala';
  el('custom-theme-input').value = contestConfig.customThemeTitle || '';
  el('prize-input').value = contestConfig.prizeCoins ?? 5000;
  renderThemeChips();

  const weekId = contestConfig.overrideContestId || currentWeekId();
  let entriesCount = 0;
  try {
    const entriesSnap = await getDocs(collection(db, 'beauty_contests', weekId, 'entries'));
    entriesCount = entriesSnap.size;
  } catch (_) {}

  const open = contestConfig.mode === 'force_open'
    ? true
    : contestConfig.mode === 'force_closed'
      ? false
      : isAutoOpenNow();

  el('contest-dot').className = `status-dot ${open ? 'open' : 'closed'}`;
  el('contest-status-text').textContent = open ? 'Concurso ABIERTO' : 'Concurso CERRADO';
  el('contest-mode-pill').textContent = contestConfig.mode || 'auto';
  el('contest-summary').textContent = `Semana: ${weekId} · Participantes: ${entriesCount} · Premio: ${contestConfig.prizeCoins ?? 5000} monedas`;
}

async function saveContest(nextCfg, message) {
  const fb = el('contest-feedback');
  fb.classList.add('hidden');
  const payload = {
    ...nextCfg,
    updatedAt: new Date().toISOString(),
  };
  await setDoc(doc(db, 'admin_config', 'contest'), payload, { merge: true });
  await loadContest();
  fb.textContent = message;
  fb.classList.remove('hidden');
}

function readFormValues() {
  const custom = el('custom-theme-input').value.trim();
  const prize = parseInt(el('prize-input').value, 10) || 5000;
  return {
    overrideThemeId: selectedThemeId,
    customThemeTitle: custom || null,
    prizeCoins: prize,
  };
}

el('btn-force-open').addEventListener('click', () =>
  saveContest({ ...readFormValues(), mode: 'force_open', overrideContestId: currentWeekId() }, 'Concurso iniciado ahora'));

el('btn-force-closed').addEventListener('click', () =>
  saveContest({ ...readFormValues(), mode: 'force_closed', overrideContestId: contestConfig.overrideContestId || null }, 'Concurso terminado'));

el('btn-auto-mode').addEventListener('click', () =>
  saveContest({ ...readFormValues(), mode: 'auto', overrideContestId: null }, 'Horario automático activado'));

el('btn-save-contest').addEventListener('click', () =>
  saveContest({ ...readFormValues(), mode: contestConfig.mode || 'auto', overrideContestId: contestConfig.overrideContestId || null }, 'Temática y premio actualizados'));
