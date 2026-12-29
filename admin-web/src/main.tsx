import React from 'react';
import ReactDOM from 'react-dom/client';
import { createClient } from '@supabase/supabase-js';
import { Activity, BadgeIndianRupee, Clock3, LogOut, RefreshCw, Search, ShieldCheck, Users } from 'lucide-react';
import './style.css';

const ADMIN_EMAIL = 'chandanweb13@gmail.com';
const ADMIN_UID = '93181137-0311-4c76-a425-b6bed43cc2e3';
const supabaseUrl = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const supabaseKey = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;
const supabase = supabaseUrl && supabaseKey ? createClient(supabaseUrl, supabaseKey) : null;

type Profile = { user_id: string; email: string | null; full_name: string | null; avatar_url: string | null; provider: string | null; created_at: string; last_sign_in_at: string | null; trial_seconds_used: number; plan_id: string | null; subscription_expires_at: string | null };
function App() {
  const [session, setSession] = React.useState<any>(null);
  const [email, setEmail] = React.useState(ADMIN_EMAIL);
  const [password, setPassword] = React.useState('');
  const [busy, setBusy] = React.useState(false);
  const [error, setError] = React.useState('');
  const [rows, setRows] = React.useState<Profile[]>([]);
  const [query, setQuery] = React.useState('');
  const [loading, setLoading] = React.useState(false);
  const [recovering, setRecovering] = React.useState(false);
  const [newPassword, setNewPassword] = React.useState('');
  const [confirmPassword, setConfirmPassword] = React.useState('');

  React.useEffect(() => {
    if (!supabase) return;
    supabase.auth.getSession().then(({ data }) => setSession(data.session));
    const { data: listener } = supabase.auth.onAuthStateChange((event, next) => {
      setSession(next);
      if (event === 'PASSWORD_RECOVERY') setRecovering(true);
    });
    return () => listener.subscription.unsubscribe();
  }, []);

  const isAdmin = session?.user?.id === ADMIN_UID && session?.user?.email?.toLowerCase() === ADMIN_EMAIL;
  async function signIn(e: React.FormEvent) {
    e.preventDefault(); setError('');
    if (!supabase) { setError('Supabase environment variables are missing.'); return; }
    if (email.trim().toLowerCase() !== ADMIN_EMAIL) { setError('Access denied. This admin portal is restricted.'); return; }
    setBusy(true);
    const { data, error } = await supabase.auth.signInWithPassword({ email: ADMIN_EMAIL, password });
    setBusy(false);
    if (error) setError(error.message);
    else if (data.user?.id !== ADMIN_UID || data.user?.email?.toLowerCase() !== ADMIN_EMAIL) { await supabase.auth.signOut(); setError('Access denied.'); }
  }
  async function requestPasswordReset() {
    if (!supabase) return;
    setError('');
    setBusy(true);
    const { error } = await supabase.auth.resetPasswordForEmail(ADMIN_EMAIL, { redirectTo: window.location.origin });
    setBusy(false);
    if (error) setError(error.message);
    else setError('Password reset link bhej diya gaya hai. Admin email ka inbox aur spam folder check karo.');
  }
  async function saveNewPassword(e: React.FormEvent) {
    e.preventDefault();
    if (!supabase) return;
    if (newPassword.length < 6) { setError('Password kam se kam 6 characters ka hona chahiye.'); return; }
    if (newPassword !== confirmPassword) { setError('Dono passwords match nahi kar rahe.'); return; }
    setBusy(true); setError('');
    const { error } = await supabase.auth.updateUser({ password: newPassword });
    setBusy(false);
    if (error) setError(error.message);
    else { setRecovering(false); setNewPassword(''); setConfirmPassword(''); setError('Password successfully update ho gaya. Ab naye password se login kar sakte ho.'); await supabase.auth.signOut(); }
  }
  async function loadUsers() {
    if (!supabase || !isAdmin) return;
    setLoading(true); setError('');
    const { data, error } = await supabase.from('profiles').select('user_id,email,full_name,avatar_url,provider,created_at,last_sign_in_at,trial_seconds_used,plan_id,subscription_expires_at').order('created_at', { ascending: false }).limit(1000);
    setLoading(false);
    if (error) setError(error.message); else setRows((data ?? []) as Profile[]);
  }
  React.useEffect(() => { if (isAdmin) void loadUsers(); }, [isAdmin]);
  async function signOut() { await supabase?.auth.signOut(); setRows([]); }
  const filtered = rows.filter(r => [r.full_name, r.email, r.provider, r.plan_id].join(' ').toLowerCase().includes(query.toLowerCase()));
  const active = rows.filter(r => r.last_sign_in_at && Date.now() - new Date(r.last_sign_in_at).getTime() < 30 * 86400000).length;
  const trialHours = (seconds: number) => (Math.max(0, seconds || 0) / 3600).toFixed(1) + 'h';

  if (!supabase) return <main className="center"><section className="login"><ShieldCheck/><h1>AntiBlocker Admin</h1><p>Add Supabase environment variables to start this private dashboard.</p><code>VITE_SUPABASE_URL<br/>VITE_SUPABASE_ANON_KEY</code></section></main>;
  if (recovering) return <main className="center"><form className="login" onSubmit={saveNewPassword}><div className="brand"><ShieldCheck size={34}/><span>ANTIBLOCKER</span></div><p className="eyebrow">ACCOUNT RECOVERY</p><h1>Set a new password</h1><p className="sub">Choose a new password for your administrator account.</p><label>New password</label><input type="password" value={newPassword} onChange={e => setNewPassword(e.target.value)} required minLength={6}/><label>Confirm new password</label><input type="password" value={confirmPassword} onChange={e => setConfirmPassword(e.target.value)} required minLength={6}/><button disabled={busy}>{busy ? 'Updating…' : 'Update password'}</button>{error && <p className="error">{error}</p>}</form></main>;
  if (!isAdmin) return <main className="center"><form className="login" onSubmit={signIn}><div className="brand"><ShieldCheck size={34}/><span>ANTIBLOCKER</span></div><p className="eyebrow">PRIVATE CONTROL CENTER</p><h1>Admin sign in</h1><p className="sub">Only the authorized administrator can access this dashboard.</p><label>Admin email</label><input type="email" value={email} onChange={e => setEmail(e.target.value)} required/><label>Password</label><input type="password" value={password} onChange={e => setPassword(e.target.value)} required/><button type="button" className="link-button" onClick={requestPasswordReset} disabled={busy}>Forgot password?</button><button disabled={busy}>{busy ? 'Signing in…' : 'Secure sign in'}</button>{error && <p className="error">{error}</p>}<small>Authorized account: {ADMIN_EMAIL}</small></form></main>;

  return <main className="shell"><aside><div className="brand"><ShieldCheck size={30}/><span>ANTIBLOCKER</span></div><p className="eyebrow">ADMIN CONSOLE</p><div className="nav active"><Activity size={18}/> Overview</div><div className="nav"><Users size={18}/> Users</div><div className="side-bottom"><span className="secure"><span/> Admin access verified</span><button className="logout" onClick={signOut}><LogOut size={16}/> Sign out</button></div></aside><section className="content"><header><div><p className="eyebrow">CONTROL CENTER / OVERVIEW</p><h1>Dashboard</h1><p className="sub">Welcome back, administrator.</p></div><button className="refresh" onClick={loadUsers}><RefreshCw size={16}/> Refresh</button></header>{error && <p className="error banner">{error}</p>}<div className="cards"><article className="stat"><div><span>Total registered users</span><Users/></div><strong>{rows.length}</strong><small>Accounts in AntiBlocker</small></article><article className="stat"><div><span>Active in last 30 days</span><Activity/></div><strong>{active}</strong><small>Based on last sign-in data</small></article><article className="stat"><div><span>Basic subscriptions</span><BadgeIndianRupee/></div><strong>{rows.filter(r => r.plan_id === 'basic').length}</strong><small>₹19 / month plan</small></article><article className="stat"><div><span>Pro subscriptions</span><BadgeIndianRupee/></div><strong>{rows.filter(r => r.plan_id === 'pro').length}</strong><small>₹79 / month plan</small></article></div><section className="panel"><div className="panel-head"><div><h2>User accounts</h2><p className="sub">Personal account details and subscription status</p></div><div className="search"><Search size={17}/><input placeholder="Search name or email…" value={query} onChange={e => setQuery(e.target.value)}/></div></div><div className="table-wrap"><table><thead><tr><th>USER</th><th>LOGIN</th><th>JOINED</th><th>LAST SIGN IN</th><th>FREE TRIAL USED</th><th>PLAN</th></tr></thead><tbody>{loading ? <tr><td colSpan={6}>Loading accounts…</td></tr> : filtered.length === 0 ? <tr><td colSpan={6}>No user records found. Apply the database setup SQL first.</td></tr> : filtered.map(r => <tr key={r.user_id}><td><div className="user"><div className="avatar">{r.avatar_url ? <img src={r.avatar_url} alt=""/> : (r.full_name || r.email || '?').slice(0,1).toUpperCase()}</div><div><b>{r.full_name || 'Name not provided'}</b><small>{r.email || 'No email'}</small></div></div></td><td>{r.provider || 'Email'}</td><td>{new Date(r.created_at).toLocaleDateString()}</td><td>{r.last_sign_in_at ? new Date(r.last_sign_in_at).toLocaleString() : '—'}</td><td><span className="trial"><Clock3 size={14}/>{trialHours(r.trial_seconds_used)}</span></td><td><span className={'plan ' + (r.plan_id || 'free')}>{r.plan_id || 'Free'}</span></td></tr>)}</tbody></table></div><p className="footnote">Showing up to 1,000 accounts. Passwords are never visible in this panel.</p></section><footer>AntiBlocker Admin · Restricted to {ADMIN_EMAIL}</footer></section></main>;
}
ReactDOM.createRoot(document.getElementById('root')!).render(<React.StrictMode><App/></React.StrictMode>);