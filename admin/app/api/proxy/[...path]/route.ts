import { NextRequest } from 'next/server';

export const dynamic = 'force-dynamic';

// Stuurt /api/proxy/* door naar de backend; API_URL wordt tijdens runtime gelezen.
async function handler(req: NextRequest, { params }: { params: { path: string[] } }) {
  const base = process.env.API_URL || 'http://backend:3000';
  const url = `${base}/${params.path.join('/')}${req.nextUrl.search}`;
  const headers: Record<string, string> = {
    'content-type': req.headers.get('content-type') || 'application/json',
  };
  const auth = req.headers.get('authorization');
  if (auth) headers.authorization = auth;
  const hasBody = !['GET', 'HEAD'].includes(req.method);
  const res = await fetch(url, {
    method: req.method,
    headers,
    body: hasBody ? await req.text() : undefined,
  });
  return new Response(await res.text(), {
    status: res.status,
    headers: { 'content-type': res.headers.get('content-type') || 'application/json' },
  });
}

export { handler as GET, handler as POST, handler as PATCH, handler as DELETE };
