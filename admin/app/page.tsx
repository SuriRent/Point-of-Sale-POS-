'use client';

import { useCallback, useEffect, useState } from 'react';

type Sub = { planId: string; status: string; validUntil: string; maxDevices: number } | null;
type Tenant = { id: string; name: string; email: string; createdAt: string; subscription: Sub };
type Plan = { id: string; name: string; maxDevices: number; priceSrd: number };

const card = { background: '#fff', borderRadius: 8, padding: 16, boxShadow: '0 1px 3px #0002' } as const;
const input = { padding: 8, border: '1px solid #ccc', borderRadius: 6 } as const;
const btn = { padding: '8px 12px', border: 0, borderRadius: 6, background: '#15803d', color: '#fff', cursor: 'pointer' } as const;
const btnGhost = { ...btn, background: '#e5e7eb', color: '#111' } as const;

export default function Page() {
  const [token, setToken] = useState<string | null>(null);

  useEffect(() => setToken(localStorage.getItem('token')), []);

  const api = useCallback(
    async (path: string, init: RequestInit = {}) => {
      const res = await fetch(`/api/proxy/${path}`, {
        ...init,
        headers: {
          'Content-Type': 'application/json',
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
        },
      });
      if (res.status === 401) {
        localStorage.removeItem('token');
        setToken(null);
      }
      const data = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(data.message || `Fout ${res.status}`);
      return data;
    },
    [token],
  );

  if (!token) return <Login api={api} onToken={(t) => { localStorage.setItem('token', t); setToken(t); }} />;
  return <Dashboard api={api} onLogout={() => { localStorage.removeItem('token'); setToken(null); }} />;
}

function Login({ api, onToken }: { api: (p: string, i?: RequestInit) => Promise<any>; onToken: (t: string) => void }) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    try {
      const r = await api('auth/login', { method: 'POST', body: JSON.stringify({ email, password }) });
      if (!r.tenant.isAdmin) throw new Error('Alleen beheerders');
      onToken(r.accessToken);
    } catch (err: any) {
      setError(err.message);
    }
  }

  return (
    <form onSubmit={submit} style={{ ...card, maxWidth: 360, margin: '80px auto', display: 'grid', gap: 12 }}>
      <h2 style={{ margin: 0 }}>POS Admin</h2>
      <input style={input} placeholder="E-mail" value={email} onChange={(e) => setEmail(e.target.value)} />
      <input style={input} type="password" placeholder="Wachtwoord" value={password} onChange={(e) => setPassword(e.target.value)} />
      <button style={btn}>Inloggen</button>
      {error && <span style={{ color: '#b91c1c' }}>{error}</span>}
    </form>
  );
}

function Dashboard({ api, onLogout }: { api: (p: string, i?: RequestInit) => Promise<any>; onLogout: () => void }) {
  const [tenants, setTenants] = useState<Tenant[]>([]);
  const [plans, setPlans] = useState<Plan[]>([]);
  const [error, setError] = useState('');
  const [form, setForm] = useState({ name: '', email: '', password: '', planId: 'basic' });

  const load = useCallback(async () => {
    try {
      setTenants(await api('admin/tenants'));
      setPlans(await api('admin/plans'));
    } catch (e: any) {
      setError(e.message);
    }
  }, [api]);

  useEffect(() => { load(); }, [load]);

  async function run(fn: () => Promise<any>) {
    setError('');
    try { await fn(); await load(); } catch (e: any) { setError(e.message); }
  }

  const create = (e: React.FormEvent) => {
    e.preventDefault();
    run(async () => {
      await api('admin/tenants', { method: 'POST', body: JSON.stringify(form) });
      setForm({ name: '', email: '', password: '', planId: 'basic' });
    });
  };

  const patch = (id: string, body: object) =>
    run(() => api(`admin/tenants/${id}/subscription`, { method: 'PATCH', body: JSON.stringify(body) }));

  const extend = (t: Tenant, days: number) => {
    const base = Math.max(Date.now(), t.subscription ? new Date(t.subscription.validUntil).getTime() : 0);
    patch(t.id, { status: 'active', validUntil: new Date(base + days * 86400000).toISOString() });
  };

  return (
    <div style={{ maxWidth: 1000, margin: '0 auto', padding: 24, display: 'grid', gap: 16 }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <h1 style={{ margin: 0 }}>Klanten & abonnementen</h1>
        <button style={btnGhost} onClick={onLogout}>Uitloggen</button>
      </div>
      {error && <div style={{ ...card, color: '#b91c1c' }}>{error}</div>}

      <form onSubmit={create} style={{ ...card, display: 'flex', gap: 8, flexWrap: 'wrap' }}>
        <input style={input} placeholder="Bedrijfsnaam" required value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} />
        <input style={input} type="email" placeholder="E-mail" required value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })} />
        <input style={input} type="password" placeholder="Wachtwoord (min 8)" minLength={8} required value={form.password} onChange={(e) => setForm({ ...form, password: e.target.value })} />
        <select style={input} value={form.planId} onChange={(e) => setForm({ ...form, planId: e.target.value })}>
          {plans.map((p) => <option key={p.id} value={p.id}>{p.name} (SRD {p.priceSrd})</option>)}
        </select>
        <button style={btn}>Klant toevoegen (14 dagen proef)</button>
      </form>

      <div style={card}>
        <table style={{ width: '100%', borderCollapse: 'collapse' }}>
          <thead>
            <tr style={{ textAlign: 'left' }}>
              <th>Klant</th><th>Plan</th><th>Status</th><th>Geldig tot</th><th>Acties</th>
            </tr>
          </thead>
          <tbody>
            {tenants.map((t) => (
              <tr key={t.id} style={{ borderTop: '1px solid #eee' }}>
                <td style={{ padding: '8px 0' }}>{t.name}<br /><small>{t.email}</small></td>
                <td>
                  <select style={input} value={t.subscription?.planId} onChange={(e) => patch(t.id, { planId: e.target.value })}>
                    {plans.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}
                  </select>
                </td>
                <td>{t.subscription?.status}</td>
                <td>{t.subscription ? new Date(t.subscription.validUntil).toLocaleDateString('nl-NL') : '-'}</td>
                <td style={{ display: 'flex', gap: 6, padding: '8px 0' }}>
                  <button style={btn} onClick={() => extend(t, 30)}>+30 dagen (betaald)</button>
                  <button style={btnGhost} onClick={() => patch(t.id, { status: 'expired' })}>Blokkeren</button>
                </td>
              </tr>
            ))}
            {!tenants.length && <tr><td colSpan={5} style={{ padding: 16 }}>Nog geen klanten.</td></tr>}
          </tbody>
        </table>
      </div>
    </div>
  );
}
